import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/api/media_api.dart';
import 'package:mnr_flutter/api/meeting_api.dart';
import 'package:mnr_flutter/config.dart';
import 'package:mnr_flutter/controller/effect_controller.dart';
import 'package:mnr_flutter/controller/media_controller.dart';
import 'package:mnr_flutter/model/room.dart';
import 'package:mnr_flutter/services/camera_service.dart';
import 'package:mnr_flutter/services/session_service.dart';

class _Camera extends CameraService {
  _Camera(super.onMessage);
  final calls = <String>[];
  bool denied = false;
  @override
  Future<void> open() async {
    ready = true;
    onMessage({'event': 'ready'});
  }

  @override
  Future<void> start(bool front) async {
    calls.add(front ? 'front' : 'back');
    onMessage(
      denied ? {'event': 'error', 'code': 'DENIED'} : {'event': 'camera'},
    );
  }

  @override
  Future<void> send(String op, [Object? data]) async {
    calls.add(op);
    if (op == 'recipe') onMessage({'event': 'configured'});
  }
}

class _Meeting extends MeetingApi {
  _Meeting(super.session);
  final join =
      jsonDecode(
            File('docs/api/examples/responses/ws-join.json').readAsStringSync(),
          )['body']['join']
          as CameraMessage;
  @override
  Future<RoomJoinReply> enter(
    RoomPreview room,
    String pin,
    bool camera, {
    String? resume,
    bool status = false,
  }) async => RoomJoinReply.fromJson(join);
  @override
  Future<CameraMessage> request(
    String roomId,
    String type,
    CameraMessage body,
    String expected,
  ) async => {'room': join['room']};
}

class _Media extends MediaApi {
  _Media(super.signal, super.roomId);
  final calls = <String>[];
  @override
  Future<CameraMessage> send(
    String type, [
    CameraMessage body = const {},
  ]) async {
    calls.add(type);
    return {
      'iceServers': [],
      'sources': {'VIDEO': <String, dynamic>{}},
    };
  }
}

void main() {
  late EffectController effects;
  late SessionService session;
  late _Camera camera;
  late _Meeting meeting;
  late _Media api;
  MediaController? media;
  setUp(() {
    session = SessionService(AppConfig());
    effects = EffectController(session);
    meeting = _Meeting(session);
    api = _Media(session.signal, 'r_demo');
  });
  tearDown(() {
    media?.dispose();
    effects.dispose();
    session.dispose();
  });
  Future<MediaController> open(WidgetTester t, {bool room = false}) async {
    final c = media = MediaController(
      effects,
      room: room
          ? RoomPreview.fromJson(
              jsonDecode(
                File('docs/api/examples/responses/http-lookup.json')
                    .readAsStringSync(),
              )['preview'],
            )
          : null,
      createCamera: (onMessage) => camera = _Camera(onMessage),
      meeting: meeting,
      media: api,
    );
    await t.pump(const Duration(milliseconds: 100));
    return c;
  }

  testWidgets('Từ chối quyền không mở camera, đổi camera và dừng khi vào nền', (
    t,
  ) async {
    final c = await open(t);
    camera.denied = true;
    await c.start();
    expect(c.enabled, false);
    expect(c.error, contains('quyền'));
    camera.denied = false;
    await c.start();
    expect(c.enabled, true);
    await c.flip();
    expect(camera.calls.last, 'back');
    c.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(c.enabled, false);
    expect(camera.calls.last, 'stop');
    expect(api.calls, isEmpty);
  });
  testWidgets(
    'Xem trước riêng tư, phát sau JOIN và thu hồi sticker đúng phòng',
    (t) async {
      final c = await open(t, room: true);
      await c.start();
      expect(camera.calls, isNot(contains('join')));
      expect(api.calls, isEmpty);
      await c.enter('');
      expect(api.calls, ['ICE_CONFIG', 'MEDIA_WATCH']);
      expect(camera.calls, contains('join'));
      expect(c.allowed, true);
      camera.onMessage({
        'event': 'signal',
        'id': 1,
        'type': 'VIDEO_PUBLISH',
        'body': <String, dynamic>{},
      });
      await t.pump();
      expect(api.calls.last, 'VIDEO_PUBLISH');
      final r = meeting.join['room'];
      r['revision'] = 13;
      r['participants'][0]['role'] = 'MEMBER';
      final delta = {
        'delta': {'member': r['participants'][0]},
      };
      c.handleRoomEvent('PARTICIPANT_STATE', 'other', 13, delta);
      expect(c.allowed, true);
      c.handleRoomEvent('PARTICIPANT_STATE', 'r_demo', 13, delta);
      expect(c.allowed, false);
      await t.pump();
      expect(c.allowed, false);
      c.handleRoomEvent('PUBLISH_STOPPED', 'r_demo', 14, {
        'participantId': 'p_demo',
        'kind': 'VIDEO',
      });
      expect(c.enabled, false);
      camera.onMessage({'event': 'published'});
      expect(c.published, false);
      c.handleRoomEvent('ROOM_CLOSED', 'r_demo', 15, {});
      expect(c.closed, true);
      expect(camera.calls.last, 'reset');
    },
  );
}
