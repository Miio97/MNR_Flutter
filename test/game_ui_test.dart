import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/controller/game_controller.dart';
import 'package:mnr_flutter/ui/components/game_art.dart';
import 'package:mnr_flutter/ui/components/meeting_widgets.dart';
import 'package:mnr_flutter/ui/overlays/game_overlay.dart';
import 'package:mnr_flutter/ui/sheets/game_sheet.dart';

const players = [
  GamePlayer(participantId: 'a', name: 'An'),
  GamePlayer(participantId: 'b', name: 'Bình'),
  GamePlayer(participantId: 'c', name: 'Chi'),
];

GameState _snapshot({GameKind? kind, int revision = 1, int session = 1}) =>
    GameState(
      revision: revision,
      session: session,
      kind: kind,
      players: kind == null ? const [] : players,
      seconds: kind == null ? 0 : 8,
      startsAt: kind == null ? 0 : 1000,
      winner: kind == null ? -1 : 1,
      serverTime: 500,
    );

class _Game extends ChangeNotifier implements GameController {
  _Game(this.state, this.players, {this.isHost = false});

  @override
  GameState state;
  @override
  List<GamePlayer> players;
  @override
  final bool isHost;
  @override
  bool get busy => false;
  @override
  String? get error => null;
  @override
  int serverNow = 500;
  @override
  double get progress => state.progressAt(serverNow);
  @override
  int get remainingMs => state.remainingAt(serverNow);
  @override
  bool get running => remainingMs > 0;

  (GameKind, int, List<GamePlayer>)? started;

  void update({GameState? snapshot, int? now, List<GamePlayer>? roster}) {
    state = snapshot ?? state;
    serverNow = now ?? serverNow;
    players = roster ?? players;
    notifyListeners();
  }

  @override
  Future<bool> open() async {
    update(snapshot: _snapshot());
    return true;
  }

  @override
  Future<bool> start({
    required GameKind kind,
    required int seconds,
    required List<GamePlayer> players,
  }) async {
    started = (kind, seconds, players);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Host selects a game with at least two current members', (
    t,
  ) async {
    final game = _Game(_snapshot(session: 0), players, isHost: true);
    addTearDown(game.dispose);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: meetingTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => GameSheet(controller: game),
              ),
              child: const Text('Menu'),
            ),
          ),
        ),
      ),
    );

    Future<void> tap(String text) async {
      final item = find.text(text);
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await tap('Menu');
    await tap('Mở trò chơi');
    await tap('Đua vịt');
    await tap('Bỏ chọn');
    await tap('An');
    expect(find.text('Cần ít nhất 2 người để bắt đầu.'), findsOneWidget);
    await tap('Bắt đầu');
    expect(game.started, isNull);
    await tap('Chọn tất cả');
    game.update(roster: [players.last, players.first]);
    await t.pumpAndSettle();
    await tap('Bắt đầu');
    expect(game.started!.$1, GameKind.ducks);
    expect(game.started!.$2, 8);
    expect(game.started!.$3, [players.last, players.first]);
    expect(find.byType(GameSheet), findsNothing);
  });

  testWidgets('Guest can view the server winner but cannot run games', (
    t,
  ) async {
    final game = _Game(_snapshot(session: 0), players);
    addTearDown(game.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: GameSheet(controller: game)),
      ),
    );
    expect(find.text('Mở trò chơi'), findsNothing);
    game.update(snapshot: _snapshot(kind: GameKind.wheel), now: 9000);
    await t.pump();
    expect(find.text('Người thắng là Bình'), findsOneWidget);
    expect(find.text('Bắt đầu'), findsNothing);
    expect(find.text('Đóng trò chơi'), findsNothing);
  });

  testWidgets(
    'Animation follows server time and reopens only for a new round',
    (t) async {
      final game = _Game(_snapshot(kind: GameKind.wheel), players);
      addTearDown(game.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              height: 180,
              child: GameOverlay(controller: game),
            ),
          ),
        ),
      );
      expect(find.text('Sắp bắt đầu'), findsOneWidget);
      game.update(now: 5000);
      await t.pump();
      expect(find.text('Đang chơi'), findsOneWidget);
      expect(find.text('Người thắng'), findsNothing);
      await t.tap(find.byTooltip('Thu gọn trò chơi'));
      await t.pump();
      game.update(roster: players.reversed.toList(), now: 9000);
      await t.pump();
      expect(find.text('Xem trò chơi'), findsOneWidget);
      for (final kind in GameKind.values) {
        final round = _snapshot(kind: kind, revision: kind.index + 2);
        game.update(snapshot: round);
        await t.pump();
        expect(find.text('Người thắng'), findsOneWidget);
        expect(find.text('#2  Bình'), findsOneWidget);
        expect(GameArt(round, 1).leader, round.winner);
      }
      game.update(snapshot: _snapshot(session: 0, revision: 5));
      await t.pump();
      expect(find.text('Người thắng'), findsNothing);
      expect(find.text('Xem trò chơi'), findsNothing);
    },
  );
}
