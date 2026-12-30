import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/collaboration_api.dart';
import '../api/signaling_client.dart';
import '../model/board_stroke.dart';
import '../services/room_session_service.dart';
import 'board_presence.dart';

/// One independent revision sequence per layer. A null room is the offline demo.
class BoardController extends ChangeNotifier {
  BoardController(this.room, {this.screen = false}) {
    room?.addListener(_bind);
    _bind();
  }
  final RoomSessionService? room;
  final bool screen;
  String get layer => screen ? 'screen' : 'board';
  String get _revisionKey => screen ? 'screenRevision' : 'boardRevision';
  static int _viewVersion = 0;
  int _watchVersion = 0;
  CollaborationApi? _api;
  final _subs = <StreamSubscription<SignalEvent>>[];
  final _items = <String, BoardStroke>{};
  // Only local undo acknowledgements enter this history, never remote erases.
  final _redo = <BoardStroke>[];
  bool get canRedo => _redo.isNotEmpty && acceptsStroke && !busy && !writing;
  bool get canUndo =>
      canDraw &&
      !busy &&
      !writing &&
      _items.values.any(
        (item) => room == null || item.owner == room?.selfParticipantId,
      );

  Future<void> redo() async {
    if (!canRedo) return;
    final old = _redo.removeLast();
    final replay = BoardStroke.local(
      old.kind,
      old.points,
      old.color,
      old.width,
      text: old.text,
      fill: old.fill,
      eraser: old.eraser,
    );
    await _enqueue(replay);
  }

  final _pending = <(String, Map<String, dynamic>)>[];
  final editors = <String>{};
  // Keep fast consecutive strokes visible while the server acknowledges them
  // in order. Only one write is in flight for a layer.
  final _outbox = <String, BoardStroke>{};
  Future<void> _tail = Future.value();
  Future<void> get flushed => _tail;
  bool get writing => _outbox.isNotEmpty;
  bool get acceptsStroke =>
      canDraw && (!busy || writing) && _outbox.length < 24;
  Iterable<BoardStroke> get strokes sync* {
    for (final item in _items.values) {
      if (!_outbox.containsKey(item.id)) yield item;
    }
    yield* _outbox.values;
  }

  bool open = true, loading = false, busy = false;
  int revision = 0;
  int _permissionVersion = 0;
  String? error;
  bool _closed = false, _ready = false;
  bool get closed => _closed;
  bool get host => room?.isHost ?? true;
  bool get connected => room == null || _api != null;
  bool get canDraw =>
      connected &&
      (room == null || _ready) &&
      !loading &&
      (host || open || editors.contains(room?.selfParticipantId));
  bool owns(BoardStroke item) => host || item.owner == room?.selfParticipantId;

  final presence = BoardPresence();
  void pointAt(Offset point, {bool laser = false}) {
    if (screen || !canDraw || _closed) return;
    if (laser) presence.show('', '', point);
    final api = _api;
    if (api == null) return;
    presence.send(point, (p) async {
      if (api == _api && canDraw) {
        await api.draw('WB_CURSOR', {'x': p.dx, 'y': p.dy});
      }
    });
  }

  void _bind() {
    final session = room;
    final id = session?.phase == RoomSessionPhase.joined
        ? session?.room?.roomId
        : null;
    if (id == _api?.roomId) {
      if (session != null && !screen) {
        final active = session.otherParticipants
            .map((p) => p.participantId)
            .toSet();
        for (final key in presence.value.keys) {
          if (key.isNotEmpty && !active.contains(key)) presence.remove(key);
        }
      }
      notifyListeners();
      return;
    }
    _unbind();
    if (id != null && session != null) {
      final api = _api = CollaborationApi(session.signal, id);
      void listen(String type, void Function(Map<String, dynamic>) fn) {
        _subs.add(
          api.listen(type, (data) {
            if (api == _api) fn(data);
          }),
        );
      }

      listen('WB_PERMISSION', _permissions);
      if (!screen) {
        listen('WB_CURSOR', (body) {
          final x = body['x'], y = body['y'];
          final member = session.otherParticipants
              .where((p) => p.participantId == body['participantId'])
              .firstOrNull;
          if (member == null || x is! num || y is! num) return;
          presence.show(
            member.participantId,
            member.displayName,
            Offset(x.toDouble(), y.toDouble()),
          );
        });
      }
      for (final op in [
        'STROKE',
        'UNDONE',
        'CLEARED',
        if (!screen) 'TEXT_UPDATED',
      ]) {
        listen(
          '${screen ? 'SCREEN_ANNOTATION' : 'WB'}_$op',
          (body) => _event(op, body),
        );
      }
      if (!screen) listen('WB_CHANGED', (_) => unawaited(reload()));
      unawaited(reload());
    }
    notifyListeners();
  }

