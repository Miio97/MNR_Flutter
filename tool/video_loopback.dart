// Android emulator regression probe. Only local peers, no network signaling.
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'dart:isolate';

import 'package:flutter/services.dart' show rootBundle;

import 'package:mnr_flutter/services/effects/vision.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mnr_flutter/services/screen_share_service.dart';
import 'package:mnr_flutter/services/camera_service.dart';
import 'package:mnr_flutter/services/audio_service.dart';
import 'package:mnr_flutter/services/media_publisher.dart';
import 'package:mnr_flutter/api/media_api.dart';
import 'package:mnr_flutter/api/signaling_client.dart';
import 'package:permission_handler/permission_handler.dart';

void main() => runApp(const MaterialApp(home: Probe()));

class Probe extends StatefulWidget {
  const Probe({super.key});
  @override
  State<Probe> createState() => _Probe();
}

class _Probe extends State<Probe> {
  final screen = ScreenService();
  Future<void> testScreen() async {
    if (screen.active) {
      await screen.stop();
      log('screen stopped');
      return;
    }
    try {
      final capture = await screen.start(
        fullScreenOnly: true,
        onEnded: () {
          log('projection ended');
          unawaited(screen.stop());
        },
      );
      if (capture == null) {
        log('cancelled');
        return;
      }
      final bytes = await capture.stream
          .getVideoTracks()
          .first
          .captureFrame()
          .timeout(const Duration(seconds: 6));
      log('screen captured ${bytes.lengthInBytes} bytes');
    } catch (e) {
      log('screen error $e');
      await screen.stop();
    }
  }

  final lines = <String>[];
  final view = RTCVideoRenderer();
  void log(String s) {
    debugPrint('MMR_PROBE $s');
    if (mounted) setState(() => lines.add(s));
  }

  @override
  void initState() {
    super.initState();
    unawaited(run());
  }

