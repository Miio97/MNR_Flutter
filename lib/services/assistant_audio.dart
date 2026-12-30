import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../controller/media_controller.dart';

/// Only track handles cross into Android. No PCM is sent through Flutter.
class AssistantAudio extends ChangeNotifier {
  AssistantAudio(this.onSpeech, {bool? enabled})
    : supported = enabled ?? Platform.isAndroid {
    if (supported) {
      _owner = this;
      _channel.setMethodCallHandler(_event);
    }
  }
  static const _channel = MethodChannel('mmr/assistant');
  static AssistantAudio? _owner;
  static int _serial = 0;
  final id = ++_serial;
  final bool supported;
  final void Function(bool, String) onSpeech;
  bool _closed = false, _sent = false, _speech = false, _online = false;
  int _generation = 0;
  String _last = '';
  String voice = 'off';
  String? error;
  bool storing = false, playing = false, replay = false, skip = false;
  int length = 0, cursor = 0, gaps = 0;
  double speed = 1.5, volume = 1;
  List<({String label, int offset})> marks = [];
  bool get online => _online;

  Future<void> _event(MethodCall call) async {
    final data = call.arguments as Map;
    if (_closed || data['id'] != id || data['generation'] != _generation) {
      return;
    }
    switch (call.method) {
      case 'speech':
        if (_speech && _online) {
          onSpeech(data['own'] == true, data['text'] as String);
        }
        return;
      case 'voice':
        voice = data['state'] as String;
      case 'error':
        error = data['message'] as String;
      case 'state':
        storing = data['storing'] == true;
        playing = data['playing'] == true;
        replay = data['replay'] == true;
        length = data['length'] as int;
        cursor = data['cursor'] as int;
        gaps = data['gaps'] as int;
        marks = [
          for (final m in data['marks'] as List)
            (label: m['label'] as String, offset: m['offset'] as int),
        ];
    }
    notifyListeners();
  }

  Future<void> _invoke(
    String command, [
    Map<String, dynamic> args = const {},
  ]) async {
    if (!supported || _closed) return;
    final gen = _generation;
    try {
      await _channel.invokeMethod<void>(command, {
        'id': id,
        'generation': gen,
        ...args,
      });
    } catch (_) {
      if (!_closed && gen == _generation) {
        error = 'Không kết nối được bộ xử lý âm thanh.';
        notifyListeners();
      }
    }
  }

  void update(
    MediaController media, {
    required String self,
    required bool speech,
    required bool online,
    required bool record,
    required bool permitted,
    required int epoch,
  }) {
    if (!supported || _closed) return;
    final tracks = <Map<String, String>>[];
    if (online && speech && media.micPublished && media.micEnabled) {
      final id = media.audio.stream?.getAudioTracks().firstOrNull?.id;
      if (id != null && id.isNotEmpty) {
        tracks.add({'kind': 'MIC', 'id': id, 'peer': '', 'source': self});
      }
    }
    if (online && (speech || permitted && (record || length > 0 || storing))) {
      for (final t in media.receivedTracks) {
        if (t.participantId == self ||
            t.peer.isEmpty ||
            t.id.isEmpty ||
            !(t.kind == 'AUDIO' || t.kind == 'SCREEN_AUDIO')) {
          continue;
        }
        if (t.kind == 'SCREEN_AUDIO' && !permitted) continue;
        tracks.add({
          'kind': t.kind,
          'id': t.id,
          'peer': t.peer,
          'source': t.participantId,
        });
      }
    }
    _online = online;
    _speech = speech && online;
    if (!_sent && !speech && !record) return;
    final body = {
      'online': online,
      'speech': _speech,
      'record': record && online && permitted,
      'permitted': permitted,
      'epoch': epoch,
      'self': self,
      'tracks': tracks,
      'speed': speed,
      'volume': volume,
      'skip': skip,
    };
    final key = jsonEncode(body);
    if (key == _last) return;
    _last = key;
    _sent = true;
    _generation++;
    if (!_speech) voice = 'off';
    unawaited(_invoke('configure', body));
  }

  void clear() {
    _last = '';
    length = cursor = gaps = 0;
    marks = [];
    playing = storing = replay = false;
    if (_sent) {
      _generation++;
      unawaited(_invoke('clear'));
    }
  }

  void control(String cmd, [num? value]) {
    if (!_online || _closed) return;
    if (cmd == 'speed') speed = value!.toDouble();
    if (cmd == 'volume') volume = value!.toDouble();
    if (cmd == 'skip') skip = value == 1;
    error = null;
    if (_sent) unawaited(_invoke(cmd, {'value': value}));
    notifyListeners();
  }

  void mark(String label) {
    if (storing && _online) unawaited(_invoke('mark', {'label': label}));
  }

  // Stop media on session end, keep the notifier valid until the route unmounts.
  void shutdown() {
    if (_closed) return;
    clear();
    if (_sent) unawaited(_invoke('dispose'));
    _closed = true;
    _online = false;
    if (_owner == this) {
      _owner = null;
      _channel.setMethodCallHandler(null);
    }
  }

  @override
  void dispose() {
    shutdown();
    super.dispose();
  }
}
