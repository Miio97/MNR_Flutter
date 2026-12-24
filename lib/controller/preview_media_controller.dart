import 'package:flutter/foundation.dart';

import '../services/audio_service.dart';
import '../services/permission_service.dart';
import '../services/preview_camera_service.dart';

/// Kết quả khi người dùng bấm bật/tắt Camera hoặc Micro trên giao diện.
enum MediaToggleOutcome {
  enabled,
  disabled,
  permissionDenied,
  permissionPermanentlyDenied,
  hardwareFailed,
}

/// Điều phối quyền thiết bị, camera và micro cho màn Xem trước camera và trong phòng.
/// Giữ nguyên luồng phần cứng khi chuyển từ Xem trước sang phòng họp, và chỉ
/// giải phóng phần cứng khi người dùng thực sự rời hoặc đóng phòng.
final class PreviewMediaController extends ChangeNotifier {
  PreviewMediaController({
    PermissionService? permission,
    PreviewCameraService? camera,
    AudioService? audio,
  }) : permission = permission ?? PermissionService(),
       camera = camera ?? PreviewCameraService(),
       audio = audio ?? AudioService() {
    this.camera.addListener(_forward);
    this.audio.addListener(_forward);
  }

  final PermissionService permission;
  final PreviewCameraService camera;
  final AudioService audio;
  bool _disposed = false;

  bool get micEnabled => audio.enabled;
  bool get cameraEnabled => camera.enabled;
  List<MediaDeviceOption> get micDevices => audio.devices;
  List<MediaDeviceOption> get cameraDevices => camera.devices;

  void _forward() {
    if (!_disposed) notifyListeners();
  }

  /// Thử nạp danh sách thiết bị ban đầu (nếu hệ điều hành đã từng cấp quyền).
  Future<void> loadInitialDevices() async {
    await Future.wait([
      camera.refreshDevices(),
      audio.refreshDevices(),
    ]);
  }

  /// Bật/tắt micro. Lần đầu bật sẽ xin quyền hệ điều hành; các lần sau không hỏi lại.
  Future<MediaToggleOutcome> toggleMic() async {
    if (audio.enabled) {
      await audio.disable();
      return MediaToggleOutcome.disabled;
    }
    final perm = await permission.requestMicrophone();
    if (perm == DevicePermissionResult.permanentlyDenied) {
      return MediaToggleOutcome.permissionPermanentlyDenied;
    }
    if (perm != DevicePermissionResult.granted) {
      return MediaToggleOutcome.permissionDenied;
    }
    final ok = await audio.enable();
    return ok ? MediaToggleOutcome.enabled : MediaToggleOutcome.hardwareFailed;
  }

  /// Bật/tắt camera. Lần đầu bật sẽ xin quyền hệ điều hành; các lần sau không hỏi lại.
  Future<MediaToggleOutcome> toggleCamera() async {
    if (camera.enabled) {
      await camera.disable();
      return MediaToggleOutcome.disabled;
    }
    final perm = await permission.requestCamera();
    if (perm == DevicePermissionResult.permanentlyDenied) {
      return MediaToggleOutcome.permissionPermanentlyDenied;
    }
    if (perm != DevicePermissionResult.granted) {
      return MediaToggleOutcome.permissionDenied;
    }
    final ok = await camera.enable();
    return ok ? MediaToggleOutcome.enabled : MediaToggleOutcome.hardwareFailed;
  }

  /// Chọn thiết bị micro cụ thể theo [deviceId].
  Future<void> selectMicDevice(String deviceId) => audio.selectDevice(deviceId);

  /// Chọn thiết bị camera cụ thể theo [deviceId].
  Future<void> selectCameraDevice(String deviceId) =>
      camera.selectDevice(deviceId);

  /// Mở trang Cài đặt ứng dụng của hệ điều hành khi quyền bị từ chối vĩnh viễn.
  Future<bool> openAppSettings() => permission.openAppSettings();

  /// Dừng và giải phóng toàn bộ stream camera & micro khi rời/đóng phòng.
  Future<void> releaseAll() async {
    await Future.wait([
      camera.releaseAll(),
      audio.releaseAll(),
    ]);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    camera.removeListener(_forward);
    audio.removeListener(_forward);
    camera.dispose();
    audio.dispose();
    super.dispose();
  }
}
