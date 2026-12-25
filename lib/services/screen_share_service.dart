import 'dart:async';
import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Android consent belongs to one projection. Never restore it on reconnect.
class ScreenService {
  MediaStream? stream;
  int _epoch = 0;
  bool starting = false, _foreground = false;
  bool get active => stream != null;
  Future<MediaStream?> start({
    required bool fullScreenOnly,
    required void Function() onEnded,
  }) async {
    if (!Platform.isAndroid || starting || active) return null;
    final epoch = ++_epoch;
    starting = true;
    try {
      if (!await Helper.requestCapturePermission(
            fullScreenOnly: fullScreenOnly,
          ) ||
          epoch != _epoch) {
        return null;
      }
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'mmr_projection',
          channelName: 'Chia sẻ màn hình',
        ),
        iosNotificationOptions: const IOSNotificationOptions(),
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.nothing(),
          allowAutoRestart: false,
          stopWithTask: true,
        ),
      );
      final status = await FlutterForegroundTask.startService(
        serviceTypes: [ForegroundServiceTypes.mediaProjection],
        notificationTitle: 'Đang chia sẻ màn hình',
        notificationText: 'Mở Mini Meeting Room để dừng chia sẻ.',
      );
      if (status is ServiceRequestFailure) throw status.error;
      _foreground = true;
      if (epoch != _epoch) {
        await stop();
        return null;
      }
      final input = await navigator.mediaDevices.getDisplayMedia({
        'video': true,
        'audio': false,
      });
      stream = input;
      if (epoch != _epoch) {
        await stop();
        return null;
      }
      input.getVideoTracks().first.onEnded = () {
        if (epoch == _epoch) onEnded();
      };
      return input;
    } catch (_) {
      await stop();
      rethrow;
    } finally {
      starting = false;
    }
  }

  Future<void> stop() async {
    _epoch++;
    final old = stream;
    stream = null;
    for (final track in old?.getTracks() ?? <MediaStreamTrack>[]) {
      track.onEnded = null;
      try {
        await track.stop();
      } catch (_) {}
    }
    try {
      await old?.dispose();
    } catch (_) {}
    if (_foreground) {
      _foreground = false;
      await FlutterForegroundTask.stopService();
    }
  }
}
