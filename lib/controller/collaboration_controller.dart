import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/collaboration_api.dart';
import '../api/signaling_client.dart';
import '../services/room_session_service.dart';

class CollaborationController extends ChangeNotifier {
  CollaborationController(this.room) {
    room.addListener(_bind);
    _bind();
  }

  static const symbols = {
    'LIKE': '👍',
    'CLAP': '👏',
    'HEART': '💚',
    'LAUGH': '😂',
    'WOW': '😮',
    'PARTY': '🎉',
  };
  final RoomSessionService room;
  CollaborationApi? _api;
  final _subscriptions = <StreamSubscription<SignalEvent>>[];
  final _cooldown = Stopwatch();
  final _raised = <String>{};
  int _version = 0;
  bool _busy = false;
  bool _handsSynced = false;
  // Gestures must wait for this room's initial state and any manual command.
  bool get canApplyGesture => _api != null && _handsSynced && !_busy;
  Timer? _expiry;
  String? feedback;
  bool raised(String id) => _raised.contains(id);
  bool get _joined => room.phase == RoomSessionPhase.joined;
  bool _member(String id) =>
      room.participants.any((p) => p.participantId == id);

  void _bind() {
    final id = _joined ? room.room?.roomId : null;
    if (id == _api?.roomId) {
      final count = _raised.length;
      _raised.removeWhere((id) => !_member(id));
      if (count != _raised.length) notifyListeners();
      return;
    }
    _detach();
    if (id != null) {
      final api = _api = CollaborationApi(room.signal, id);
      _subscriptions.add(
        api.listen('HAND_CHANGED', (body) {
          if (api == _api) _apply(body['raised']);
        }),
      );
      _subscriptions.add(
        api.listen('REACTION', (body) {
          final sender = body['participantId'];
          final emoji = symbols[body['kind']];
          if (api != _api ||
              emoji == null ||
              sender == room.selfParticipantId) {
            return;
          }
          for (final p in room.participants) {
            if (p.participantId == sender) {
              _show('$emoji  ${p.displayName}');
              return;
            }
          }
        }),
      );
      unawaited(_sync(api));
    }
    notifyListeners();
  }

  // HAND_CHANGED không có revision. Không cho snapshot đến trễ ghi đè push.
  Future<void> _sync(CollaborationApi api) async {
    final before = _version;
    try {
      final ids = await api.hands();
      if (api == _api && before == _version) _apply(ids);
    } catch (_) {
      if (api == _api && before == _version) {
        _show('Không đồng bộ được danh sách giơ tay.');
      }
    }
  }

  void _apply(Object? ids) {
    if (ids is! List || ids.any((v) => v is! String)) return;
    _handsSynced = true;
    _version++;
    _raised
      ..clear()
      ..addAll(ids.cast<String>().where(_member));
    notifyListeners();
  }

  void _show(String text) {
    feedback = text;
    _expiry?.cancel();
    _expiry = Timer(const Duration(seconds: 3), () {
      feedback = null;
      notifyListeners();
    });
    notifyListeners();
  }

  Future<void> toggle() async {
    final api = _api;
    final id = room.selfParticipantId;
    if (_busy || api == null || id == null) return;
    _busy = true;
    final before = _version;
    final next = !raised(id);
    try {
      await api.setHand(next);
      if (api == _api && before == _version) {
        _version++;
        next ? _raised.add(id) : _raised.remove(id);
        notifyListeners();
      }
    } catch (_) {
      if (api == _api) {
        _show('Không cập nhật được trạng thái giơ tay.');
        unawaited(_sync(api));
      }
    } finally {
      if (api == _api) _busy = false;
    }
  }

  Future<void> lower(String id) async {
    final api = _api;
    if (!room.isHost) throw const ApiException('HOST_REQUIRED');
    if (api == null ||
        id == room.selfParticipantId ||
        !_member(id) ||
        !raised(id)) {
      return;
    }
    final before = _version;
    await api.lower(id);
    if (api == _api && before == _version) {
      _version++;
      _raised.remove(id);
      notifyListeners();
    }
  }

  Future<void> react(String emoji) async {
    final api = _api;
    final kind = symbols.entries
        .where((e) => e.value == emoji)
        .firstOrNull
        ?.key;
    if (api == null ||
        kind == null ||
        (_cooldown.isRunning && _cooldown.elapsedMilliseconds < 500)) {
      return;
    }
    _cooldown
      ..reset()
      ..start();
    try {
      await api.send(kind);
      if (api == _api) _show('$emoji  Bạn');
    } catch (_) {
      if (api == _api) _show('Chưa gửi được biểu cảm. Hãy thử lại.');
    }
  }

  void _detach() {
    _api = null;
    _handsSynced = false;
    _expiry?.cancel();
    _cooldown.stop();
    _busy = false;
    feedback = null;
    _raised.clear();
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    _subscriptions.clear();
  }

  @override
  void dispose() {
    room.removeListener(_bind);
    _detach();
    super.dispose();
  }
}
