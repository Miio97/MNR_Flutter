import 'dart:async';

import '../model/game.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// Dùng WSS đã xác thực của phòng. Chỉ INTERACTION_SYNC bọc dữ liệu trong game.
final class GameApi {
  const GameApi(this._signal, this.roomId);

  final SignalGateway _signal;
  final String roomId;

  Future<GameState> _request(String type, Map<String, dynamic> body) async {
    final reply = await _signal.request(
      type,
      body,
      roomId: roomId,
      expected: 'INTERACTION_REPLY',
    );
    final snapshot = type == 'INTERACTION_SYNC' ? reply['game'] : reply;
    if (snapshot is! Map<String, dynamic>) {
      throw const ApiException('INVALID_RESPONSE');
    }
    return GameState.fromJson(snapshot);
  }

  Future<GameState> sync() =>
      _request('INTERACTION_SYNC', const {'includeBoard': false});

  Future<GameState> open(int revision) =>
      _request('GAME_OPEN', {'revision': revision});

  Future<GameState> start(
    int revision,
    GameKind kind,
    int seconds,
    List<GamePlayer> players,
  ) => _request('GAME_START', {
    'revision': revision,
    'kind': kind.code,
    'seconds': seconds,
    'players': [for (final player in players) player.toJson()],
  });

  Future<GameState> close(int revision) =>
      _request('GAME_CLOSE', {'revision': revision});

  StreamSubscription<SignalEvent> onChanged(
    void Function(GameState snapshot) receive,
    void Function() invalid,
  ) => _signal.onEvent('GAME_CHANGED', (event) {
    if (event.roomId != roomId) return;
    try {
      receive(GameState.fromJson(event.body));
    } on FormatException {
      invalid();
    }
  }, roomId: roomId);
}