  void _permissions(Map data) {
    if (data['open'] is! bool || data['editors'] is! List) return;
    _permissionVersion++;
    open = data['open'];
    editors
      ..clear()
      ..addAll((data['editors'] as List).whereType<String>());
    notifyListeners();
  }

  Future<void> reload() async {
    final api = _api;
    if (api == null || loading) return;
    loading = true;
    _redo.clear();
    error = null;
    _pending.clear();
    notifyListeners();
    final permissionsAtStart = _permissionVersion;
    try {
      if (screen) {
        final initial = await api.draw('INTERACTION_SYNC', {
          'includeBoard': false,
        });
        if (api != _api) return;
        if (permissionsAtStart == _permissionVersion && initial['wb'] is Map) {
          _permissions(initial['wb']);
        }
      }
      for (int attempt = 0; attempt < 3; attempt++) {
        final next = <String, BoardStroke>{};
        int after = 0;
        int? version;
        while (true) {
          final page = await api.draw('INTERACTION_SYNC', {
            'after': after,
            if (screen)
              'screenOnly': true
            else if (after == 0) ...{
              'watchBoard': true,
              'boardViewVersion': _watchVersion = ++_viewVersion,
              'includeBoard': true,
            } else
              'boardOnly': true,
          });
          if (api != _api) return;
          if (permissionsAtStart == _permissionVersion && page['wb'] is Map) {
            _permissions(page['wb']);
          }
          final current = page[_revisionKey] as int;
          version ??= current;
          if (current != version) break;
          for (final raw in page['strokes'] as List) {
            final s = BoardStroke.parse(raw as Map);
            if (s != null) next[s.id] = s;
          }
          if (page['done'] == true) {
            _ready = true;
            revision = version;
            _items
              ..clear()
              ..addAll(next);
            loading = false;
            final changes = _pending.toList();
            _pending.clear();
            for (final (op, body) in changes) {
              _event(op, body);
            }
            notifyListeners();
            return;
          }
          final cursor = page['next'] as int;
          if (cursor <= after || next.length > 1000) {
            throw const FormatException();
          }
          after = cursor;
        }
      }
      throw const FormatException();
    } catch (_) {
      if (api != _api) return;
      loading = false;
      _ready = false;
      open = false;
      error = 'Chưa tải được nét vẽ. Hãy tải lại.';
      notifyListeners();
    }
  }

  void _event(String op, Map<String, dynamic> data) {
    if (data['layer'] != null && data['layer'] != layer) return;
    if (loading) {
      _pending.add((op, data));
      return;
    }
    final version = data[_revisionKey];
    if (version is int && version <= revision) return;
    if (version != revision + 1) {
      unawaited(reload());
      return;
    }
    final id = data['id'];
    switch (op) {
      case 'STROKE':
        final item = BoardStroke.parse(data);
        if (item == null) {
          unawaited(reload());
          return;
        }
        final previous = _items[item.id];
        _items[item.id] = previous == null
            ? item
            : item.copy(points: [...previous.points, ...item.points]);
      case 'TEXT_UPDATED':
        final old = _items[id];
        final x = data['x'], y = data['y'], w = data['w'], h = data['h'];
        if (old == null || x is! num || y is! num || data['text'] is! String) {
          unawaited(reload());
          return;
        }
        _items[old.id] = old.copy(
          text: data['text'],
          points: [
            Offset(x.toDouble(), y.toDouble()),
            if (w is num && h is num)
              Offset((x + w).toDouble(), (y + h).toDouble()),
          ],
        );
      case 'UNDONE':
        _items.remove(id);
      case 'CLEARED':
        _redo.clear();
        _items.clear();
    }
    revision++;
    notifyListeners();
  }

