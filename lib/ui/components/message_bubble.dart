import 'package:material_ui/material_ui.dart';

import '../../controller/chat_controller.dart';
import '../../model/message.dart';
import 'meeting_widgets.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble(this.m, {required this.mine, super.key});
  final Message m;
  final bool mine;

  @override
  Widget build(BuildContext context) => ChatEntryBubble(
    entry: ChatEntry.fromServer(m),
    mine: mine,
  );
}

/// Bong bóng tin nhắn hỗ trợ trạng thái Đang gửi / Đã gửi / Chưa rõ / Lỗi và nút Thử lại.
class ChatEntryBubble extends StatelessWidget {
  const ChatEntryBubble({
    super.key,
    required this.entry,
    required this.mine,
    this.onRetry,
    this.onDiscard,
  });

  final ChatEntry entry;
  final bool mine;
  final VoidCallback? onRetry;
  final VoidCallback? onDiscard;

  static String _formatClock(DateTime utcOrLocal) {
    final local = utcOrLocal.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final hasIssue =
        entry.state == ChatDeliveryState.failed ||
        entry.state == ChatDeliveryState.uncertain;
    final metaText = switch (entry.state) {
      ChatDeliveryState.sending => '${mine ? "Bạn" : entry.displayName}  ·  Đang gửi…',
      ChatDeliveryState.sent =>
        '${mine ? "Bạn" : entry.displayName}  ·  ${_formatClock(entry.sentAt)}',
      ChatDeliveryState.uncertain =>
        '${mine ? "Bạn" : entry.displayName}  ·  Chưa xác nhận',
      ChatDeliveryState.failed =>
        '${mine ? "Bạn" : entry.displayName}  ·  Chưa gửi được',
    };

    return Column(
      crossAxisAlignment: mine
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      spacing: 4,
      children: [
        label(
          metaText,
          size: 11.5,
          color: hasIssue ? pink : muted,
        ),
        Container(
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: box(
            hasIssue
                ? dangerTint
                : mine
                ? tint
                : const Color(0xffedf2f4),
            14,
            hasIssue ? pink.withValues(alpha: 0.35) : Colors.transparent,
          ),
          child: label(entry.content),
        ),
        if (hasIssue && (onRetry != null || onDiscard != null))
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              if (entry.errorMessage != null)
                Flexible(
                  child: label(entry.errorMessage!, size: 11, color: pink),
                ),
              if (onRetry != null)
                InkWell(
                  onTap: onRetry,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: label('Thử lại', size: 12, color: mint, bold: true),
                  ),
                ),
              if (onDiscard != null)
                InkWell(
                  onTap: onDiscard,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: label('Bỏ', size: 12, color: muted),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
