import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../model/media_device.dart';

export '../model/media_device.dart';

/// Trừu tượng hóa truy cập micro thu âm và định tuyến loa/tai nghe qua `flutter_webrtc`.
abstract interface class AudioHardwareGateway {
  Future<List<MediaDeviceOption>> enumerateAudioInputs();
  Future<MediaStream?> openAudioStream({String? deviceId});
  Future<void> selectAudioInput(String deviceId);
  Future<void> setSpeakerphoneOn(bool enabled);
  Future<void> stopStream(MediaStream? stream);
}

/// Định tuyến riêng từng đầu ra khi nền tảng hỗ trợ.
abstract interface class AudioRoutingGateway implements AudioHardwareGateway {
  Future<List<MediaDeviceOption>> enumerateAudioOutputs();
  Future<void> selectAudioOutput(String deviceId);
  Stream<void> get deviceChanges;
}

final class _WebRtcAudioGateway implements AudioRoutingGateway {
  const _WebRtcAudioGateway();

  static bool get _isHeadlessTest => !Platform.isAndroid && !Platform.isIOS;

  // flutter_webrtc chỉ cung cấp một callback cho toàn ứng dụng.
  static final _changes = StreamController<void>.broadcast(
    onListen: () => navigator.mediaDevices.ondevicechange = _changed,
    onCancel: () {
      if (navigator.mediaDevices.ondevicechange == _changed) {
        navigator.mediaDevices.ondevicechange = null;
      }
    },
  );
  static void _changed(dynamic event) => _changes.add(null);

  @override
  Stream<void> get deviceChanges =>
      _isHeadlessTest ? const Stream.empty() : _changes.stream;

  Future<List<MediaDeviceOption>> _devices({required bool input}) async {
    // Chỉ đọc danh sách. Không xin quyền thu hoặc mở luồng trong Cài đặt.
    final devices = await Helper.enumerateDevices(
      input ? 'audioinput' : 'audiooutput',
    );
    final seen = <String>{};
    return [
      for (final d in devices)
        if (d.deviceId.isNotEmpty && seen.add(d.deviceId))
          MediaDeviceOption(
            deviceId: d.deviceId,
            label: Platform.isIOS && d.label.isNotEmpty
                ? d.label
                : input
                ? AudioService.inputLabel(d.deviceId)
                : AudioService.outputLabel(d.deviceId),
          ),
    ];
  }

  @override
  Future<List<MediaDeviceOption>> enumerateAudioInputs() async {
    if (_isHeadlessTest) {
      return const [
        MediaDeviceOption(deviceId: 'microphone-', label: 'Mic chính'),
      ];
    }
    return _devices(input: true);
  }

  @override
  Future<List<MediaDeviceOption>> enumerateAudioOutputs() async {
    if (_isHeadlessTest) {
      return const [
        MediaDeviceOption(deviceId: 'speaker', label: 'Loa ngoài'),
        MediaDeviceOption(deviceId: 'earpiece', label: 'Loa thoại'),
      ];
    }
    return _devices(input: false);
  }

  @override
  Future<void> selectAudioOutput(String deviceId) async {
    if (!_isHeadlessTest) await Helper.selectAudioOutput(deviceId);
  }

  @override
  Future<MediaStream?> openAudioStream({String? deviceId}) async {
    if (_isHeadlessTest) return null;
    if (deviceId != null && deviceId.isNotEmpty) {
      await selectAudioInput(deviceId);
    }
    // Trên Android/iOS, Helper.selectAudioInput định tuyến đầu thu phần cứng
    // ('microphone-bottom', 'bluetooth', 'wired-headset'). Không truyền mã định tuyến
    // giả này vào deviceId exact của getUserMedia để tránh lỗi mở luồng thu âm.
    try {
      return await navigator.mediaDevices.getUserMedia({
        'video': false,
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
      });
    } catch (_) {
      return navigator.mediaDevices.getUserMedia({
        'video': false,
        'audio': true,
      });
    }
  }

