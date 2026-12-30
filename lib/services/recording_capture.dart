import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../controller/media_controller.dart';
import '../model/recording_layout.dart';

abstract interface class RecordingCapture {
  bool get supported;
  Stream<String> get failures;
  Future<void> start(String path);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
}

/// Pass track handles to the Android encoder. No media bytes cross this channel.
final class AndroidRoomCapture implements RecordingCapture {
  AndroidRoomCapture(this.media, {required this.layout});

  final RecordingLayout? Function() layout;
  RecordingLayout? _stage;
  late bool _portrait;

  double? get _shareAspect {
    final frame = media.remoteScreen?.value;
    if (frame == null || frame.width <= 0 || frame.height <= 0) return null;
    return frame.aspectRatio; // Includes the WebRTC rotation metadata.
  }

  Timer? _layoutTimer;

  final MediaController media;
  static const _channel = MethodChannel('mmr/room_recorder');
  final _failures = StreamController<String>.broadcast();
  @override
  Stream<String> get failures => _failures.stream;
  @override
  bool get supported => Platform.isAndroid;

  static int _nextId = 0;
  int? _id;
  bool _listening = false;
  List<Map<String, String>> _last = const [];

  List<Map<String, String>> _sources() {
    final session = media.roomSession!;
    final people = {for (final p in session.participants) p.participantId};
    final sources = <Map<String, String>>[];
    void add(String? person, String kind, String? id, [String peer = '']) {
      if (person == null ||
          !people.contains(person) ||
          id == null ||
          id.isEmpty) {
        return;
      }
      sources.add({
        'key': '$kind/$person',
        'kind': kind,
        'trackId': id,
        'peerConnectionId': peer,
      });
    }

    final self = session.selfParticipantId;
    if (media.micEnabled) {
      add(self, 'AUDIO', media.audio.stream?.getAudioTracks().firstOrNull?.id);
    }
    if (media.cameraEnabled) {
      add(self, 'VIDEO', media.camera.stream?.getVideoTracks().firstOrNull?.id);
    }
    if (media.sharing) {
      add(
        self,
        'SCREEN',
        media.screen.stream?.getVideoTracks().firstOrNull?.id,
      );
    }
    for (final track in media.receivedTracks) {
      add(track.participantId, track.kind, track.id, track.peer);
    }
    return _stage!.compose(
      sources,
      people,
      portrait: _portrait,
      shareAspect: _shareAspect,
    );
  }

  void _listen() {
    if (_listening) return;
    _listening = true;
    // Scrolling, resizing and pinning can change geometry without a track event.
    _layoutTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      _stage = layout() ?? _stage;
      unawaited(_changed());
    });
    media.addListener(_changed);
    media.roomSession!.addListener(_changed);
    _changed();
  }

  void _detach() {
    if (!_listening) return;
    _listening = false;
    _layoutTimer?.cancel();
    _layoutTimer = null;
    media.removeListener(_changed);
    media.roomSession!.removeListener(_changed);
  }

  Future<void> _changed() async {
    final id = _id;
    if (id == null || !_listening) return;
    final current = media.joined && media.inMeetingView
        ? _sources()
        : const <Map<String, String>>[];
    if (current.length == _last.length &&
        current.indexed.every((e) => mapEquals(e.$2, _last[e.$1]))) {
      return;
    }
    _last = current;
    try {
      await _channel.invokeMethod<void>('update', {
        'id': id,
        'sources': current,
      });
    } on PlatformException {
      if (id == _id && _listening) {
        _failures.add('Không thể cập nhật nguồn ghi hình.');
      }
    }
  }

  @override
  Future<void> start(String path) async {
    if (!supported || _id != null || !media.joined || !media.inMeetingView) {
      throw StateError('Recording unavailable');
    }
    _stage = layout();
    if (_stage == null) throw StateError('Meeting stage unavailable');
    _portrait = _stage!.portraitAtStart(_shareAspect);
    final id = ++_nextId;
    _id = id;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'failed' && call.arguments == _id) {
        _failures.add(
          'Ghi hình bị gián đoạn. Hãy kiểm tra dung lượng lưu trữ.',
        );
      }
    });
    try {
      _last = _sources();
      final opening = _channel.invokeMethod<void>('start', {
        'id': id,
        'path': path,
        'sources': _last,
      });
      _listen();
      await opening;
    } catch (_) {
      if (_id == id) {
        _detach();
        _id = null;
        _channel.setMethodCallHandler(null);
      }
      rethrow;
    }
  }

  @override
  Future<void> pause() async {
    _detach();
    try {
      await _channel.invokeMethod<void>('pause', {'id': _id});
    } catch (_) {
      if (_id != null) _listen();
      rethrow;
    }
  }

  @override
  Future<void> resume() async {
    _stage = layout() ?? _stage;
    _last = _sources();
    await _channel.invokeMethod<void>('resume', {'id': _id, 'sources': _last});
    if (_id != null) _listen();
  }

  @override
  Future<void> stop() async {
    final id = _id;
    if (id == null) return;
    _detach();
    _id = null;
    _stage = null;
    _last = const [];
    _channel.setMethodCallHandler(null);
    await _channel.invokeMethod<void>('stop', {'id': id});
  }
}
