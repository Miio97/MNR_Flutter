import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Thông tin một thiết bị phần cứng (camera hoặc micro thu âm).
final class MediaDeviceOption {
  final String deviceId;
  final String label;
  final bool isFrontFacing;

  const MediaDeviceOption({
    required this.deviceId,
    required this.label,
    this.isFrontFacing = false,
  });
}

/// Trừu tượng hóa truy cập phần cứng camera để chạy thật qua `flutter_webrtc`
/// và giả lập sạch trong bài kiểm thử widget/đơn vị.
abstract interface class CameraHardwareGateway {
  Future<List<MediaDeviceOption>> enumerateVideoInputs();
  Future<RTCVideoRenderer?> createRenderer();
  Future<MediaStream?> openVideoStream({
    String? deviceId,
    required bool preferFront,
  });
  Future<void> attachStream(RTCVideoRenderer? renderer, MediaStream? stream);
  Future<void> stopStream(MediaStream? stream);
  Future<void> disposeRenderer(RTCVideoRenderer? renderer);
}

final class _WebRtcCameraGateway implements CameraHardwareGateway {
  const _WebRtcCameraGateway();

  static bool _looksFront(String raw) {
    final lower = raw.toLowerCase();
    return lower.contains('front') ||
        lower.contains('trước') ||
        lower.contains('user') ||
        lower.contains('selfie') ||
        lower == 'camera 1';
  }

  static bool _looksBack(String raw) {
    final lower = raw.toLowerCase();
    return lower.contains('back') ||
        lower.contains('rear') ||
        lower.contains('sau') ||
        lower.contains('environment') ||
        lower == 'camera 0';
  }

  static String _friendlyCameraLabel(String rawLabel, int index) {
    final trimmed = rawLabel.trim();
    if (_looksFront(trimmed)) return 'Camera trước';
    if (_looksBack(trimmed)) return 'Camera sau';
    if (trimmed.isNotEmpty) return trimmed;
    return index == 0 ? 'Camera trước' : 'Camera ${index + 1}';
  }

  @override
  Future<List<MediaDeviceOption>> enumerateVideoInputs() async {
    final all = await navigator.mediaDevices.enumerateDevices();
    final videos = all.where((d) => d.kind == 'videoinput').toList();
    final options = <MediaDeviceOption>[];
    for (int i = 0; i < videos.length; i++) {
      final d = videos[i];
      final raw = d.label;
      final front = _looksFront(raw) || (!_looksBack(raw) && i == 0);
      options.add(
        MediaDeviceOption(
          deviceId: d.deviceId,
          label: _friendlyCameraLabel(raw, i),
          isFrontFacing: front,
        ),
      );
    }
    return List.unmodifiable(options);
  }

  @override
  Future<RTCVideoRenderer?> createRenderer() async {
    final renderer = RTCVideoRenderer();
    await renderer.initialize();
    return renderer;
  }