  Future<void> _run(
    Future<void> Function(CollaborationApi?) work, {
    bool manage = false,
  }) async {
    if (_closed ||
        busy ||
        !connected ||
        loading ||
        (manage ? !host : !canDraw)) {
      return;
    }
    final api = _api;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await work(api);
    } catch (e) {
      if (!_closed && api == _api) {
        if (api != null) await reload();
        if (_closed || api != _api) return;
        error = switch (e) {
          ApiException(code: 'WHITEBOARD_FULL') =>
            'Bảng đã đầy. Hãy xóa bớt nét.',
          ApiException(code: 'WB_FORBIDDEN' || 'FORBIDDEN') =>
            'Bạn không có quyền sửa nét này.',
          _ => 'Không lưu được thay đổi. Hãy thử lại.',
        };
      }
    } finally {
      if (!_closed && api == _api) {
        busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> add(BoardStroke item) {
    if (!acceptsStroke || _closed || _outbox.containsKey(item.id)) {
      return Future.value();
    }
    _redo.clear();
    return _enqueue(item);
  }

  Future<void> _enqueue(BoardStroke item) {
    final owner = _api;
    _outbox[item.id] = item;
    _tail = _tail.then((_) async {
      if (_closed || owner != _api) return;
      try {
        await _sendStroke(item);
      } finally {
        if (!_closed && owner == _api) {
          _outbox.remove(item.id);
          notifyListeners();
        }
      }
    });
    notifyListeners();
    return _tail;
  }

  Future<void> _sendStroke(BoardStroke item) => _run((api) async {
    if (item.points.isEmpty ||
        item.points.length > 2000 ||
        (screen && item.kind == 'IMAGE')) {
      return;
    }
    for (int start = 0; start < item.points.length; start += 200) {
      final pts = item.points.sublist(
        start,
        math.min(start + 200, item.points.length),
      );
      final body = item.body(layer, pts);
      final ack = api == null
          ? {_revisionKey: revision + 1}
          : await api.draw('WB_STROKE', body);
      if (_closed || api != _api) return;
      _event('STROKE', {...body, ...ack});
    }
  });

  Future<void> edit(BoardStroke s, String text, Offset origin, {Size? size}) =>
      _run((api) async {
        if (screen || !owns(s)) return;
        final body = {
          'id': s.id,
          'text': text,
          'x': origin.dx,
          'y': origin.dy,
          if (size != null) ...{'w': size.width, 'h': size.height},
        };
        final ack = api == null
            ? {...body, _revisionKey: revision + 1}
            : await api.draw('WB_TEXT_UPDATE', body);
        if (!_closed && api == _api) {
          _redo.clear();
          _event('TEXT_UPDATED', ack);
        }
      });

  Future<void> remove({String? id, bool clear = false}) => _run((api) async {
    final command = clear
        ? 'WB_CLEAR'
        : id == null
        ? 'WB_UNDO'
        : 'WB_ERASE';
    final candidates = command == 'WB_UNDO' ? Map.of(_items) : null;
    final ack = api == null
        ? {'id': id ?? _items.keys.lastOrNull, _revisionKey: revision + 1}
        : await api.draw(command, {'layer': layer, 'id': ?id});
    if (_closed || api != _api || ack['changed'] == false || ack['id'] == '') {
      return;
    }
    _event(clear ? 'CLEARED' : 'UNDONE', ack);
    final undone = candidates?[ack['id']];
    if (command != 'WB_UNDO') {
      _redo.clear();
    } else if (undone != null &&
        !loading &&
        revision == ack[_revisionKey] &&
        !_items.containsKey(undone.id)) {
      _redo.add(undone);
    }
  }, manage: clear);

  Future<void> permission(bool allow, {String? target}) => _run((api) async {
    if (api == null) return;
    final before = _permissionVersion;
    await api.draw(
      'WB_PERMISSION',
      target == null
          ? {'open': allow}
          : {'targetParticipantId': target, 'allowed': allow},
    );
    if (api != _api || before != _permissionVersion) return;
    if (target == null) {
      open = allow;
    } else if (allow) {
      editors.add(target);
    } else {
      editors.remove(target);
    }
  }, manage: true);

  void _unbind() {
    presence.clear();
    _redo.clear();
    _api = null;
    _outbox.clear();
    _tail = Future.value();
    _ready = false;
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _subs.clear();
    _items.clear();
    _pending.clear();
    editors.clear();
    open = room == null;
    revision = 0;
    busy = loading = false;
    error = null;
  }

  Future<void> _unwatch(CollaborationApi api) async {
    try {
      await api.draw('INTERACTION_SYNC', {
        'watchBoard': false,
        'boardViewVersion': ++_viewVersion,
        'includeBoard': false,
        'boardOnly': true,
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _closed = true;
    room?.removeListener(_bind);
    if (!screen && _api != null && _watchVersion == _viewVersion) {
      unawaited(_unwatch(_api!));
    }
    _unbind();
    presence.dispose();
    super.dispose();
  }
}
