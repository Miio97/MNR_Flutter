import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../controller/assistant_controller.dart';

class AssistantOverlay extends StatelessWidget {
  const AssistantOverlay(
    this.a, {
    super.key,
    required this.questions,
    required this.replay,
    required this.share,
  });
  final AssistantController a;
  final VoidCallback questions, replay, share;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([a, a.audio]),
    builder: (context, _) {
      final x = a.audio;
      final remaining = a.vision.remaining;
      if (a.ended) return const SizedBox.shrink();
      final colors = Theme.of(context).colorScheme;
      final text = remaining != null
          ? 'Tắt camera sau $remaining giây'
          : a.alert;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 4,
            children: [
              if (x.replay || x.storing)
                ActionChip(
                  avatar: Icon(
                    x.replay ? Icons.headphones : Icons.history,
                    size: 16,
                  ),
                  label: Text(
                    x.replay
                        ? (x.playing ? 'Đang nghe lại' : 'Đang dừng')
                        : 'Lưu tạm',
                  ),
                  onPressed: replay,
                ),
              if (a.settings.questions && !a.hidden && a.inbox.items.isNotEmpty)
                ActionChip(
                  avatar: const Icon(Icons.help_outline, size: 17),
                  label: Text('${a.inbox.items.length} câu hỏi'),
                  onPressed: questions,
                ),
            ],
          ),
          if (text != null)
            Material(
              elevation: 3,
              color: colors.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.only(left: 12, right: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colors.onSecondaryContainer),
                      ),
                    ),
                    if (remaining != null)
                      TextButton(
                        onPressed: a.keep,
                        child: const Text('Giữ camera'),
                      )
                    else ...[
                      if (a.offerShare)
                        TextButton(
                          onPressed: () {
                            a.dismiss();
                            share();
                          },
                          child: const Text('Chia sẻ ngay'),
                        ),
                      if (a.offerStop)
                        TextButton(
                          onPressed: () {
                            a.dismiss();
                            if (a.media.sharingPublished) {
                              unawaited(a.media.stopSharing());
                            }
                          },
                          child: const Text('Dừng chia sẻ'),
                        ),
                      IconButton(
                        tooltip: 'Bỏ qua',
                        onPressed: a.dismiss,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
