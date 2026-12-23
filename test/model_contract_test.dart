import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/model/meeting_file.dart';
import 'package:mnr_flutter/model/message.dart';
import 'package:mnr_flutter/model/network_stats.dart';
import 'package:mnr_flutter/model/participant.dart';
import 'package:mnr_flutter/model/room.dart';
import 'package:mnr_flutter/model/schedule.dart';
import 'package:mnr_flutter/model/user.dart';

typedef Json = Map<String, dynamic>;

void main() {
  // Nội dung mẫu tạo bằng Gson và các lớp Java của backend, không dùng tài khoản thật.
  final fixtures =
      jsonDecode(File('test/fixtures/server.json').readAsStringSync()) as Json;
  Json data(String key) => fixtures[key] as Json;

  test('Thông tin người dùng tách khỏi dữ liệu xác thực', () {
    final response = AuthResponse.fromJson(data('auth'));
    expect(response.success, isTrue);
    expect(response.user!.displayName, 'Ngọc');
    expect(response.expiresAt, DateTime.utc(2026, 5, 5, 9, 0, 0, 123));
    expect(response.user!.toJson(), data('auth')['user']);
    expect(response.toString(), isNot(contains(response.token!)));
    expect(
      () => jsonEncode(response),
      throwsA(isA<JsonUnsupportedObjectError>()),
    );
  });

  test('Tài khoản cũ thiếu email hoặc trạng thái xác minh', () {
    final input = {
      ...data('auth')['user'] as Json,
      'password': 'ignored',
      'otp': 'ignored',
    };
    final user = User.fromJson({...input, 'email': ' '});
    expect(user.emailVerified, isFalse);
    expect(user.toJson().keys, isNot(contains('password')));
    expect(user.toJson().keys, isNot(contains('otp')));
    expect(
      User.fromJson(input..remove('emailVerified')).emailVerified,
      isFalse,
    );
    final failure = AuthResponse.fromJson({
      'success': false,
      'code': 'INVALID_OTP',
    });
    expect(failure.user, isNull);
    expect(failure.token, isNull);
    expect(failure.rooms, isEmpty);
  });

  test('Tạo phòng bỏ qua sức chứa khi muốn dùng mặc định từ server', () {
    const request = CreateRoomRequest(name: 'Nhóm', pin: '1234');
    expect(request.toJson(), {
      'action': 'CREATE_ROOM',
      'name': 'Nhóm',
      'pin': '1234',
      'roomType': 'MEETING',
      'locked': false,
    });
    expect(request.toString(), isNot(contains('1234')));
  });

  test('Phân biệt mã phòng, ID trong database và ID phiên signaling', () {
    final info = AuthResponse.fromJson(data('list')).rooms.single;
    final preview = RoomPreview.fromJson(data('preview'));
    final join = RoomJoinReply.fromJson(data('join'));
    expect(preview.toJson(), data('preview'));
    expect(join.toJson(), data('join'));
    expect(join.isHost, isTrue);
    expect(join.room.roomId, 'r_demo');
    expect(join.room.databaseRoomId, 71);
    expect(join.room.databaseRoomId, info.id);
    expect(join.room.joinCode, info.code);
    expect(join.room.roomId, preview.roomId);
    expect(() => join.room.participants.clear(), throwsUnsupportedError);
    expect(
      () => RoomPreview.fromJson({...data('preview'), 'roomId': 71}),
      throwsA(isA<TypeError>()),
    );
  });

  test('Phòng chưa ai vào không yêu cầu host hoặc collaborationRoom', () {
    final room = Room.fromJson({
      'roomId': 'r_waiting',
      'joinCode': 'MMR-TEST',
      'name': 'Phòng mới',
      'status': 'READY',
      'capacity': 20,
      'locked': false,
      'participants': [],
      'revision': 0,
    });
    expect(room.hostParticipantId, isNull);
    expect(room.databaseRoomId, isNull);
    expect(room.roomType, 'MEETING');
    expect(RoomType.fromCode('EDUCATION'), RoomType.classroom);
    expect(RoomType.fromCode('PRESENTATION'), RoomType.webinar);
    expect(RoomType.fromCode('ENTERTAINMENT'), RoomType.social);
    expect(RoomType.fromCode('DEVELOPMENT'), RoomType.meeting);
    expect(RoomType.fromCode('NEW_TYPE'), RoomType.unknown);
  });

  test('Sảnh phân biệt phòng bị dọn, ra khỏi trang và mất quyền xem', () {
    final recent = {
      ...AuthResponse.fromJson(data('list')).rooms.single.toJson(),
      'status': 'DA_DONG',
      'people': 0,
      'participantCount': 4,
      'participants': [
        {'userId': 9, 'displayName': 'Ngọc'},
      ],
    };
    final input = {
      'watchId': 'watch-1',
      'snapshot': false,
      'revision': 2,
      'rooms': [recent],
      'removed': [81],
      'evicted': [72],
      'cleaning': [71],
    };
    final catalog = RoomCatalog.fromJson(input);
    expect(catalog.rooms.single.isClosed, isTrue);
    expect(catalog.rooms.single.participants.single.role, isNull);
    expect(catalog.toJson(), input);
  });

  test(
    'Cập nhật phòng phân biệt thiếu trường, false và đứt quãng revision',
    () {
      final room = RoomJoinReply.fromJson(data('join')).room;
      final change = RoomDelta.fromJson(data('delta'));
      expect(change.follows(room), isTrue);
      expect(change.locked, isTrue);
      expect(change.toJson(), data('delta'));
      final next = RoomDelta.fromJson({'revision': 15, 'locked': false});
      expect(next.follows(room), isFalse);
      expect(next.locked, isFalse);
      expect(RoomDelta.fromJson({'revision': 13}).locked, isNull);
      expect(
        () => RoomDelta.fromJson({
          'revision': 13,
          'member': room.participants.single.toJson(),
        }),
        throwsFormatException,
      );
    },
  );

  test('Yêu cầu bật camera khác trạng thái phát và host có quyền sticker', () {
    final host = RoomJoinReply.fromJson(data('join')).room.participants.single;
    expect(host.mediaState.cameraRequested, isTrue);
    expect(host.mediaState.videoPublishing, isFalse);
    expect(host.canUseStickers, isTrue);
    final member = Participant.fromJson({...host.toJson(), 'role': 'MEMBER'});
    expect(member.canUseStickers, isFalse);
  });

  test('Duyệt thành viên sử dụng version riêng và ID người dùng dạng số', () {
    final admission = AdmissionState.fromJson(data('admission'));
    expect(admission.version, 5);
    expect(admission.state.room!.approval, isTrue);
    expect(admission.state.waiting.single.userId, 10);
    expect(admission.state.members, isEmpty);
    expect(
      RoomResponse.fromJson({'success': false, 'code': 'ROOM_LOCKED'}).room,
      isNull,
    );
  });

  test(
    'Đối chiếu CHAT_SEND, ACK, sự kiện đẩy, lịch sử và truy vấn trạng thái',
    () {
      final ack = ChatAck.fromJson(data('ack'));
      final push = Message.fromJson(data('push'));
      final old = Message.history(data('history')).single;
      final status = ChatAck.status(data('status')).single;
      expect(ack.id, push.id);
      expect(old.id, push.id);
      expect(old.clientMessageId, isNull);
      expect(status.clientMessageId, push.clientMessageId);
      expect(push.toJson(), data('push'));
      expect(status.toJson(), data('ack'));
      expect(
        ChatSend(
          clientMessageId: ack.clientMessageId,
          content: push.content,
        ).toJson(),
        {'content': 'Xin chào!', 'clientMessageId': 'client_1'},
      );
      expect(
        () => ChatAck.fromJson({...data('ack'), 'ok': false}),
        throwsFormatException,
      );
    },
  );

  test(
    'FileMetadata, trang và thay đổi tệp có cùng ID trên hai đường truyền',
    () {
      final file = MeetingFile.fromJson({
        ...data('file'),
        'storageKey': 'internal',
      });
      expect(file.toJson(), data('file'));
      expect(file.roomId, 71);
      expect(file.originalName, 'ảnh.png');
      final page = FilePage.fromJson(data('filePage'));
      final delta = FileDelta.fromJson(data('fileDelta'));
      expect(page.next, 2);
      expect(page.more, isFalse);
      expect(page.files.map((file) => file.catalogKey), [
        'server:44',
        'rtc:44',
      ]);
      expect(delta.baseVersion, page.version);
      expect(delta.removed.single, 'rtc:44');
      expect(
        () => MeetingFile.fromJson({...data('file'), 'sizeBytes': -1}),
        throwsFormatException,
      );
    },
  );

  test('Giữ ngày lịch Việt Nam và so sánh khoảng mở theo thời điểm UTC', () {
    final board = ScheduleBoard.fromJson(data('board'));
    final meeting = board.meetings.single;
    expect(board.date, '2026-05-06');
    expect(board.slots.single, DateTime.utc(2026, 5, 5, 17, 15));
    expect(meeting.startsAt, board.slots.single);
    expect(
      meeting.isInOpenWindow(meeting.startsAt, board.openWindowMinutes),
      isTrue,
    );
    expect(
      meeting.isInOpenWindow(
        DateTime.utc(2026, 5, 5, 17, 30),
        board.openWindowMinutes,
      ),
      isFalse,
    );
    expect(meeting.toJson().containsKey('endsAt'), isFalse);
    expect(ScheduleBoard.fromJson(board.toJson()).slots, board.slots);
    expect(
      ScheduleBoard.fromJson({...data('board')}..remove('openWindowMinutes'))
          .openWindowMinutes,
      10,
    );
  });

  test('Mẫu mạng bảo toàn số 0, đổi đơn vị và loại giá trị ngoài miền', () {
    final stats = NetworkStats.fromJson({
      'rttMs': 0,
      'bitrate': 663000,
      'lossPct': 0.1,
      'fps': 29.97,
    });
    expect(stats.rttMs, 0);
    expect(stats.bitrateKbps, 663);
    expect(stats.lossPct, 0.1);
    expect(stats.jitterMs, isNull);
    expect(NetworkStats.fromJson(stats.toJson()).fps, 29.97);
    final missing = NetworkStats(
      rttMs: -1,
      lossPct: 101,
      fps: double.nan,
      width: 0,
      bitrateBps: double.infinity,
    );
    expect(missing.toJson(), isEmpty);
  });
}
