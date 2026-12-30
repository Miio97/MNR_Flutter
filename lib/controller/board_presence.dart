import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

typedef BoardPointer = ({Offset point, String name});

/// Transient positions never modify strokes, undo history or board revisions.
class BoardPresence extends ValueNotifier<Map<String, BoardPointer>> {
  BoardPresence() : super(const {});
  final _expiry = <String, Timer>{};
  Timer? _cooldown;
  Offset? _pending;
  bool _sending = false;
  int _generation = 0;

  void show(String id, String name, Offset point) {
    if (!point.dx.isFinite ||
        !point.dy.isFinite ||
        point.dx < 0 ||
        point.dx > 1 ||
        point.dy < 0 ||
        point.dy > 1) {
      return;
    }
    value = {...value, id: (point: point, name: name)};
    _expiry.remove(id)?.cancel();
    _expiry[id] = Timer(
      Duration(milliseconds: id.isEmpty ? 650 : 2000),
      () => remove(id),
    );
  }

  void remove(String id) {
    _expiry.remove(id)?.cancel();
    if (value.containsKey(id)) value = {...value}..remove(id);
  }

  void send(Offset point, Future<void> Function(Offset) emit) {
    _pending = point;
    if (_cooldown != null || _sending) return;
    final generation = _generation;
    void drain() {
      final next = _pending;
      if (generation != _generation ||
          next == null ||
          _sending ||
          _cooldown != null) {
        return;
      }
      _pending = null;
      _sending = true;
      _cooldown = Timer(const Duration(milliseconds: 100), () {
        _cooldown = null;
        drain();
      });
      unawaited(
        emit(next)
            .catchError((_) {
              // Presence is lossy. Never retry a stale position on a new connection.
            })
            .whenComplete(() {
              if (_generation != generation) return;
              _sending = false;
              drain();
            }),
      );
    }

    drain();
  }

  void clear() {
    _generation++;
    _pending = null;
    _sending = false;
    _cooldown?.cancel();
    _cooldown = null;
    for (final timer in _expiry.values) {
      timer.cancel();
    }
    _expiry.clear();
    value = const {};
  }

  @override
  void dispose() {
    clear();
    super.dispose();
  }
}
