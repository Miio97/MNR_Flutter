import 'dart:math';

import '../model/room.dart';
import 'mock_meeting_controller.dart';

enum JoinStep { code, pin, preview, waiting }

enum Admission { direct, approve, reject, expired }

class JoinRoom {
  const JoinRoom(
    this.code,
    this.title, {
    this.demo = RoomDemo.team,
    this.pin,
    this.host = false,
    this.admission = Admission.direct,
    this.unavailable,
  });
  final String code, title;
  final RoomDemo demo;
  final String? pin, unavailable;
  final Admission admission;
  final bool host;
  String get link => 'minimeeting.app/j/$code';
  bool get needsApproval => !host && admission != Admission.direct;

  static RoomDemo demoFor(String? code) => switch (RoomType.fromCode(code)) {
    RoomType.personal => RoomDemo.personal,
    RoomType.social => RoomDemo.four,
    RoomType.classroom => RoomDemo.lesson,
    RoomType.webinar => RoomDemo.talk,
    _ => RoomDemo.team,
  };

  // Local stand-in for the joinCode returned by CREATE_ROOM.
  factory JoinRoom.created(RoomDemo demo, String? title) {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random();
    final suffix = List.generate(
      16,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
    return JoinRoom(
      'MMR-$suffix',
      title?.trim().isNotEmpty == true ? title!.trim() : demo.title,
      demo: demo,
      host: true,
      admission: Admission.approve,
    );
  }
}

typedef JoinSelection = ({JoinRoom room, bool mic, bool camera});

/// Fixtures only. Never submits credentials or starts device media.
class MockJoinController {
  static const sample = JoinRoom(
    'MMR-BCDEFGHJKLMNPQRS',
    'Đồng bộ thiết kế Q3',
    pin: '1234',
    admission: Admission.approve,
  );
  static const direct = JoinRoom('MMR-ABCDEFGHJKLMNPQR', 'Họp thử');
  static const rooms = [
    direct,
    sample,
    JoinRoom(
      'MMR-CDEFGHJKLMNPQRST',
      'Lớp học',
      demo: RoomDemo.lesson,
      admission: Admission.approve,
    ),
    JoinRoom('MMR-DEFGHJKLMNPQRSTU', 'Họp nhóm', admission: Admission.reject),
    JoinRoom('MMR-EFGHJKLMNPQRSTUV', 'Họp nhóm', admission: Admission.expired),
    JoinRoom('MMR-FGHJKLMNPQRSTUVW', 'Họp nhóm', unavailable: 'Phòng đã khóa.'),
    JoinRoom('MMR-GHJKLMNPQRSTUVWX', 'Họp nhóm', unavailable: 'Phòng đã đầy.'),
    JoinRoom(
      'MMR-HJKLMNPQRSTUVWXY',
      'Hội thảo',
      demo: RoomDemo.talk,
      pin: '012345',
    ),
  ];
  MockJoinController({this.catalog = const {}});
  final Map<String, JoinRoom> catalog;

  JoinStep step = JoinStep.code;
  JoinRoom? room;
  bool mic = false, camera = true, front = true;
  JoinSelection get selection => (room: room!, mic: mic, camera: camera);

  static String normalize(String input) {
    final value = input.trim().replaceAll(RegExp(r'\s+'), '');
    final url = Uri.tryParse(value.contains('://') ? value : 'https://$value');
    if (url != null &&
        url.scheme == 'https' &&
        url.host == 'minimeeting.app' &&
        url.pathSegments.length == 2 &&
        url.pathSegments.first == 'j') {
      return url.pathSegments.last.toUpperCase();
    }
    return value.toUpperCase();
  }

  String? lookup(String input) {
    final code = normalize(input);
    if (code.isEmpty || code.length > 64) return 'Mã phòng không hợp lệ.';
    room = catalog[code] ?? rooms.where((r) => r.code == code).firstOrNull;
    if (room == null) return 'Không tìm thấy phòng mẫu. Kiểm tra lại mã phòng.';
    if (room!.unavailable != null) return room!.unavailable;
    step = room!.pin == null ? JoinStep.preview : JoinStep.pin;
    return null;
  }

  String? confirm(String input) {
    if (input != room!.pin) return 'Mã PIN chưa đúng. Vui lòng nhập lại.';
    step = JoinStep.preview;
    return null;
  }

  void back() {
    step = switch (step) {
      JoinStep.waiting => JoinStep.preview,
      JoinStep.preview when room?.pin != null => JoinStep.pin,
      _ => JoinStep.code,
    };
  }
}
