import 'dart:async';
import 'dart:io';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:flutter/services.dart';

import '../model/media_device.dart';
import 'effects/android_frames.dart';
import 'effects/artwork.dart';

export '../model/media_device.dart';

typedef CameraMessage = Map<String, dynamic>;

/// Owns the single camera track shared by local preview and the sender.
class CameraService {
  CameraService(this.onMessage);

  static const List<MediaDeviceOption> defaultCameras = [
    MediaDeviceOption(
      deviceId: 'front',
      label: 'Camera trước',
      isFrontFacing: true,
    ),
    MediaDeviceOption(
      deviceId: 'back',
      label: 'Camera sau',
      isFrontFacing: false,
    ),
  ];

  final void Function(CameraMessage) onMessage;

  MediaStream? stream;
  RTCVideoRenderer? view;
  CameraFrames? _frames;
  int _epoch = 0, _revision = 0;
  bool _closed = false, _allowed = true;
  Map<String, dynamic> _recipe = {};
  List<MediaDeviceOption> devices = defaultCameras;
  String? selectedDeviceId;
  bool isFrontCamera = true;
  bool ready = false;

  MediaDeviceOption? get selectedDevice {
    if (devices.isEmpty) return null;
    for (final d in devices) {
      if (d.deviceId == selectedDeviceId) return d;
    }
    return devices.firstWhere(
      (d) => d.isFrontFacing == isFrontCamera,
      orElse: () => devices.first,
    );
  }

  static bool _looksFrontLabel(String raw, int index) {
    final lower = raw.toLowerCase();
    if (lower.contains('front') ||
        lower.contains('user') ||
        lower.contains('selfie') ||
        lower.contains('trước')) {
      return true;
    }
    if (lower.contains('back') ||
        lower.contains('rear') ||
        lower.contains('environment') ||
        lower.contains('sau')) {
      return false;
    }
    return index == 0;
  }

  Future<void> open() async {
    if (_closed) return;
    ready = true;
    onMessage({'event': 'ready'});
    await refreshDevices();
  }

