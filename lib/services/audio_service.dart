import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'preview_camera_service.dart';

/// Trừu tượng hóa truy cập micro thu âm để chạy thật qua `flutter_webrtc`
/// và giả lập sạch trong bài kiểm thử.
abstract interface class AudioHardwareGateway {
  Future<List<MediaDeviceOption>> enumerateAudioInputs();
  Future<MediaStream?> openAudioStream({String? deviceId});
  Future<void> selectAudioInput(String deviceId);
  Future<void> stopStream(MediaStream? stream);
}

final class _WebRtcAudioGateway implements AudioHardwareGateway {
  const _WebRtcAudioGateway();

  static String _friendlyMicLabel(String rawLabel, int index) {
    final trimmed = rawLabel.trim();
    final lower = trimmed.toLowerCase();
    if (lower.contains('bluetooth')) return 'Micro Bluetooth';
    if (lower.contains('wired') || lower.contains('headset')) {
      return 'Micro tai nghe';
    }
    if (lower.contains('speakerphone')) return 'Micro loa ngoài';
    if (lower.contains('earpiece') || lower.contains('builtin') || lower == 'default') {
      return 'Micro trên máy';
    }
    if (trimmed.isNotEmpty) return trimmed;
    return index == 0 ? 'Micro mặc định' : 'Micro ${index + 1}';
  }

  @override
  Future<List<MediaDeviceOption>> enumerateAudioInputs() async {
    final all = await navigator.mediaDevices.enumerateDevices();
    final audios = all.where((d) => d.kind == 'audioinput').toList();
    return List.unmodifiable([
      for (int i = 0; i < audios.length; i++)
        MediaDeviceOption(
          deviceId: audios[i].deviceId,
          label: _friendlyMicLabel(audios[i].label, i),
        ),
    ]);
  }

  @override
  Future<MediaStream?> openAudioStream({String? deviceId}) async {
    if (deviceId != null && deviceId.isNotEmpty) {
      await selectAudioInput(deviceId);
      try {
        return await navigator.mediaDevices.getUserMedia({
          'video': false,
          'audio': {
            'deviceId': {'exact': deviceId},
          },
        });
      } catch (_) {
        return navigator.mediaDevices.getUserMedia({
          'video': false,
          'audio': {
            'optional': [
              {'sourceId': deviceId},
            ],
          },
        });
      }
    }
    return navigator.mediaDevices.getUserMedia({'video': false, 'audio': true});
  }

  @override
  Future<void> selectAudioInput(String deviceId) async {
    try {
      await Helper.selectAudioInput(deviceId);
    } catch (_) {
      // Một số nền tảng chọn thiết bị qua constraints của getUserMedia.
    }
  }

  @override
  Future<void> stopStream(MediaStream? stream) async {
    if (stream == null) return;
    for (final track in stream.getTracks()) {
      try {
        await track.stop();
      } catch (_) {}
    }
    try {
      await stream.dispose();
    } catch (_) {}
  }
}

/// Quản lý micro thu âm và danh sách thiết bị thu âm cho xem trước và cuộc họp.
final class AudioService extends ChangeNotifier {
  AudioService({AudioHardwareGateway? gateway})
    : _gateway = gateway ?? const _WebRtcAudioGateway();

  final AudioHardwareGateway _gateway;

  List<MediaDeviceOption> _devices = const [];
  String? _selectedDeviceId;
  MediaStream? _stream;
  bool _enabled = false;
  bool _busy = false;
  bool _disposed = false;

  List<MediaDeviceOption> get devices => _devices;
  String? get selectedDeviceId => _selectedDeviceId;
  MediaStream? get stream => _stream;
  bool get enabled => _enabled;
  bool get busy => _busy;

  MediaDeviceOption? get selectedDevice {
    if (_devices.isEmpty) return null;
    for (final d in _devices) {
      if (d.deviceId == _selectedDeviceId) return d;
    }
    return _devices.first;
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  /// Liệt kê các thiết bị thu âm hiện có.
  Future<void> refreshDevices() async {
    if (_disposed) return;
    try {
      final list = await _gateway.enumerateAudioInputs();
      if (_disposed) return;
      _devices = list;
      if (_devices.isNotEmpty &&
          !_devices.any((d) => d.deviceId == _selectedDeviceId)) {
        _selectedDeviceId = _devices.first.deviceId;
      }
      _publish();
    } catch (_) {}
  }

  /// Bật micro với thiết bị thu âm đang chọn.
  Future<bool> enable({String? deviceId}) async {
    if (_disposed || _busy) return _enabled;
    _busy = true;
    _publish();

    try {
      await refreshDevices();
      if (deviceId != null) {
        _selectedDeviceId = deviceId;
      }
      final oldStream = _stream;
      final nextStream = await _gateway.openAudioStream(
        deviceId: _selectedDeviceId,
      );
      if (_disposed) {
        await _gateway.stopStream(nextStream);
        return false;
      }
      _stream = nextStream;
      _enabled = true;
      if (oldStream != null && oldStream != nextStream) {
        await _gateway.stopStream(oldStream);
      }
      await refreshDevices();
      return true;
    } catch (_) {
      _enabled = false;
      return false;
    } finally {
      if (!_disposed) {
        _busy = false;
        _publish();
      }
    }
  }

  /// Tắt micro (dừng thu âm, giữ thiết bị đã chọn).
  Future<void> disable() async {
    if (_disposed) return;
    final oldStream = _stream;
    _stream = null;
    _enabled = false;
    _publish();
    await _gateway.stopStream(oldStream);
  }

  /// Chuyển sang thiết bị thu âm khác theo [deviceId].
  Future<void> selectDevice(String deviceId) async {
    if (_disposed || _selectedDeviceId == deviceId) return;
    _selectedDeviceId = deviceId;
    _publish();
    if (_enabled) {
      await enable(deviceId: deviceId);
    } else {
      await _gateway.selectAudioInput(deviceId);
    }
  }

  /// Giải phóng hoàn toàn stream thu âm khi rời phòng.
  Future<void> releaseAll() async {
    final oldStream = _stream;
    _stream = null;
    _enabled = false;
    _publish();
    await _gateway.stopStream(oldStream);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final oldStream = _stream;
    _stream = null;
    _gateway.stopStream(oldStream);
    super.dispose();
  }
}
