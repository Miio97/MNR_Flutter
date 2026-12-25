import 'dart:async';
import 'dart:io';

import 'package:flutter_webrtc/flutter_webrtc.dart';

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

  Future<void> open() async {
    if (_closed) return;
    ready = true;
    onMessage({'event': 'ready'});
    await refreshDevices();
  }

  Future<void> refreshDevices() async {
    if (Platform.isAndroid) {
      try {
        final inputs = (await navigator.mediaDevices.enumerateDevices())
            .where((d) => d.kind == 'videoinput')
            .toList();
        if (_closed) return;
        final next = <MediaDeviceOption>[];
        for (final d in inputs) {
          final front = d.label.toLowerCase().contains('front');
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

  Future<void> _apply() async {
    await _frames?.configure({..._recipe, 'allowed': _allowed});
  }

  Future<void> configure(Map<String, dynamic> recipe) async {
    final revision = ++_revision;
    try {
      final prepared = await prepareArtwork(recipe);
      if (_closed || revision != _revision) return;
      _recipe = prepared;
      await _apply();
      if (_closed || revision != _revision) return;
      onMessage({'event': 'configured'});
    } catch (_) {
      if (!_closed && revision == _revision) {
        onMessage({'event': 'error', 'code': 'RECIPE'});
      }
    }
  }

  Future<void> start(bool front, {String? deviceId}) async {
    if (_closed) return;
    final epoch = ++_epoch;
    isFrontCamera = front;
    await refreshDevices();
    if (epoch != _epoch) return;
    final selected =
        devices.where((d) => d.deviceId == deviceId).firstOrNull ??
        devices.where((d) => d.isFrontFacing == front).firstOrNull ??
        devices.first;
    selectedDeviceId = selected.deviceId;
    isFrontCamera = selected.isFrontFacing;
    if (!Platform.isAndroid) throw UnsupportedError('Android only');
    // On Android the plugin waits synchronously for getUserMedia's first
    // frame. For a two-lens device, use its asynchronous switch for the rear.
    final first = devices.where((d) => d.isFrontFacing).firstOrNull;
    final switchRear = first != null && !isFrontCamera && devices.length == 2;
    final initial = switchRear ? first : selected;
    final input = await navigator.mediaDevices.getUserMedia({
      'audio': false,
      'video': {
        if (!['front', 'back'].contains(initial.deviceId))
          'deviceId': initial.deviceId,
        'facingMode': initial.isFrontFacing ? 'user' : 'environment',
        'width': 640,
        'height': 480,
        'frameRate': 20,
      },
    });
    RTCVideoRenderer? renderer;
    CameraFrames? processor;
    try {
      if (epoch != _epoch) return;
      final track = input.getVideoTracks().first;
      track.enabled = false;
      track.onEnded = () {
        if (epoch == _epoch) onMessage({'event': 'error', 'code': 'CAMERA'});
      };
      processor = CameraFrames((reason) {
        if (epoch == _epoch) {
          onMessage({'event': 'error', 'code': 'VISION', 'details': reason});
        }
      });
      await processor.attach(track.id!);
      if (epoch != _epoch) return;
      renderer = RTCVideoRenderer();
      await renderer.initialize();
      if (epoch != _epoch) return;
      _frames = processor;
      await _apply();
      if (epoch != _epoch) return;
      if (switchRear) {
        final facing = await Helper.switchCamera(track)
            .timeout(const Duration(seconds: 5));
        if (facing) throw StateError('Rear camera unavailable');
        await processor.nextFrame();
        if (epoch != _epoch) return;
      }
      renderer.srcObject = input;
      track.enabled = true;
      view = renderer;
      stream = input;
      onMessage({'event': 'camera'});
    } finally {
      if (!identical(stream, input)) {
        if (identical(_frames, processor)) _frames = null;
        await _release(input, renderer, processor);
      }
    }
  }

  bool _switching = false;
  bool get switching => _switching;
  Future<bool> switchLens() async {
    final track = stream?.getVideoTracks().firstOrNull;
    if (track == null || _switching) return false;
    final epoch = _epoch;
    _switching = true;
    try {
      final facing = await Helper.switchCamera(track)
          .timeout(const Duration(seconds: 5));
      if (epoch != _epoch) return false;
      await _frames!.nextFrame();
      if (epoch != _epoch || facing == isFrontCamera) return false;
      isFrontCamera = facing;
      selectedDeviceId = devices
          .where((d) => d.isFrontFacing == facing)
          .firstOrNull
          ?.deviceId;
      onMessage({'event': 'camera'});
      return true;
    } catch (_) {
      if (epoch == _epoch) {
        try {
          final facing = await Helper.switchCamera(track)
              .timeout(const Duration(seconds: 5));
          if (epoch != _epoch) return false;
          if (facing != isFrontCamera) throw StateError('Camera unavailable');
          await _frames!.nextFrame();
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
    return _release(input, renderer, processor);
  }

  void dispose() {
    _closed = true;
    ready = false;
    _recipe = {};
    unawaited(stop());
  }
}
