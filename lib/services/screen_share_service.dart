import 'dart:async';
import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

const String _stopNotificationButtonId = 'mmr_stop_screen_share';
const String _stopNotificationAction = 'stop_screen_share';

/// Điểm vào nền của `flutter_foreground_task` để lắng nghe nút "Dừng chia sẻ"
/// ngay trên thanh thông báo Android khi ứng dụng đang chạy nền.
@pragma('vm:entry-point')
void screenShareTaskCallback() {
  FlutterForegroundTask.setTaskHandler(_ScreenShareTaskHandler());
}

final class _ScreenShareTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  @override
  void onNotificationButtonPressed(String id) {
    if (id == _stopNotificationButtonId) {
      FlutterForegroundTask.sendDataToMain(_stopNotificationAction);
    }
  }
}

/// Kết quả mở luồng chia sẻ màn hình (và âm thanh hệ thống nếu thiết bị hỗ trợ).
final class ScreenShareCapture {
  const ScreenShareCapture({
    required this.stream,
    required this.hasAudio,
    this.audioNotice,
  });

  final MediaStream stream;
  final bool hasAudio;
  final String? audioNotice;
}

/// Quản lý quyền MediaProjection, dịch vụ foreground Android và track màn hình/âm thanh.
///
/// Quyền MediaProjection trên Android chỉ có hiệu lực cho một phiên chia sẻ duy nhất
/// và không bao giờ được tự khôi phục sau khi mất kết nối.
class ScreenService {
  MediaStream? stream;
  int _epoch = 0;
  bool starting = false;
  bool _foreground = false;
  bool _audioActive = false;
  bool _appOnly = false;
  void Function()? _onEnded;
  bool _taskCallbackRegistered = false;

  bool get isSupportedPlatform => Platform.isAndroid;
  bool get active => stream != null;
  bool get audioActive => active && _audioActive;
  bool get appOnly => _appOnly;

  void _handleTaskData(Object data) {
    if (data == _stopNotificationAction && active) {
      _onEnded?.call();
    }
  }

  void _registerTaskCallback() {
    if (_taskCallbackRegistered) return;
    _taskCallbackRegistered = true;
    try {
      FlutterForegroundTask.initCommunicationPort();
      FlutterForegroundTask.addTaskDataCallback(_handleTaskData);
    } catch (_) {
      _taskCallbackRegistered = false;
    }
  }

  /// Xin quyền MediaProjection mới cho lần chia sẻ này, bật dịch vụ foreground kèm nút
  /// "Dừng chia sẻ" và mở `getDisplayMedia` (kèm âm thanh hệ thống nếu [shareAudio] bật).
  Future<ScreenShareCapture?> start({
    required bool fullScreenOnly,
    bool shareAudio = false,
    required void Function() onEnded,
  }) async {
    if (!isSupportedPlatform || starting || active) return null;
    final epoch = ++_epoch;
    starting = true;
    _onEnded = onEnded;
    _appOnly = !fullScreenOnly;
    try {
      if (!await Helper.requestCapturePermission(
            fullScreenOnly: fullScreenOnly,
          ) ||
          epoch != _epoch) {
        return null;
      }

      _registerTaskCallback();
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'mmr_projection',
          channelName: 'Chia sẻ màn hình',
          channelDescription:
              'Hiển thị trạng thái chia sẻ màn hình và nút dừng nhanh.',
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
        notificationText: shareAudio
            ? 'Đang phát màn hình và âm thanh hệ thống.'
            : 'Mở Mini Meeting Room hoặc nhấn Dừng để kết thúc.',
        notificationButtons: const [
          NotificationButton(
            id: _stopNotificationButtonId,
            text: 'Dừng chia sẻ',
          ),
        ],
        callback: screenShareTaskCallback,
      );
      if (status is ServiceRequestFailure) throw status.error;
      _foreground = true;
      if (epoch != _epoch) {
        await stop();
        return null;
      }

      MediaStream input;
      String? audioNotice;
      if (shareAudio) {
        try {
          input = await navigator.mediaDevices.getDisplayMedia({
            'video': true,
            'audio': true,
          });
          if (input.getAudioTracks().isEmpty) {
            audioNotice = 'Thiết bị hoặc ứng dụng đang mở không cung cấp âm thanh hệ thống. Đang chia sẻ hình ảnh màn hình.';
          }
        } catch (_) {
          input = await navigator.mediaDevices.getDisplayMedia({
            'video': true,
            'audio': false,
          });
          audioNotice = 'Thiết bị không hỗ trợ thu âm thanh hệ thống. Đang chia sẻ hình ảnh màn hình.';
        }
      } else {
        input = await navigator.mediaDevices.getDisplayMedia({
          'video': true,
          'audio': false,
        });
      }

      stream = input;
      _audioActive = shareAudio && input.getAudioTracks().isNotEmpty;
      if (epoch != _epoch) {
        await stop();
        return null;
      }

      if (shareAudio && !_audioActive) {
        await updateNotification(sharingAudio: false);
      }

      final videoTracks = input.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        videoTracks.first.onEnded = () {
          if (epoch == _epoch) onEnded();
        };
      }
      return ScreenShareCapture(
        stream: input,
        hasAudio: _audioActive,
        audioNotice: audioNotice,
      );
    } catch (_) {
      await stop();
      rethrow;
    } finally {
      starting = false;
    }
  }

  /// Tắt riêng track âm thanh chia sẻ giữa chừng mà vẫn giữ hình ảnh màn hình.
  Future<void> stopAudioTrack() async {
    final current = stream;
    if (current == null || !_audioActive) return;
    _audioActive = false;
    for (final track in current.getAudioTracks().toList()) {
      track.onEnded = null;
      try {
        await track.stop();
      } catch (_) {}
      try {
        await current.removeTrack(track);
      } catch (_) {}
    }
    await updateNotification(sharingAudio: false);
  }

  /// Cập nhật nội dung thông báo foreground khi trạng thái âm thanh chia sẻ thay đổi.
  Future<void> updateNotification({required bool sharingAudio}) async {
    if (!_foreground) return;
    try {
      await FlutterForegroundTask.updateService(
        notificationTitle: 'Đang chia sẻ màn hình',
        notificationText: sharingAudio
            ? 'Đang phát màn hình và âm thanh hệ thống.'
            : 'Mở Mini Meeting Room hoặc nhấn Dừng để kết thúc.',
      );
    } catch (_) {}
  }

  Future<void> stop() async {
    _epoch++;
    _audioActive = false;
    _onEnded = null;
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
      try {
        await FlutterForegroundTask.stopService();
      } catch (_) {}
    }
  }
}