  @override
  Future<void> selectAudioInput(String deviceId) async {
    if (_isHeadlessTest) return;
    try {
      await Helper.selectAudioInput(deviceId);
    } catch (_) {
      // Một số nền tảng chọn thiết bị qua constraints của getUserMedia.
    }
  }

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    if (_isHeadlessTest) return;
    try {
      await Helper.setSpeakerphoneOn(enabled);
    } catch (_) {
      // Bỏ qua trên môi trường kiểm thử không có plugin âm thanh gốc.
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

/// Quản lý micro thu âm, chọn thiết bị thu và điều khiển Loa ngoài / Loa thoại.
final class AudioService extends ChangeNotifier {
  AudioService({
    AudioHardwareGateway? gateway,
    bool initialSpeakerphone = true,
    String? initialInputId,
    String? initialOutputId,
  }) : _gateway = gateway ?? const _WebRtcAudioGateway(),
       _preferredInputId = initialInputId ?? 'auto',
       _privateOutputId =
           initialOutputId == null || initialOutputId == 'speaker'
           ? 'auto'
           : initialOutputId,
       _speakerphoneOn = initialOutputId == null
           ? initialSpeakerphone
           : initialOutputId == 'speaker';

  static Future<List<MediaDeviceOption>> loadInputs() =>
      const _WebRtcAudioGateway().enumerateAudioInputs();

  static Future<List<MediaDeviceOption>> loadOutputs() =>
      const _WebRtcAudioGateway().enumerateAudioOutputs();

  // Android flutter_webrtc 1.8 dùng microphone-<address> cho mic tích hợp
  // và dùng cùng mã loại cho đầu thu và đầu phát của tai nghe.
  static String inputLabel(String id) => switch (id) {
    'auto' => 'Tự động',
    'bluetooth' => 'Mic Bluetooth',
    'wired-headset' => 'Mic tai nghe có dây',
    'microphone-bottom' => 'Mic dưới',
    'microphone-top' => 'Mic trên',
    'microphone-back' => 'Mic sau',
    'microphone-front' => 'Mic trước',
    'builtin' => 'Mic trên máy',
    'microphone-' => 'Mic chính',
    _ when id.startsWith('microphone-') =>
      'Mic trên máy (${id.substring('microphone-'.length)})',
    _ => 'Mic thiết bị',
  };

  static String outputLabel(String id) => switch (id) {
    'speaker' => 'Loa ngoài',
    'earpiece' => 'Loa thoại',
    'bluetooth' => 'Tai nghe Bluetooth',
    'wired-headset' => 'Tai nghe có dây',
    _ => 'Tự động',
  };

  final AudioHardwareGateway _gateway;
  final String _privateOutputId;
  String _preferredInputId;
  StreamSubscription<void>? _deviceChanges;
  String? _lastRequestedRoute;
  int _routeGeneration = 0;

  List<MediaDeviceOption> _devices = const [];
  String? _selectedDeviceId;
  int _generation = 0;
  MediaStream? _stream;
  bool _enabled = false;
  bool _speakerphoneOn;
  bool _busy = false;
  bool _disposed = false;

  // Phòng chờ chỉ hiển thị một mic tích hợp. WebRTC vẫn nhận ID phần cứng.
  List<MediaDeviceOption> get devices {
    final seen = <String>{};
    return [
      for (final device in _devices)
        if (device.deviceId.startsWith('microphone-')) ...[
          if (seen.add('builtin'))
            MediaDeviceOption(
              deviceId: device.deviceId,
              label: inputLabel('builtin'),
            ),
        ] else if (seen.add(device.deviceId))
          device,
    ];
  }

  String? get selectedDeviceId => _selectedDeviceId;
  MediaStream? get stream => _stream;
  bool get enabled => _enabled;
  bool get speakerphoneOn => _speakerphoneOn;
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

  String? _resolveInput() {
    final ids = _devices.map((d) => d.deviceId);
    if (ids.contains(_preferredInputId)) return _preferredInputId;
    final builtIn = ids.where((id) => id.startsWith('microphone-')).firstOrNull;
    if ((_preferredInputId == 'builtin' ||
            _preferredInputId.startsWith('microphone-')) &&
        builtIn != null) {
      return builtIn;
    }
    if (!_speakerphoneOn && _privateOutputId != 'earpiece') {
      if (ids.contains(_privateOutputId)) return _privateOutputId;
      if (ids.contains('bluetooth')) return 'bluetooth';
      if (ids.contains('wired-headset')) return 'wired-headset';
    }
    return builtIn ?? ids.firstOrNull;
  }

  /// Giữ ưu tiên khi tháo tai nghe, chỉ đổi thiết bị đang dùng.
  Future<void> refreshDevices() async {
    if (_disposed) return;
    try {
      final list = await _gateway.enumerateAudioInputs();
      if (_disposed) return;
      _devices = list;
      final inputId = _resolveInput();
      final changed = inputId != _selectedDeviceId;
      _selectedDeviceId = inputId;
      _publish();
      if (changed && _enabled && inputId != null) {
        await _gateway.selectAudioInput(inputId);
      }
    } catch (_) {}
  }

  Future<void> applyOutput() => _routeOutput(force: true);

  Future<void> _routeOutput({required bool force}) async {
    if (_disposed) return;
    final generation = ++_routeGeneration;
    final gateway = _gateway;
    var route = _speakerphoneOn ? 'speaker' : 'auto';
    if (gateway is AudioRoutingGateway) {
      _deviceChanges ??= gateway.deviceChanges.listen((_) {
        unawaited(refreshDevices());
        unawaited(_routeOutput(force: false));
      });
      if (!_speakerphoneOn) {
        try {
          final ids = (await gateway.enumerateAudioOutputs()).map(
            (d) => d.deviceId,
          );
          route = [
            _privateOutputId,
            'bluetooth',
            'wired-headset',
            'earpiece',
          ].firstWhere(ids.contains, orElse: () => 'auto');
        } catch (_) {
          // Để hệ thống định tuyến khi chưa đọc được danh sách đầu ra.
        }
      }
    }
    if (_disposed || generation != _routeGeneration) return;
    // AudioSwitch cũng báo thay đổi do chính lệnh chọn đầu ra vừa gửi.
    if (!force && route == _lastRequestedRoute) return;
    _lastRequestedRoute = route;
    if (gateway is AudioRoutingGateway &&
        route != 'auto' &&
        route != 'speaker') {
      try {
        await gateway.selectAudioOutput(route);
        return;
      } catch (_) {
        if (_disposed || generation != _routeGeneration) return;
      }
    }
    await gateway.setSpeakerphoneOn(_speakerphoneOn);
  }

  /// Bật hoặc tắt chế độ Loa ngoài (`true`: Loa ngoài, `false`: Loa thoại / Tai nghe).
  Future<void> setSpeakerphone(bool enabled) async {
    if (_disposed) return;
    _speakerphoneOn = enabled;
    _publish();
    await applyOutput();
    await refreshDevices();
  }

  /// Chuyển đổi nhanh Loa ngoài ↔ Loa thoại / Tai nghe.
  Future<void> toggleSpeakerphone() => setSpeakerphone(!_speakerphoneOn);

  /// Bật micro với thiết bị thu âm đang chọn.
  Future<bool> enable({String? deviceId}) async {
    if (_disposed || _busy) return _enabled;
    final generation = ++_generation;
    _busy = true;
    _publish();

    try {
      if (deviceId != null) _preferredInputId = deviceId;
      await refreshDevices();
      if (_disposed || generation != _generation) return false;
      final oldStream = _stream;
      final nextStream = await _gateway.openAudioStream(
        deviceId: _selectedDeviceId,
      );
      if (_disposed || generation != _generation) {
        await _gateway.stopStream(nextStream);
        return false;
      }
      _stream = nextStream;
      _enabled = true;
      if (oldStream != null && oldStream != nextStream) {
        await _gateway.stopStream(oldStream);
      }
      // Android kích hoạt AudioSwitch khi mở luồng âm thanh.
      await applyOutput();
      await refreshDevices();
      return !_disposed && generation == _generation && _enabled;
    } catch (_) {
      _enabled = _stream != null;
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
    _generation++;
    final oldStream = _stream;
    _stream = null;
    _enabled = false;
    _publish();
    await _gateway.stopStream(oldStream);
  }

  /// Chuyển sang thiết bị thu âm khác theo [deviceId].
  Future<void> selectDevice(String deviceId) async {
    if (_disposed || _preferredInputId == deviceId) return;
    _preferredInputId = deviceId;
    await refreshDevices();
  }

  void _stopRouting() {
    _routeGeneration++;
    _lastRequestedRoute = null;
    unawaited(_deviceChanges?.cancel());
    _deviceChanges = null;
  }

  /// Giải phóng hoàn toàn stream thu âm khi rời phòng.
  Future<void> releaseAll() async {
    _stopRouting();
    _generation++;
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
    _stopRouting();
    _generation++;
    final oldStream = _stream;
    _stream = null;
    _gateway.stopStream(oldStream);
    super.dispose();
  }
}
