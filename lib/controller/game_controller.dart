import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/game_api.dart';
import '../api/signaling_client.dart';
import '../model/game.dart';
import '../services/room_session_service.dart';

export '../model/game.dart';

/// Theo dõi trò chơi của phiên đang tham gia. Vòng chơi và kết quả luôn do
/// máy chủ xác nhận, kể cả khi chủ phòng cũng là người chơi.
class GameController extends ChangeNotifier {
  GameController(this._room) {
    _room.addListener(_roomChanged);
    _roomChanged();
  }

  final RoomSessionService _room;
  final Stopwatch _elapsed = Stopwatch();
  GameApi? _api;
  StreamSubscription<SignalEvent>? _events;
  Timer? _finish;
  GameState? _state;
  String? _error;
  bool _busy = false;

  GameState? get state => _state;
  bool get isHost => _room.isHost;
  String? get error => _error;
  bool get busy => _busy;
  int get serverNow => (_state?.serverTime ?? 0) + _elapsed.elapsedMilliseconds;
  int get remainingMs => _state?.remainingAt(serverNow) ?? 0;
  bool get running => remainingMs > 0;
  double get progress => _state?.progressAt(serverNow) ?? 0;

  List<GamePlayer> get players => [
    for (final member in _room.participants)
      GamePlayer(participantId: member.participantId, name: member.displayName),
  ];

  void _roomChanged() {
    final id = _room.phase == RoomSessionPhase.joined
        ? _room.room?.roomId
        : null;
    if (id == _api?.roomId) {
      notifyListeners(); // Danh sách thành viên hoặc quyền chủ phòng đổi.
      return;
    }
    _detach();
    if (id == null) {
      notifyListeners();
      return;
    }

    // Đăng ký trước khi đọc để không bỏ lỡ vòng bắt đầu trong lúc đồng bộ.
    final api = _api = GameApi(_room.signal, id);
    _events = api.onChanged(
      (snapshot) {
        if (api == _api && _accept(snapshot)) notifyListeners();
      },
      () {
        if (api == _api && !busy) unawaited(sync());
      },
    );
    unawaited(sync());
  }

  void _detach() {
    _api = null; // Bỏ qua cả phản hồi muộn từ lần kết nối trước của cùng phòng.
    unawaited(_events?.cancel());
    _events = null;
    _finish?.cancel();
    _elapsed
      ..stop()
      ..reset();
    _state = null;
    _error = null;
    _busy = false;
  }

  bool _accept(GameState next) {
    final current = _state;
    if (current != null &&
        (next.revision < current.revision ||
            (next.revision == current.revision &&
                next.serverTime <= serverNow))) {
      return false;
    }
    _state = next;
    _error = null;
    _elapsed
      ..reset()
      ..start();
    _finish?.cancel();
    final remaining = remainingMs;
    if (remaining > 0) {
      _finish = Timer(Duration(milliseconds: remaining), notifyListeners);
    }
    return true;
  }

  Future<bool> sync() => _request((api) => api.sync());

  Future<bool> open() =>
      _request((api) => api.open(_state!.revision), requireOpen: false);

  Future<bool> close() =>
      _request((api) => api.close(_state!.revision), requireOpen: true);

  Future<bool> start({
    required GameKind kind,
    required int seconds,
    required List<GamePlayer> players,
  }) => _request((api) {
    if (running) throw const ApiException('GAME_RUNNING');
    if (seconds < 1 || seconds > 60) {
      throw const ApiException('GAME_DURATION');
    }
    final available = {for (final p in _room.participants) p.participantId};
    if (players.length < 2 ||
        players.any((p) => !p.valid || !available.remove(p.participantId))) {
      throw const ApiException('INVALID_PLAYERS');
    }
    return api.start(_state!.revision, kind, seconds, players);
  }, requireOpen: true);

  Future<bool> _request(
    Future<GameState> Function(GameApi api) send, {
    bool? requireOpen,
  }) async {
    final api = _api;
    if (api == null || busy) return false;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      if (requireOpen != null) {
        if (!isHost) throw const ApiException('HOST_REQUIRED');
        if (_state?.isOpen != requireOpen) {
          throw const ApiException('GAME_CHANGED');
        }
      }
      final next = await send(api);
      if (api != _api) return false;
      _accept(next);
      return true;
    } catch (e) {
      if (api != _api) return false;
      final code = ApiException.transport(e).code;
      try {
        if (code == 'GAME_PLAYERS') {
          await _room.refreshRoom();
        } else if (requireOpen != null &&
            (code == 'GAME_CHANGED' ||
                code == 'TIMEOUT' ||
                code == 'INVALID_RESPONSE' ||
                (code == 'GAME_RUNNING' && !running))) {
          // Chỉ đọc lại trạng thái, không phát lại lệnh ghi khi mất phản hồi.
          final latest = await api.sync();
          if (api == _api) _accept(latest);
        }
      } catch (_) {
        if (api == _api) _error = 'Không thể đồng bộ trò chơi. Hãy thử lại.';
        return false;
      }
      if (api == _api) _error = _message(code);
      return false;
    } finally {
      if (api == _api) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  static String _message(String code) => switch (code) {
    'HOST_REQUIRED' ||
    'FORBIDDEN' => 'Chỉ chủ phòng có thể điều khiển trò chơi.',
    'GAME_CHANGED' => 'Trạng thái trò chơi đã thay đổi. Hãy kiểm tra lại.',
    'GAME_RUNNING' => 'Hãy chờ vòng hiện tại kết thúc.',
    'GAME_DURATION' => 'Chọn thời lượng từ 1 đến 60 giây.',
    'GAME_PLAYERS' => 'Thành viên đã thay đổi. Hãy chọn lại người chơi.',
    'INVALID_PLAYERS' => 'Chọn ít nhất hai thành viên khác nhau có tên hợp lệ.',
    'TIMEOUT' => 'Máy chủ phản hồi chậm. Hãy kiểm tra lại trò chơi.',
    _ => 'Không thể đồng bộ trò chơi. Hãy thử lại.',
  };

  @override
  void dispose() {
    _room.removeListener(_roomChanged);
    _detach();
    super.dispose();
  }
}
