import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/signaling_client.dart';

class AppPolicy {
  const AppPolicy({
    this.notice = '',
    this.blocked = false,
    this.kbps = 2500,
    this.fps = 30,
    this.height = 720,
  });
  final String notice;
  final bool blocked;
  final int kbps, fps, height;
  factory AppPolicy.parse(Map<String, dynamic> body) {
    int limit(String key, int min, int max) {
      final n = body[key];
      return n is int && n >= min && n <= max ? n : max;
    }

    final active = body['maintenance'] == true;
    return AppPolicy(
      notice: active && body['notice'] is String
          ? (body['notice'] as String).trim()
          : '',
      blocked: active && body['mode'] == 'BLOCK',
      kbps: limit('KBPS', 200, 2500),
      fps: limit('FPS', 5, 30),
      height: limit('HEIGHT', 180, 720),
    );
  }
}

/// Bound to one authenticated socket. A late reply cannot replace a newer profile.
class PolicySync extends ValueNotifier<AppPolicy> {
  PolicySync(this.signal) : super(const AppPolicy()) {
    _changes = signal.onEvent('APP_CHANGED', (_) {
      if (_active) refresh();
    });
  }
  final SignalGateway signal;
  late final StreamSubscription<SignalEvent> _changes;
  int _generation = 0;
  bool _active = false;
  Timer? _retry;

  void disconnect({bool clear = false}) {
    _generation++;
    _active = false;
    _retry?.cancel();
    if (clear) value = const AppPolicy();
  }

  Future<void> refresh({bool retry = true}) async {
    if (!signal.connected) return;
    _active = true;
    _retry?.cancel();
    final stamp = ++_generation;
    try {
      final body = await signal.request(
        'APP_PROFILE',
        const {},
        expected: 'APP_RESULT',
      );
      if (stamp != _generation || !signal.connected) return;
      value = AppPolicy.parse(body);
      if (body['mode'] == 'NOTICE' || body['mode'] == 'BLOCK') {
        _retry = Timer(const Duration(minutes: 1), refresh);
      }
    } catch (_) {
      if (retry && stamp == _generation && signal.connected) {
        _retry = Timer(
          const Duration(seconds: 10),
          () => refresh(retry: false),
        );
      }
    }
  }

  @override
  void dispose() {
    disconnect();
    unawaited(_changes.cancel());
    super.dispose();
  }
}
