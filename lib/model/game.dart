import 'dart:math' as math;

enum GameKind {
  wheel('WHEEL'),
  ducks('DUCKS'),
  roulette('ROULETTE');

  const GameKind(this.code);
  final String code;
}

final class GamePlayer {
  const GamePlayer({required this.participantId, required this.name});

  final String participantId;
  final String name;

  static final _control = RegExp(r'[\x00-\x1f\x7f-\x9f]');

  bool get valid =>
      participantId.isNotEmpty &&
      participantId.length <= 96 &&
      name.trim().isNotEmpty &&
      name.length <= 100 &&
      !_control.hasMatch(name);

  Map<String, dynamic> toJson() => {
    'participantId': participantId,
    'name': name.trim(),
  };
}

/// Một vòng dùng đúng thứ tự người chơi và chỉ số thắng do máy chủ trả về.
final class GameState {
  const GameState({
    required this.revision,
    required this.session,
    required this.kind,
    required this.players,
    required this.seconds,
    required this.startsAt,
    required this.winner,
    required this.serverTime,
  });

  final int revision, session, seconds, startsAt, winner, serverTime;
  final GameKind? kind;
  final List<GamePlayer> players;
  bool get isOpen => session > 0;
  bool get hasRound => isOpen && kind != null && seconds > 0;

  int remainingAt(int now) =>
      hasRound ? math.max(0, startsAt + seconds * 1000 - now) : 0;

  double progressAt(int now) =>
      hasRound ? ((now - startsAt) / (seconds * 1000)).clamp(0.0, 1.0) : 0;

  factory GameState.fromJson(Map<String, dynamic> json) {
    const invalid = FormatException('Invalid game snapshot');
    if (json case {
      'revision': int revision,
      'session': int session,
      'seconds': int seconds,
      'startsAt': int startsAt,
      'serverTime': int serverTime,
      'winner': int winner,
      'players': List entries,
    }) {
      final code = json['kind'];
      final kind = GameKind.values.where((k) => k.code == code).firstOrNull;
      if (revision < 0 || session < 0 || serverTime < 0) throw invalid;
      if (code == null) {
        if (entries.isNotEmpty ||
            seconds != 0 ||
            winner != -1 ||
            startsAt != 0) {
          throw invalid;
        }
      } else if (kind == null ||
          session == 0 ||
          seconds < 1 ||
          seconds > 60 ||
          startsAt < 0 ||
          entries.length < 2 ||
          winner < 0 ||
          winner >= entries.length) {
        throw invalid;
      }
      final ids = <String>{};
      final players = <GamePlayer>[];
      for (final entry in entries) {
        if (entry case {'participantId': String id, 'name': String name}) {
          final player = GamePlayer(participantId: id, name: name);
          if (!player.valid || !ids.add(id)) throw invalid;
          players.add(player);
        } else {
          throw invalid;
        }
      }
      return GameState(
        revision: revision,
        session: session,
        kind: kind,
        players: List.unmodifiable(players),
        seconds: seconds,
        startsAt: startsAt,
        winner: winner,
        serverTime: serverTime,
      );
    }
    throw invalid;
  }
}
