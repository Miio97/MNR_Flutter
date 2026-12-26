import 'package:material_ui/material_ui.dart';

import '../../controller/game_controller.dart';
import '../components/game_art.dart';
import '../components/meeting_widgets.dart';

class GameOverlay extends StatelessWidget {
  const GameOverlay({super.key, required this.controller, this.onManage});

  final GameController controller;
  final VoidCallback? onManage;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final round = controller.state;
      if (round == null || !round.isOpen) return const SizedBox.shrink();
      if (!round.hasRound) return _chip('Mini game', onManage);
      return _RoundPanel(
        key: ValueKey((round.session, round.revision)),
        game: controller,
        round: round,
        onManage: onManage,
      );
    },
  );
}

Widget _chip(String text, VoidCallback? onPressed) => Align(
  alignment: Alignment.topRight,
  child: FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: mint,
      foregroundColor: surface,
    ),
    icon: const Icon(Icons.sports_esports_outlined),
    label: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
  ),
);

class _RoundPanel extends StatefulWidget {
  const _RoundPanel({
    super.key,
    required this.game,
    required this.round,
    required this.onManage,
  });

  final GameController game;
  final GameState round;
  final VoidCallback? onManage;

  @override
  State<_RoundPanel> createState() => _RoundPanelState();
}

class _RoundPanelState extends State<_RoundPanel>
    with SingleTickerProviderStateMixin {
  bool _collapsed = false;
  late final AnimationController _frames;

  @override
  void initState() {
    super.initState();
    // Chỉ dùng ticker để vẽ lại. GameController cung cấp tiến độ từ máy chủ.
    _frames = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.game.remainingMs),
      animationBehavior: AnimationBehavior.preserve,
    );
    if (widget.game.running) _frames.forward();
  }

  @override
  void dispose() {
    _frames.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_collapsed) {
      return _chip('Xem trò chơi', () => setState(() => _collapsed = false));
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400, maxHeight: 382),
        child: LayoutBuilder(
          builder: (context, bounds) {
            if (bounds.maxHeight < 124 || bounds.maxWidth < 220) {
              return _chip(widget.round.kind!.label, widget.onManage);
            }
            final compact = bounds.maxHeight < 240;
            return Material(
              color: ink,
              elevation: 6,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xff11584f), ink],
                  ),
                ),
                child: AnimatedBuilder(
                  animation: _frames,
                  builder: (context, _) => _frame(context, compact),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _frame(BuildContext context, bool compact) {
    final round = widget.round;
    final game = widget.game;
    final progress = game.progress;
    final finished = progress >= 1;
    final waiting = game.serverNow < round.startsAt;
    final reduced = MediaQuery.disableAnimationsOf(context) && !finished;
    final art = GameArt(round, reduced ? 0 : progress);
    final index = finished ? round.winner : art.leader;
    final seconds = (game.remainingMs / 1000).ceil().clamp(0, round.seconds);
    final summary = LayoutBuilder(
      builder: (context, space) => FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: space.maxWidth,
          child: Semantics(
            liveRegion: finished,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                label(
                  finished
                      ? 'Người thắng'
                      : waiting
                      ? 'Sắp bắt đầu'
                      : 'Đang chơi',
                  bold: true,
                  size: 13,
                  color: videoMint,
                ),
                label(
                  waiting || reduced
                      ? '${round.players.length} người chơi'
                      : '#${index + 1}  ${round.players[index].name}',
                  size: 20,
                  bold: true,
                  color: surface,
                  lines: 1,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Column(
      children: [
        SizedBox(
          height: 48,
          child: Row(
            children: [
              const SizedBox(width: 14),
              Icon(round.kind!.icon, color: videoMint),
              const SizedBox(width: 8),
              Expanded(
                child: label(
                  round.kind!.label,
                  color: surface,
                  bold: true,
                  lines: 1,
                  size: 16,
                ),
              ),
              if (!finished) badge('${seconds}s'),
              if (widget.onManage != null)
                IconButton(
                  tooltip: game.isHost
                      ? 'Quản lý trò chơi'
                      : 'Thông tin trò chơi',
                  icon: Icon(
                    game.isHost
                        ? Icons.tune_rounded
                        : Icons.info_outline_rounded,
                    color: surface,
                  ),
                  onPressed: widget.onManage,
                ),
              IconButton(
                tooltip: 'Thu gọn trò chơi',
                onPressed: () => setState(() => _collapsed = true),
                icon: const Icon(Icons.expand_more_rounded, color: surface),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
            child: Flex(
              direction: compact ? Axis.horizontal : Axis.vertical,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: compact ? 3 : 4,
                  child: CustomPaint(painter: art),
                ),
                Expanded(flex: compact ? 2 : 1, child: summary),
              ],
            ),
          ),
        ),
        LinearProgressIndicator(
          value: progress,
          color: videoMint,
          backgroundColor: Colors.white12,
        ),
      ],
    );
  }
}
