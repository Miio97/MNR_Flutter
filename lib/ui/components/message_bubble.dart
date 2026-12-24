import 'package:material_ui/material_ui.dart';

import '../components/meeting_widgets.dart';
import '../../model/message.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble(this.m, {required this.mine, super.key});
  final Message m;
  final bool mine;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: mine
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
    spacing: 4,
    children: [
      label(
        '${mine ? "Bạn" : m.displayName}  ·  ${m.sentAt.toLocal().toIso8601String().substring(11, 16)}',
        size: 12,
        color: muted,
      ),
      Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.all(12),
        decoration: box(
          mine ? tint : const Color(0xffedf2f4),
          14,
          Colors.transparent,
        ),
        child: label(m.content),
      ),
    ],
  );
}