  @override
  void dispose() {
    unawaited(screen.stop());
    view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Expanded(child: RTCVideoView(view)),
          FilledButton(onPressed: testScreen, child: const Text("Screen test")),
          Text(lines.join('\n'), maxLines: 10),
        ],
      ),
    ),
  );
  Future<void> run() async {
    final camera = CameraService((e) {
      if (e['event'] == 'error') {
        log('ERROR ${e['code']} ${e['details'] ?? ''}');
      }
    });
    final mic = AudioService();
    final api = _LocalApi(view);
    final sender = MediaPublisher(api, (kind) => log('ERROR publish $kind'));
    try {
      if (!await Permission.camera.request().isGranted) {
        throw StateError('camera permission');
      }
      await view.initialize();
      await camera.open();
      await camera.start(true);
      log('camera');
      if (!await sender.publish('VIDEO', camera.stream!, [], direct: false)) {
        throw StateError('publish failed');
      }
      final remote = await api.got.future.timeout(const Duration(seconds: 10));
      Future<int> sample(int amount) async {
        await camera.configure(
          amount == 0
              ? {
                  'BACKGROUND': {
                    'options': {'color': '#00ff00'},
                  },
                }
              : {
                  'FILTER': {
                    'options': {'brightness': amount},
                  },
                },
        );
        await Future<void>.delayed(const Duration(seconds: 3));
        final bytes = await remote.captureFrame().timeout(
          const Duration(seconds: 8),
        );
        final codec = await ui.instantiateImageCodec(
          bytes.asUint8List(),
          targetWidth: 32,
        );
        final image = (await codec.getNextFrame()).image;
        final rgb = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        codec.dispose();
        int total = 0;
        for (int i = 1; i < rgb!.lengthInBytes; i += 4) {
          total += rgb.getUint8(i);
        }
        return total * 4 ~/ rgb.lengthInBytes;
      }

      final bright = await sample(100);
      final dark = await sample(-100);
      log('received bright=$bright dark=$dark');
      if (bright - dark < 60) throw StateError('filter missing in receiver');
      final green = await sample(0);
      log('received green=$green');
      if (green < 180) throw StateError('missing virtual background');
      log('testing models');
      // Use only the bundled meeting samples, never save a participant frame.
      final sampleImage = await rootBundle.load(
        'assets/images/meeting/person0.png',
      );
      final codec = await ui.instantiateImageCodec(
        sampleImage.buffer.asUint8List(),
        targetWidth: 320,
      );
      final portrait = (await codec.getNextFrame()).image;
      final width = portrait.width, height = portrait.height;
      final pixels = (await portrait.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!.buffer.asUint8List();
      portrait.dispose();
      codec.dispose();
      final counts = await _detectSample(width, height, pixels);
      log('model detections $counts');
      if (counts[1] == 0 || counts[4] == 0) {
        throw StateError('Missing face or blendshapes');
      }
      sender.stop('VIDEO');
      await camera.configure({});
      final switched = await camera.switchLens();
      log('switched=$switched front=${camera.isFrontCamera}');
      if (camera.stream != null) {
        await camera.stream!.getVideoTracks().first.captureFrame().timeout(
          const Duration(seconds: 5),
        );
      }
      log('camera responsive');
      await camera.stop();
      if (!await Permission.microphone.request().isGranted) {
        throw StateError('mic permission');
      }
      if (!await mic.enable()) {
        throw StateError('mic unavailable');
      }
      if (!await sender.publish('AUDIO', mic.stream!, [], direct: false)) {
        throw StateError('audio publish failed');
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      final reports = await api.receivers.last.getStats();
      final packets = reports
          .where((r) => r.type == 'inbound-rtp')
          .map((r) => r.values['packetsReceived'])
          .whereType<num>()
          .fold<num>(0, (a, b) => a + b);
      log('audio packets=$packets');
      if (packets <= 0) {
        throw StateError('no audio packets');
      }
      if (lines.any((line) => line.startsWith('ERROR'))) {
        throw StateError('Media processing error');
      }
      log('PASS');
    } catch (e, st) {
      log('FAILED $e $st');
    } finally {
      sender.close();
      view.srcObject = null;
      for (final pc in api.receivers) {
        await closePeer(pc);
      }
      await camera.stop();
      camera.dispose();
      await mic.releaseAll();
      mic.dispose();
      log('closed');
    }
  }
}

class _LocalApi implements MediaApi {
  _LocalApi(this.view);
  final RTCVideoRenderer view;
  final receivers = <RTCPeerConnection>[];
  final got = Completer<MediaStreamTrack>();
  @override
  String get roomId => 'loopback';
  @override
  SignalGateway get signal => throw UnsupportedError('local only');
  @override
  Future<Map<String, dynamic>> send(
    String type, [
    Map<String, dynamic> body = const {},
  ]) async {
    final pc = await createPeerConnection({'iceServers': []});
    receivers.add(pc);
    pc.onTrack = (ev) {
      if (ev.track.kind == 'audio') {
        ev.track.enabled = false;
        return;
      }
      if (ev.streams.isNotEmpty) view.srcObject = ev.streams.first;
      if (!got.isCompleted) got.complete(ev.track);
    };
    await pc.setRemoteDescription(RTCSessionDescription(body['sdp'], 'offer'));
    return {'sdp': await completeSdp(pc, answer: true), 'transport': type};
  }
}

Future<List<int>> _detectSample(int width, int height, Uint8List pixels) =>
    Isolate.run(() {
      final tasks = VisionTasks();
      try {
        final data = tasks.detect((
          width: width,
          height: height,
          pixels: pixels,
          pose: true,
          face: true,
          hands: true,
        ));
        return [
          data.pose.length,
          data.face.length,
          data.hands.length,
          data.mask?.length ?? 0,
          data.scores.length,
        ];
      } finally {
        tasks.close();
      }
    });
