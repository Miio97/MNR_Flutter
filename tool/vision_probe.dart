// Local Android regression test. Camera is opt-in and intended for an AVD.
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:mnr_flutter/services/camera_service.dart';
import 'package:mnr_flutter/services/effects/vision.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

const _tag = 'MMR_VISION_PROBE';

@pragma('vm:entry-point')
void _background() {
  Workmanager().executeTask((_, data) async {
    debugPrint('$_tag worker started');
    await SharedPreferencesAsync().setString(_tag, data!['run'] as String);
    return true;
  });
}

Future<void> _models() => Isolate.run(() {
  final tasks = VisionTasks();
  try {
    for (final (pose, face, hand) in [
      (false, true, false),
      (false, false, true),
      (true, true, true),
    ]) {
      final data = tasks.detect((
        width: 192,
        height: 256,
        pixels: Uint8List(192 * 256 * 4),
        pose: pose,
        face: face,
        hands: hand,
      ));
      if (data.width != 192 || data.height != 256) {
        throw StateError('Unexpected image size');
      }
      debugPrint('$_tag models pose=$pose face=$face hands=$hand OK');
    }
  } finally {
    tasks.close();
  }
});

Future<void> _camera({bool beforeStart = false}) async {
  final sample = Completer<String?>();
  final camera = CameraService((event) {
    if (event['event'] == 'error' && !sample.isCompleted) {
      sample.complete('${event['code']} ${event['stage'] ?? ''}');
    }
  });
  camera.onVision = (time, face, palm) {
    if (!sample.isCompleted) sample.complete();
  };
  try {
    await camera.open();
    if (beforeStart) await camera.observeVision(true, true);
    await camera.start(true);
    if (!beforeStart) await camera.observeVision(true, true);
    final error = await sample.future.timeout(const Duration(seconds: 20));
    if (error != null) throw StateError(error);
  } finally {
    await camera.stop();
    camera.dispose();
  }
}

Future<void> _worker() async {
  final run = DateTime.now().microsecondsSinceEpoch.toString();
  final prefs = SharedPreferencesAsync();
  await Workmanager().initialize(_background);
  final name = 'vision-check-$run';
  await Workmanager().registerOneOffTask(
    name,
    'vision-check',
    inputData: {'run': run},
  );
  final clock = Stopwatch()..start();
  while (clock.elapsed < const Duration(seconds: 30)) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (await prefs.getString(_tag) == run &&
        !await Workmanager().isScheduledByUniqueName(name)) {
      await prefs.remove(_tag);
      return;
    }
  }
  throw TimeoutException('Background engine did not finish');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  var errors = 0;
  Future<void> check(String title, Future<void> Function() run) async {
    try {
      await run();
      debugPrint('$_tag $title OK');
    } catch (e, stack) {
      errors++;
      debugPrint(
        '$_tag $title failed ${e.runtimeType} ${e is StateError ? e.message : ''} ${stack.toString().split("\n").first}',
      );
    }
  }

  await check('initial', _models);
  if (const bool.fromEnvironment('MMR_VIRTUAL_CAMERA')) {
    await check('first camera', _camera);
    await check('background task', _worker);
    await check('after worker camera', _camera);
    await check('reopened camera', () => _camera(beforeStart: true));
    await check('after worker models', _models);
  }
  debugPrint('$_tag END errors=$errors');
}