  @override
  Future<MediaStream?> openVideoStream({
    String? deviceId,
    required bool preferFront,
  }) async {
    if (deviceId != null && deviceId.isNotEmpty) {
      try {
        return await navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {
            'deviceId': {'exact': deviceId},
          },
        });
      } catch (_) {
        return navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {
            'optional': [
              {'sourceId': deviceId},
            ],
          },
        });
      }
    }
    return navigator.mediaDevices.getUserMedia({
      'audio': false,
      'video': {'facingMode': preferFront ? 'user' : 'environment'},
    });
  }

  @override
  Future<void> attachStream(
    RTCVideoRenderer? renderer,
    MediaStream? stream,
  ) async {
    if (renderer != null) {
      renderer.srcObject = stream;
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

  @override
  Future<void> disposeRenderer(RTCVideoRenderer? renderer) async {
    if (renderer == null) return;
    try {
      renderer.srcObject = null;
      await renderer.dispose();
    } catch (_) {}
  }
}

/// Mở, chuyển và giải phóng camera dùng cho xem trước và giữ luồng trong phòng.
final class PreviewCameraService extends ChangeNotifier {
  PreviewCameraService({CameraHardwareGateway? gateway})
    : _gateway = gateway ?? const _WebRtcCameraGateway();

  final CameraHardwareGateway _gateway;

  List<MediaDeviceOption> _devices = const [];
  String? _selectedDeviceId;
  RTCVideoRenderer? _renderer;
  MediaStream? _stream;
  bool _enabled = false;
  bool _busy = false;
  bool _disposed = false;

  List<MediaDeviceOption> get devices => _devices;
  String? get selectedDeviceId => _selectedDeviceId;
  RTCVideoRenderer? get renderer => _renderer;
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

  bool get isFrontCamera => selectedDevice?.isFrontFacing ?? true;

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  /// Liệt kê các camera hiện có trên thiết bị.
  Future<void> refreshDevices() async {
    if (_disposed) return;
    try {
      final list = await _gateway.enumerateVideoInputs();
      if (_disposed) return;
      _devices = list;
      if (_devices.isNotEmpty) {
        final exists = _devices.any((d) => d.deviceId == _selectedDeviceId);
        if (!exists) {
          final front = _devices.where((d) => d.isFrontFacing).firstOrNull;
          _selectedDeviceId = (front ?? _devices.first).deviceId;
        }
      }
      _publish();
    } catch (_) {
      // Bỏ qua nếu nền tảng chưa cấp quyền đọc danh sách trước khi xin quyền.
    }
  }

  /// Bật camera với thiết bị đã chọn (hoặc camera trước mặc định).
  Future<bool> enable({String? deviceId}) async {
    if (_disposed || _busy) return _enabled;
    _busy = true;
    _publish();

    try {
      await refreshDevices();
      if (deviceId != null) {
        _selectedDeviceId = deviceId;
      }
      _renderer ??= await _gateway.createRenderer();
      final oldStream = _stream;
      final preferFront = selectedDevice?.isFrontFacing ?? true;
      final nextStream = await _gateway.openVideoStream(
        deviceId: _selectedDeviceId,
        preferFront: preferFront,
      );
      if (_disposed) {
        await _gateway.stopStream(nextStream);
        return false;
      }
      await _gateway.attachStream(_renderer, nextStream);
      _stream = nextStream;
      _enabled = true;
      if (oldStream != null && oldStream != nextStream) {
        await _gateway.stopStream(oldStream);
      }
      // Sau khi mở stream lần đầu, OS trả đầy đủ nhãn và danh sách camera.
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

  /// Tắt camera (dừng ngay phần cứng thu hình, giữ lựa chọn thiết bị).
  Future<void> disable() async {
    if (_disposed) return;
    final oldStream = _stream;
    _stream = null;
    _enabled = false;
    await _gateway.attachStream(_renderer, null);
    _publish();
    await _gateway.stopStream(oldStream);
  }

  /// Chuyển sang camera khác theo [deviceId]. Nếu đang bật thì đổi luồng ngay.
  Future<void> selectDevice(String deviceId) async {
    if (_disposed || _selectedDeviceId == deviceId) return;
    _selectedDeviceId = deviceId;
    _publish();
    if (_enabled) {
      await enable(deviceId: deviceId);
    }
  }

  /// Giải phóng hoàn toàn stream và renderer khi thoát khỏi phòng về Trang chủ.
  Future<void> releaseAll() async {
    final oldStream = _stream;
    final oldRenderer = _renderer;
    _stream = null;
    _renderer = null;
    _enabled = false;
    _publish();
    await _gateway.stopStream(oldStream);
    await _gateway.disposeRenderer(oldRenderer);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final oldStream = _stream;
    final oldRenderer = _renderer;
    _stream = null;
    _renderer = null;
    _gateway.stopStream(oldStream);
    _gateway.disposeRenderer(oldRenderer);
    super.dispose();
  }
}
