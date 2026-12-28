import 'dart:async';

import 'package:flutter/services.dart';

/// Android owns the playback-only audio device. Dart owns room signaling,
/// including ICE credentials, the screen publication ID and direct answers.
class ScreenPlayback {
  static const _channel = MethodChannel('mmr/screen_playback');
  static int _next = 0;
  static final Map<String, ScreenPlayback> _sessions = {};
  ScreenPlayback(this.videoId, this.onEnded);

  final String videoId;
  final void Function() onEnded;
  bool _observing = false;
  bool get observing => _observing;
  bool _audioAllowed = false;
  int? _peer;
  void Function()? _onFailure;

  static ScreenPlayback? forVideo(String id) => _sessions[id];

  Future<bool> attach(bool withAudio) async {
    _sessions[videoId] = this;
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments as Map;
      final owner = _sessions[args['videoId']];
      if (owner == null) return;
      if (call.method == 'ended') {
        owner.onEnded();
      } else if (call.method == 'failed' && owner._peer == args['peer']) {
        owner._onFailure?.call();
      }
    });
    try {
      _observing =
          await _channel.invokeMethod<bool>('attach', {
            'videoId': videoId,
            'audio': withAudio,
          }) ==
          true;
      return _audioAllowed = withAudio && _observing;
    } on Exception {
      return false;
    }
  }

  Future<String> offer(
    List<dynamic> ice,
    bool relay,
    void Function() failed,
  ) async {
    if (!_audioAllowed || _sessions[videoId] != this) {
      throw StateError('No screen audio consent');
    }
    final id = ++_next;
    _peer = id;
    _onFailure = failed;
    final sdp = await _channel
        .invokeMethod<String>('offer', {
          'videoId': videoId,
          'peer': id,
          'ice': ice,
          'relay': relay,
        })
        .timeout(const Duration(seconds: 9));
    if (_peer != id || sdp == null || sdp.isEmpty || sdp.length > 110000) {
      throw StateError('Screen audio offer unavailable');
    }
    return sdp;
  }

  Future<void> answer(String sdp) => _channel
      .invokeMethod<void>('answer', {
        'videoId': videoId,
        'peer': _peer,
        'sdp': sdp,
      })
      .timeout(const Duration(seconds: 8));

  Future<void> closePeer() async {
    final id = _peer;
    _peer = null;
    _onFailure = null;
    if (id != null) await _close('closePeer', id);
  }

  Future<void> _close(String method, int? peer) async {
    try {
      await _channel.invokeMethod<void>(method, {
        'videoId': videoId,
        'peer': peer,
      });
    } on Exception {
      // A revoked projection may already have disposed its native peer.
    }
  }

  Future<void> detach() async {
    _observing = _audioAllowed = false;
    _sessions.remove(videoId);
    if (_sessions.isEmpty) _channel.setMethodCallHandler(null);
    _peer = null;
    _onFailure = null;
    await _close('detach', null);
  }
}
