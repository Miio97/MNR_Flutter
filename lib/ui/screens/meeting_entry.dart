import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../controller/mock_join_controller.dart';
import '../../controller/mock_meeting_controller.dart';
import '../../controller/room_controller.dart';
import '../../controller/schedule_controller.dart';
import '../../main.dart';
import '../../model/room.dart';
import '../../model/schedule.dart';
import '../dialogs/create_room_dialog.dart';
import '../dialogs/join_room_dialog.dart';
import 'join_room_screen.dart';
import 'meeting_screen.dart';
import 'waiting_room_screen.dart';

// Các thẻ phòng có thể được chạm nhiều lần khi LOOKUP_ROOM chưa trả về.
// Giữ một luồng cho mỗi Navigator từ lúc mở biểu mẫu đến khi rời phòng.
final _roomFlowOpen = Expando<bool>();

Future<void> _openRoomFlow(
  BuildContext context,
  Future<RoomWaitingScreen?> Function(RoomController) prepare, {
  bool requireSignal = false,
  ValueChanged<RoomWaitingScreen>? beforePush,
  void Function(ApiException)? onError,
}) async {
  final navigator = Navigator.of(context);
  if (_roomFlowOpen[navigator] == true) return;
  final scope = HomeScope.of(context);
  final controller = RoomController(
    session: SessionScope.of(context),
    roomSession: scope.roomSession,
  );
  final userId = controller.session.user?.id;
  void checkSignal() {
    if (requireSignal && !scope.roomSession.signal.connected) {
      throw const ApiException('CONNECTION_CLOSED');
    }
  }

  _roomFlowOpen[navigator] = true;
  try {
    checkSignal();
    scope.effects?.activate();
    final waiting = await prepare(controller);
    if (waiting != null) await scope.settings.ready;
    if (waiting == null ||
        !context.mounted ||
        !navigator.mounted ||
        controller.session.user?.id != userId) {
      return;
    }
    checkSignal();
    if (beforePush != null) {
      if (ModalRoute.isCurrentOf(context) == false) return;
      beforePush(waiting);
    }
    await navigator.push<void>(MaterialPageRoute(builder: (_) => waiting));
  } on ApiException catch (error) {
    if (!context.mounted || controller.session.user?.id != userId) return;
    if (onError != null) {
      onError(error);
    } else {
      _showError(context, RoomController.errorMessage(error));
    }
    return;
  } finally {
    _roomFlowOpen[navigator] = null;
    controller.dispose();
  }
  if (navigator.mounted && controller.session.user?.id == userId) {
    await scope.home.refresh();
  }
}

Future<void> openRealCreateFlow(BuildContext context) => _openRoomFlow(
  context,
  (controller) async {
    final result = await showCreateRoomDialog(context, controller: controller);
    if (result == null) return null;
    return RoomWaitingScreen(controller: controller, initialRoom: result.room);
  },
);

Future<void> openRealJoinFlow(
  BuildContext context, {
  String? initialCode,
  bool autoLookup = false,
  String? invitationId,
}) => _openRoomFlow(context, (controller) async {
  JoinLookupResult? lookup;
  final trimmed = initialCode?.trim();
  if (autoLookup && trimmed != null && trimmed.isNotEmpty) {
    try {
      lookup = await controller.lookupForJoin(
        rawCodeOrLink: trimmed,
        invitationId: invitationId,
        requirePin: false,
        pin: '',
      );
    } on ApiException catch (e) {
      if (!context.mounted) return null;
      if (invitationId != null || !controller.roomSession.signal.connected) {
        _showError(context, RoomController.errorMessage(e));
        return null;
      }
      lookup = await showJoinRoomDialog(
        context,
        controller: controller,
        initialCodeOrLink: trimmed,
        initialRequirePin: RoomController.isPinError(e),
        initialError: RoomController.errorMessage(e),
      );
    }
  } else {
    lookup = await showJoinRoomDialog(
      context,
      controller: controller,
      initialCodeOrLink: trimmed,
    );
  }

  if (lookup == null) return null;
  return RoomWaitingScreen(
    controller: controller,
    initialPreview: lookup.preview,
    isHostFlow: false,
  );
}, requireSignal: autoLookup);

void _showError(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> openCatalogRoom(BuildContext context, RoomInfo room) async {
  final scope = HomeScope.of(context);
  if (scope.home.isCleaning(room.id)) {
    _showError(
      context,
      RoomController.errorMessage(const ApiException('ROOM_CLEANING')),
    );
    return;
  }
  if (!room.isClosed) {
    return openRealJoinFlow(context, initialCode: room.code, autoLookup: true);
  }
  if (room.hostId != SessionScope.of(context).user?.id) {
    _showError(context, 'Phòng đã đóng. Vui lòng chờ chủ phòng mở lại.');
    return;
  }

  await _openRoomFlow(
    context,
    (controller) async {
      final reopened = await controller.reopenRoom(room.code);
      return RoomWaitingScreen(controller: controller, initialRoom: reopened);
    },
    requireSignal: true,
    beforePush: (waiting) {
      scope.roomSession.attachCreatedRoom(waiting.initialRoom!);
    },
  );
}

/// Dùng chung cho banner, tab Lịch và thẻ chi tiết. Chỉ đóng thẻ khi mở thành công.
Future<void> openScheduledRoom(
  BuildContext context,
  Schedule schedule, {
  String? knownPin,
  VoidCallback? beforePush,
  ValueChanged<String>? onError,
}) {
  final scope = HomeScope.of(context);
  final schedules = scope.schedule;
  String pin = '';
  return _openRoomFlow(
    context,
    (controller) async {
      final code = schedule.joinCode;
      pin = schedule.hasPin
          ? knownPin ?? await schedules.viewRoomPin(code)
          : '';
      if (!context.mounted || ModalRoute.isCurrentOf(context) == false) {
        return null;
      }
      final room = await schedules.openSchedule(joinCode: code, pin: pin);
      return RoomWaitingScreen(controller: controller, initialRoom: room);
    },
    requireSignal: true,
    beforePush: (waiting) {
      scope.roomSession.attachCreatedRoom(waiting.initialRoom!, pin: pin);
      beforePush?.call();
    },
    onError: (error) {
      final message = ScheduleController.messageForError(error);
      if (onError != null) {
        onError(message);
      } else {
        _showError(context, message);
      }
    },
  );
}

/// Chỉ dùng cho bản xem trước ngoại tuyến được mở tường minh.
Future<void> openMockMeetingLobby(BuildContext context) async {
  final scope = HomeScope.of(context);
  final user = scope.account.user;
  final selection = await Navigator.push<JoinSelection>(
    context,
    MaterialPageRoute(builder: (_) => JoinRoomScreen(name: user?.displayName)),
  );
  if (!context.mounted ||
      selection == null ||
      scope.account.user?.id != user?.id) {
    return;
  }
  final room = selection.room;
  final result = await Navigator.push<MeetingExit>(
    context,
    MaterialPageRoute(
      builder: (_) => MeetingScreen(
        demo: room.demo,
        host: room.host,
        roomTitle: room.title,
        joinCode: room.code,
        selfDisplayName: user?.displayName,
        initialMic: selection.mic,
        initialCamera: selection.camera,
      ),
    ),
  );
  if (!context.mounted || result == null) return;
  final verb = result == MeetingExit.ended
      ? 'Đã kết thúc cuộc họp'
      : 'Đã rời phòng';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$verb "${room.title}"')));
}
