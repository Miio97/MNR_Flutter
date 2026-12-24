import 'package:material_ui/material_ui.dart';

import '../../controller/mock_join_controller.dart';
import '../../controller/mock_meeting_controller.dart';
import '../../main.dart';
import '../../model/schedule.dart';
import 'join_room_screen.dart';
import 'meeting_screen.dart';
import 'video_room_screen.dart';

/// All main-app entry points collect the device choices before opening the room.
Future<void> openMeetingLobby(
  BuildContext context, {
  Map<String, JoinRoom> localRooms = const {},
  String? initialCode,
  Schedule? schedule,
}) async {
  final scope = HomeScope.of(context);
  final user = scope.account.user;
  final effects = scope.effects;
  if (effects != null &&
      effects.connected() &&
      schedule == null &&
      initialCode != null &&
      !localRooms.containsKey(MockJoinController.normalize(initialCode)) &&
      [
        ...scope.home.activeRooms,
        ...scope.home.recentRooms,
      ].any((r) => r.code == initialCode)) {
    await openVideoRoom(context, effects, initialCode: initialCode);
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
