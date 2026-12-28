import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mnr_flutter/api/media_api.dart';
import 'package:mnr_flutter/services/effects/frame_filter.dart';
import 'package:mnr_flutter/services/effects/gestures.dart';
import 'package:mnr_flutter/services/effects/vision.dart';
import 'package:mnr_flutter/services/media_publisher.dart';

class _Track extends Fake implements MediaStreamTrack {
  @override
  String get id => 'test-track';
}

class _Stream extends Fake implements MediaStream {
  final track = _Track();
  @override
  List<MediaStreamTrack> getVideoTracks() => [track];
  @override
  List<MediaStreamTrack> getAudioTracks() => [track];
}

class _Transceiver extends Fake implements RTCRtpTransceiver {}

class _Peer extends Fake implements RTCPeerConnection {
  bool disposed = false;
  String? answer;
  TransceiverDirection? direction;
  @override
  Function(RTCIceGatheringState)? onIceGatheringState;
  @override
  Function(RTCPeerConnectionState)? onConnectionState;
  @override
  Function(RTCIceCandidatePair)? onSelectedCandidatePairChanged;
  @override
  RTCIceGatheringState get iceGatheringState =>
      RTCIceGatheringState.RTCIceGatheringStateGathering;
  @override
  Future<RTCRtpTransceiver> addTransceiver({
    MediaStreamTrack? track,
    RTCRtpMediaType? kind,
    RTCRtpTransceiverInit? init,
  }) async {
    direction = init?.direction;
    return _Transceiver();
  }

  @override
  Future<RTCSessionDescription> createOffer([
    Map<String, dynamic>? constraints,
  ]) async => RTCSessionDescription('incomplete', 'offer');
  @override
  Future<void> setLocalDescription(RTCSessionDescription description) async {
    scheduleMicrotask(
      () => onIceGatheringState?.call(
        RTCIceGatheringState.RTCIceGatheringStateComplete,
      ),
    );
  }

  @override
  Future<RTCSessionDescription?> getLocalDescription() async =>
      RTCSessionDescription('complete', 'offer');
  @override
  Future<void> setRemoteDescription(RTCSessionDescription description) async {
    answer = description.sdp;
  }

  @override
  Future<void> close() async {}
  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _Api extends Fake implements MediaApi {
  final seen = Completer<(String, Map<String, dynamic>)>();
  final reply = Completer<Map<String, dynamic>>();
  @override
  Future<Map<String, dynamic>> send(
    String type, [
    Map<String, dynamic> body = const {},
  ]) {
    seen.complete((type, body));
    return reply.future;
  }
}

void main() {
  late _Api api;
  late _Peer pc;
  late MediaPublisher pub;
  setUp(() {
    api = _Api();
    pc = _Peer();
    pub = MediaPublisher(
      api,
      (kind) => fail('unexpected failure $kind'),
      createPeer: (config) async => pc,
    );
  });
  tearDown(() => pub.close());

  for (final kind in ['VIDEO', 'AUDIO', 'SCREEN']) {
    test(
      'SFU $kind sends only the final local SDP and applies its answer',
      () async {
        final stream = _Stream();
        final sent = pub.publish(kind, stream, [], direct: false);
        expect(pub.publish(kind, stream, [], direct: false), same(sent));
        final request = await api.seen.future;
        expect(request.$1, '${kind}_PUBLISH');
        expect(request.$2, {'sdp': 'complete'});
        expect(pc.direction, TransceiverDirection.SendOnly);
        api.reply.complete({'transport': 't', 'sdp': 'answer'});
        expect(await sent, isTrue);
        expect(pc.answer, 'answer');
        pub.stop(kind);
        await Future<void>.delayed(Duration.zero);
        expect(pc.disposed, isTrue);
      },
    );
  }
  test('A late SFU response never restores a stopped camera', () async {
    final sent = pub.publish('VIDEO', _Stream(), [], direct: false);
    await api.seen.future;
    pub.stop('VIDEO');
    api.reply.complete({'transport': 'old', 'sdp': 'late'});
    expect(await sent, isFalse);
    expect(pc.answer, isNull);
    expect(pub.publication('VIDEO'), isNull);
  });
  test(
    'PERSONAL matches an early DIRECT_ANSWER by publication only once',
    () async {
      final sent = pub.publish('VIDEO', _Stream(), [], direct: true);
      expect((await api.seen.future).$2['direct'], true);
      await pub.directAnswer({'publication': 'old', 'sdp': 'bad'});
      await pub.directAnswer({'publication': 'own', 'sdp': 'correct'});
      api.reply.complete({'transport': 'own'});
      expect(await sent, true);
      await pub.directAnswer({'publication': 'own', 'sdp': 'duplicate'});
      expect(pc.answer, 'correct');
    },
  );
  test('Tone mapping changes outgoing YUV and zero amount bypasses it', () {
    final f = FrameFilter(fail);
    final frame = YuvFrame(
      2,
      2,
      Uint8List.fromList([16, 80, 120, 225]),
      Uint8List.fromList([105]),
      Uint8List.fromList([98]),
    );
    final filter = {
      'options': {'brightness': 30, 'warmth': 40},
    };
    f.configure({'FILTER': filter, 'amount': 0});
    expect(f.active, isFalse);
    f.configure({'FILTER': filter, 'amount': 100});
    f.apply(frame);
    expect(frame.y, [55, 119, 159, 235]);
    expect(frame.u.first, lessThan(105));
    expect(frame.v.first, greaterThan(98));
    f.close();
  });
  test(
    'Private background replaces pixels even before segmentation responds',
    () {
      final f = FrameFilter(fail);
      final frame = YuvFrame(2, 2, Uint8List(4), Uint8List(1), Uint8List(1));
      f.configure({
        'scene': (
          width: 1,
          height: 1,
          pixels: Uint8List.fromList([0, 255, 0, 255]),
        ),
      });
      f.apply(frame);
      expect(frame.y, everyElement(144));
      f.close();
    },
  );
  test(
    'A sticker needs two consecutive observations and expires after a gap',
    () {
      final result = VisionResult(192, 256)..labels.add('Victory');
      final tracker = GestureTracker();
      expect(tracker.match(result, 'Victory', [], 0), false);
      expect(tracker.match(result, 'Victory', [], 120), true);
      expect(tracker.match(result, 'Victory', [], 501), false);
    },
  );
  test('Custom gestures are invariant to shoulder width', () {
    final r = VisionResult(100, 100);
    Landmark point(double x, double y) => (x: x, y: y, visibility: 1);
    r.pose.addAll({
      0: point(.5, .25),
      11: point(.25, .5),
      12: point(.75, .5),
      13: point(0, .5),
      14: point(1, .5),
    });
    expect(
      matchesSample(r, [
        [0, -.5, -1, 0, 1, 0, 0, 0, 0, 0],
      ]),
      true,
    );
    expect(
      matchesSample(r, [
        [0, -.5, 1, 0, -1, 0, 0, 0, 0, 0],
      ]),
      false,
    );
  });
}
