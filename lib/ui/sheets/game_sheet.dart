import 'package:material_ui/material_ui.dart';

import '../../controller/game_controller.dart';
import '../components/game_art.dart';
import '../components/meeting_widgets.dart';

/// Điều khiển phòng chơi trên phiên WSS hiện tại. Đóng bảng không đóng trò chơi.
class GameSheet extends StatefulWidget {
  const GameSheet({super.key, required this.controller});

  final GameController controller;

  @override
  State<GameSheet> createState() => _GameSheetState();
}

class _GameSheetState extends State<GameSheet> {
  GameController get game => widget.controller;
  late GameKind _kind = game.state?.kind ?? GameKind.wheel;
  late int _seconds = game.state?.hasRound == true ? game.state!.seconds : 8;
  final _excluded = <String>{};

  Future<void> _finish(Future<bool> command) async {
    final ok = await command;
    if (ok && mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: game,
    builder: (context, _) {
      final state = game.state;
      final players = game.players;
      // Không gửi ID đã rời phòng, giữ nguyên thứ tự thành viên hiện tại.
      final chosen = players
          .where((p) => !_excluded.contains(p.participantId))
          .toList();
      final configuring = game.isHost && state?.isOpen == true && !game.running;
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Material(
            color: canvas,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.sports_esports_outlined,
                        color: mint,
                        size: 26,
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: label('Mini game', bold: true, size: 21)),
                      IconButton(
                        tooltip: 'Đóng bảng trò chơi',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  if (game.error case final message?)
                    row(
                      message,
                      '',
                      color: pink,
                      fill: dangerTint,
                      end: IconButton(
                        tooltip: 'Đồng bộ lại',
                        onPressed: game.busy ? null : game.sync,
                        icon: const Icon(Icons.refresh_rounded, color: pink),
                      ),
                    ),
                  if (game.busy) const LinearProgressIndicator(),
                  const SizedBox(height: 10),
                  if (state == null) ...[
                    if (game.error == null) label('Đang đồng bộ trò chơi…'),
                  ] else if (!state.isOpen) ...[
                    _intro(),
                    if (game.isHost) ...[
                      const SizedBox(height: 16),
                      AppButton(
                        label: 'Mở trò chơi',
                        onPressed: game.busy ? null : game.open,
                      ),
                    ],
                  ] else ...[
                    if (state.hasRound) _summary(state),
                    if (configuring) ...[
                      if (state.hasRound) const SizedBox(height: 16),
                      _options(),
                      _roster(players, chosen.length),
                      const SizedBox(height: 14),
                      if (chosen.length < 2)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: label(
                            'Cần ít nhất 2 người để bắt đầu.',
                            color: gold,
                          ),
                        ),
                      AppButton(
                        label: 'Bắt đầu',
                        icon: Icons.play_arrow_rounded,
                        onPressed: game.busy || chosen.length < 2
                            ? null
                            : () => _finish(
                                game.start(
                                  kind: _kind,
                                  seconds: _seconds,
                                  players: chosen,
                                ),
                              ),
                      ),
                    ] else if (!state.hasRound)
                      label('Chủ phòng đang chuẩn bị vòng chơi.'),
                    if (game.isHost) ...[
                      const SizedBox(height: 8),
                      action(
                        'Đóng trò chơi',
                        game.busy ? null : () => _finish(game.close()),
                        color: pink,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _intro() => Container(
    padding: const EdgeInsets.all(16),
    decoration: box(tint, 20, Colors.transparent),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final kind in GameKind.values)
              Icon(kind.icon, color: mint, size: 30),
          ],
        ),
        const SizedBox(height: 12),
        label(
          game.isHost ? 'Chọn người may mắn' : 'Trò chơi chưa mở',
          size: 17,
          bold: true,
        ),
        const SizedBox(height: 4),
        label(
          game.isHost
              ? 'Mở trò chơi để chọn Vòng quay, Đua vịt hoặc Roulette. Mọi người trong phòng đều có thể xem.'
              : 'Khi chủ phòng bắt đầu, vòng chơi sẽ hiện ngay trong cuộc họp.',
        ),
      ],
    ),
  );

  Widget _summary(GameState state) {
    final finished =
        !game.running &&
        state.winner >= 0 &&
        state.winner < state.players.length;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: box(tint, 16, Colors.transparent),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label(
            '${state.kind!.label} · ${state.seconds} giây',
            color: mint,
            bold: true,
          ),
          const SizedBox(height: 4),
          label(
            finished
                ? 'Người thắng là ${state.players[state.winner].name}'
                : 'Vòng chơi đang diễn ra',
            size: 16,
            bold: true,
          ),
          const SizedBox(height: 6),
          label(
            state.players.indexed
                .map((entry) => '#${entry.$1 + 1} ${entry.$2.name}')
                .join(' · '),
            color: muted,
            size: 13,
          ),
        ],
      ),
    );
  }

  Widget _options() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      label('Chọn trò chơi', size: 16, bold: true),
      const SizedBox(height: 8),
      Row(
        spacing: 8,
        children: [
          for (final kind in GameKind.values)
            Expanded(
              child: Semantics(
                selected: _kind == kind,
                button: true,
                child: Material(
                  color: _kind == kind ? tint : surface,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: _kind == kind ? mint : line),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: game.busy
                        ? null
                        : () => setState(() => _kind = kind),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 2,
                      ),
                      child: Column(
                        spacing: 6,
                        children: [
                          Icon(kind.icon, color: _kind == kind ? mint : muted),
                          label(
                            kind.label,
                            bold: true,
                            size: 13,
                            color: _kind == kind ? mint : ink,
                            align: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(child: label('Thời lượng', size: 16, bold: true)),
          badge('$_seconds giây'),
        ],
      ),
      Slider(
        min: 1,
        max: 60,
        divisions: 59,
        value: _seconds.toDouble(),
        semanticFormatterCallback: (v) => '${v.round()} giây',
        onChanged: game.busy
            ? null
            : (v) => setState(() => _seconds = v.round()),
      ),
    ],
  );

  Widget _roster(List<GamePlayer> players, int count) {
    final all = count == players.length;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: label(
                'Người chơi ($count/${players.length})',
                size: 16,
                bold: true,
              ),
            ),
            TextButton(
              onPressed: game.busy || players.isEmpty
                  ? null
                  : () => setState(() {
                      _excluded.clear();
                      if (all) {
                        _excluded.addAll(players.map((p) => p.participantId));
                      }
                    }),
              child: Text(all ? 'Bỏ chọn' : 'Chọn tất cả'),
            ),
          ],
        ),
        if (players.isNotEmpty)
          Material(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 214),
              child: ListView.builder(
                primary: false,
                shrinkWrap: true,
                itemCount: players.length,
                itemBuilder: (context, index) {
                  final player = players[index];
                  final id = player.participantId;
                  return CheckboxListTile(
                    key: ValueKey(id),
                    title: label(player.name, lines: 2),
                    value: !_excluded.contains(id),
                    onChanged: game.busy
                        ? null
                        : (checked) => setState(() {
                            if (checked == true) {
                              _excluded.remove(id);
                            } else {
                              _excluded.add(id);
                            }
                          }),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}
