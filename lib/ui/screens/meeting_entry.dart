import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../controller/mock_join_controller.dart';
import '../../controller/mock_meeting_controller.dart';
import '../../controller/room_controller.dart';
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
  Future<RoomWaitingScreen?> Function(RoomController) prepare,
) async {
  final navigator = Navigator.of(context);
  if (_roomFlowOpen[navigator] == true) return;
  final scope = HomeScope.of(context);
  final controller = RoomController(
    session: SessionScope.of(context),
    roomSession: scope.roomSession,
  );
  _roomFlowOpen[navigator] = true;
  try {
    scope.effects?.activate();
    final waiting = await prepare(controller);
    if (waiting != null) await scope.settings.ready;
    if (waiting == null || !context.mounted || !navigator.mounted) return;
    await navigator.push<void>(MaterialPageRoute(builder: (_) => waiting));
  } finally {
    _roomFlowOpen[navigator] = null;
    controller.dispose();
  }
  if (context.mounted) await scope.home.refresh();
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
      if (invitationId != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(RoomController.errorMessage(e))));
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
});

Future<void> openRealScheduledRoomFlow(
  BuildContext context, {
  required Room room,
  String? pin,
}) => _openRoomFlow(context, (controller) async {
  controller.roomSession.attachCreatedRoom(room, pin: pin);
  return RoomWaitingScreen(controller: controller, initialRoom: room);
});

/// Điểm vào chung từ thẻ phòng hoặc thẻ lịch trên Trang chủ.
/// Khi WSS đang kết nối với máy chủ thật, chuyển sang luồng `RoomWaitingScreen -> MeetingScreen`.
/// Khi chạy ngoại tuyến / mã mẫu, giữ luồng xem trước mô phỏng.
Future<void> openMeetingLobby(
  BuildContext context, {
  Map<String, JoinRoom> localRooms = const {},
  String? initialCode,
  Schedule? schedule,
}) async {
  final session = SessionScope.of(context);
  final scope = HomeScope.of(context);
  final user = scope.account.user;

  if (session.signal.connected &&
      schedule == null &&
      initialCode != null &&
      !localRooms.containsKey(MockJoinController.normalize(initialCode)) &&
      [
        ...scope.home.activeRooms,
        ...scope.home.recentRooms,
      ].any((r) => r.code == initialCode)) {
    await openRealJoinFlow(
      context,
      initialCode: initialCode,
      autoLookup: true,
    );
    return;
  }

  final home = scope.home;
  final catalog = {...localRooms};
  for (final room in [...home.recentRooms, ...home.activeRooms]) {
    final host = room.hostId == user?.id;
    final unavailable = switch (room) {
      _ when home.isCleaning(room.id) =>
        'Phòng đang được dọn. Vui lòng thử lại sau.',
      _ when host => null,
      _ when room.isClosed => 'Phòng đã đóng. Vui lòng chờ chủ phòng mở lại.',
      _ when room.locked => 'Phòng đã khóa.',
      _ when room.capacity > 0 && room.people >= room.capacity =>
        'Phòng đã đầy.',
      _ => null,
    };
    catalog[MockJoinController.normalize(room.code)] = JoinRoom(
      room.code,
      room.name,
      demo: JoinRoom.demoFor(room.roomType),
      host: host,
      unavailable: unavailable,
    );
  }
  // Keep a scheduled meeting consistent whether opened by code or by its card.
  for (final item in [...?scope.schedule.board?.meetings, ?schedule]) {
    final key = MockJoinController.normalize(item.joinCode);
    final known = catalog[key];
    // SCHEDULE_OPEN uses the organizer's schedule. A live room has its own role.
    catalog[key] = JoinRoom(
      item.joinCode,
      known?.title ?? item.title,
      demo: known?.demo ?? JoinRoom.demoFor(item.roomType),
      host: known?.host ?? true,
      unavailable: known?.unavailable,
      pin: item.hasPin ? '012345' : null,
    );
  }
  final selection = await Navigator.push<JoinSelection>(
    context,
    MaterialPageRoute(
      builder: (_) => JoinRoomScreen(
        name: user?.displayName,
        catalog: catalog,
        initialCode: schedule?.joinCode ?? initialCode,
      ),
    ),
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