  Future<void> refreshDevices() async {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final inputs = (await navigator.mediaDevices.enumerateDevices())
            .where((d) => d.kind == 'videoinput')
            .toList();
        if (_closed) return;
        final next = <MediaDeviceOption>[];
        for (int i = 0; i < inputs.length; i++) {
          final d = inputs[i];
          final front = _looksFrontLabel(d.label, i);
          final n =
              next.where((item) => item.isFrontFacing == front).length + 1;
          final label = front ? 'Camera trước' : 'Camera sau';
          next.add(
            MediaDeviceOption(
              deviceId: d.deviceId,
              label: n == 1 ? label : '$label $n',
              isFrontFacing: front,
            ),
          );
        }
        if (next.isNotEmpty) devices = List.unmodifiable(next);
      } catch (_) {
        /* Camera labels can be unavailable before permission. */
      }
    }
    if (!_closed) onMessage({'event': 'devices'});
  }

  void allowStickers(bool allowed) {
    if (allowed == _allowed) return;
    _allowed = allowed;
    unawaited(
      _apply().catchError((Object _) {
        if (!_closed) onMessage({'event': 'error', 'code': 'RECIPE'});
      }),
    );
  }

  void Function(int, bool, double)? onVision;
  bool _observeFace = false, _observeHand = false;
  Future<void> observeVision(bool face, bool hand) async {
    if (_closed || (face == _observeFace && hand == _observeHand)) return;
    _observeFace = face;
    _observeHand = hand;
    final epoch = _epoch;
    await _serialize(() async {
      if (_closed ||
          epoch != _epoch ||
          face != _observeFace ||
          hand != _observeHand) {
        return;
      }
      final id = stream?.getVideoTracks().firstOrNull?.id;
      if (_frames == null &&
          (face || hand) &&
          id != null &&
          Platform.isAndroid) {
        await _tryAttachProcessor(id, epoch);
      } else {
        await _apply();
      }
    });
  }

  bool get _hasConfiguredEffects =>
      _observeFace ||
      _observeHand ||
      _recipe['tuning'] != null ||
      _recipe['FILTER'] != null ||
      _recipe['BACKGROUND'] != null ||
      _recipe['STICKER'] != null ||
      _recipe['scene'] != null ||
      _recipe['sticker'] != null;

  Future<void> _apply() async {
    await _frames?.configure({
      ..._recipe,
      'allowed': _allowed,
      'assistantFace': _observeFace,
      'assistantHand': _observeHand,
    });
  }

  Future<void> configure(Map<String, dynamic> recipe) async {
    final revision = ++_revision;
    try {
      final prepared = await prepareArtwork(recipe);
      if (_closed || revision != _revision) return;
      _recipe = prepared;
      // A selection can finish loading between opening the camera and its
      // first frame. Wait for the track before attaching, and attach only once.
      final epoch = _epoch;
      await _serialize(() async {
        if (_closed || revision != _revision || epoch != _epoch) return;
        if (_frames == null && _hasConfiguredEffects && Platform.isAndroid) {
          final id = stream?.getVideoTracks().firstOrNull?.id;
          if (id != null) {
            await _tryAttachProcessor(id, epoch);
            return;
          }
        }
        await _apply();
      });
      if (_closed || revision != _revision) return;
      onMessage({'event': 'configured'});
    } catch (_) {
      if (!_closed && revision == _revision) {
        onMessage({'event': 'error', 'code': 'RECIPE'});
      }
    }
  }

  Future<CameraFrames?>? _attaching;
  int? _attachingEpoch;
  Future<CameraFrames?> _tryAttachProcessor(String trackId, int epoch) {
    if (_attachingEpoch == epoch && _attaching != null) return _attaching!;
    _attachingEpoch = epoch;
    return _attaching = _attachProcessor(trackId, epoch).whenComplete(() {
      if (_attachingEpoch == epoch) _attaching = null;
    });
  }

  Future<CameraFrames?> _attachProcessor(String trackId, int epoch) async {
    if (!Platform.isAndroid) return null;
    CameraFrames? processor;
    try {
      var waitingForSample = true;
      processor = CameraFrames((reason) {
        if (epoch == _epoch && !_closed && identical(_frames, processor)) {
          waitingForSample = true;
          onMessage({
            'event': 'error',
            'code': 'VISION',
            'stage': 'frame',
            'details': reason,
          });
        }
      });
      processor.onVision = (ms, face, palm) {
        if (epoch == _epoch && !_closed && identical(_frames, processor)) {
          if (waitingForSample) {
            waitingForSample = false;
            onMessage({'event': 'visionReady'});
          }
          onVision?.call(ms, face, palm);
        }
      };
      await processor.attach(trackId);
      if (epoch != _epoch || _closed) {
        processor.close();
        return null;
      }
      _frames = processor;
      await _apply();
      return processor;
    } catch (error) {
      processor?.close();
      if (identical(_frames, processor)) {
        _frames = null;
      }
      if (!_closed && epoch == _epoch) {
        onMessage({
          'event': 'error',
          'code': 'VISION',
          'stage': 'attach',
          'details': error.toString(),
        });
      }
      return null;
    }
  }

  // flutter_webrtc lists Android Camera1 indices but opens Camera2 IDs.
  // A numeric index can point to the opposite lens (e.g. IDs 1 and 10).
  // Only disambiguate by index when several lenses face the same way.
  static bool useSourceId(
    MediaDeviceOption target,
    List<MediaDeviceOption> available, {
    required bool android,
  }) {
    if (target.deviceId.isEmpty ||
        const {'front', 'back'}.contains(target.deviceId)) {
      return false;
    }
    return !android ||
        available.any(
          (other) =>
              other.isFrontFacing == target.isFrontFacing &&
              other.deviceId != target.deviceId,
        );
  }

  Future<MediaStream> _acquireVideoStream(MediaDeviceOption target) async {
    final facing = target.isFrontFacing ? 'user' : 'environment';

    if (useSourceId(target, devices, android: Platform.isAndroid)) {
      try {
        return await navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {
            'facingMode': facing,
            'width': 640,
            'height': 480,
            'frameRate': 20,
            'optional': [
              {'sourceId': target.deviceId},
            ],
          },
        });
      } catch (_) {}
    }

    try {
      return await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {
          'facingMode': facing,
          'width': 640,
          'height': 480,
          'frameRate': 20,
        },
      });
    } catch (_) {
      return navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {'facingMode': facing},
      });
    }
  }

  Future<void> _verifyFrame(MediaStreamTrack track) async {
    if (Platform.isAndroid &&
        await const MethodChannel('mmr/device_checks')
                .invokeMethod<bool>('video', track.id) !=
            true) {
      throw StateError('Camera did not deliver a frame');
    }
  }

  // A cancelled getUserMedia may finish after stop. Release the old stream
  // before asking the platform for another camera.
  Future<void> _operations = Future<void>.value();

  Future<void> _serialize(Future<void> Function() action) {
    final next = _operations.then((_) => action());
    _operations = next.catchError((_) {});
    return next;
  }

  Future<void> start(bool front, {String? deviceId}) {
    if (_closed) return Future<void>.value();
    if (stream != null) throw StateError('Camera already open');
    final epoch = ++_epoch;
    return _serialize(() => _open(epoch, front, deviceId));
  }

  Future<void> _open(int epoch, bool front, String? deviceId) async {
    if (_closed || epoch != _epoch) return;
    isFrontCamera = front;
    await refreshDevices();
    if (epoch != _epoch) return;
    final selected =
        devices.where((d) => d.deviceId == deviceId).firstOrNull ??
        devices.where((d) => d.isFrontFacing == front).firstOrNull ??
        devices.first;
    selectedDeviceId = selected.deviceId;
    isFrontCamera = selected.isFrontFacing;
    if (!Platform.isAndroid && !Platform.isIOS) {
      throw UnsupportedError('Mobile platform required');
    }

    final first = devices.where((d) => d.isFrontFacing).firstOrNull;
    final switchRear =
        Platform.isAndroid &&
        first != null &&
        !isFrontCamera &&
        devices.length == 2 &&
        const {'front', 'back'}.contains(selected.deviceId);
    final initial = switchRear ? first : selected;
    final input = await _acquireVideoStream(initial);

    RTCVideoRenderer? renderer;
    CameraFrames? processor;
    var adopted = false;
    try {
      if (epoch != _epoch) return;
      final track = input.getVideoTracks().first;
      track.onEnded = () {
        if (epoch == _epoch) onMessage({'event': 'error', 'code': 'CAMERA'});
      };

      renderer = RTCVideoRenderer();
      await renderer.initialize();
      if (epoch != _epoch) return;

      // Chỉ gắn bộ lọc JNI khi thực sự có hiệu ứng đang bật; nếu lỗi vẫn giữ camera gốc.
      if (Platform.isAndroid && _hasConfiguredEffects && track.id != null) {
        processor = await _tryAttachProcessor(track.id!, epoch);
        if (epoch != _epoch) return;
      }

      if (switchRear) {
        final facing = await Helper.switchCamera(track)
            .timeout(const Duration(seconds: 5));
        if (facing) throw StateError('Rear camera unavailable');
        if (epoch != _epoch) return;
      }

      renderer.srcObject = input;
      track.enabled = true;
      await _verifyFrame(track);
      if (epoch != _epoch) return;
      view = renderer;
      stream = input;
      adopted = true;
      await refreshDevices();
      if (epoch != _epoch) return;
      onMessage({'event': 'camera'});
    } finally {
      if (!adopted) {
        if (identical(_frames, processor)) _frames = null;
        await _release(input, renderer, processor);
      }
    }
  }

  bool _switching = false;
  bool get switching => _switching;
  Future<bool> switchLens() async {
    final track = stream?.getVideoTracks().firstOrNull;
    if (track == null || _switching || devices.length < 2) return false;
    final epoch = _epoch;
    _switching = true;
    bool? switched;
    try {
      final facing = await Helper.switchCamera(track)
          .timeout(const Duration(seconds: 5));
      switched = facing;
      if (epoch != _epoch) return false;
      await _verifyFrame(track);
      if (epoch != _epoch || facing == isFrontCamera) return false;
      isFrontCamera = facing;
      selectedDeviceId = devices
          .where((d) => d.isFrontFacing == facing)
          .firstOrNull
          ?.deviceId;
      onMessage({'event': 'camera'});
      return true;
    } on TimeoutException {
      // A native switch can still be pending. Never issue a second one.
      if (epoch == _epoch) onMessage({'event': 'error', 'code': 'CAMERA'});
      return false;
    } catch (_) {
      if (epoch == _epoch) {
        try {
          if (switched != null && switched != isFrontCamera) {
            final facing = await Helper.switchCamera(track)
                .timeout(const Duration(seconds: 5));
            if (epoch != _epoch) return false;
            if (facing != isFrontCamera) throw StateError('Camera unavailable');
          }
          await _verifyFrame(track);
        } catch (_) {
          if (epoch == _epoch) onMessage({'event': 'error', 'code': 'CAMERA'});
        }
      }
      return false;
    } finally {
      _switching = false;
    }
  }

  Future<void> _release(
    MediaStream? input,
    RTCVideoRenderer? renderer,
    CameraFrames? processor,
  ) async {
    renderer?.srcObject = null;
    for (final track in input?.getTracks() ?? <MediaStreamTrack>[]) {
      track.onEnded = null;
      track.enabled = false;
      try {
        await track.stop();
      } catch (_) {}
    }
    processor?.close();
    try {
      await renderer?.dispose();
    } catch (_) {}
    try {
      await input?.dispose();
    } catch (_) {}
  }

  Future<void> stop() {
    _epoch++;
    final input = stream, renderer = view, processor = _frames;
    stream = null;
    view = null;
    _frames = null;
    return _serialize(() => _release(input, renderer, processor));
  }

  void dispose() {
    _closed = true;
    ready = false;
    _recipe = {};
    unawaited(stop());
  }
}
