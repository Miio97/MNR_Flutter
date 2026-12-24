import 'package:material_ui/material_ui.dart';

import '../components/meeting_widgets.dart';

class ChatInput extends StatelessWidget {
  const ChatInput({
    super.key,
    required this.input,
    required this.busy,
    required this.send,
  });
  final TextEditingController input;
  final bool busy;
  final VoidCallback send;
  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      Expanded(
        child: TextField(
          controller: input,
          enabled: !busy,
          onSubmitted: (_) => send(),
          textInputAction: TextInputAction.send,
          decoration: const InputDecoration(hintText: 'Nhập tin nhắn…'),
        ),
      ),
      IconButton(
        tooltip: 'Gửi',
        style: IconButton.styleFrom(
          backgroundColor: tint,
          minimumSize: const Size.square(48),
        ),
        onPressed: busy ? null : send,
        icon: glyph('46ad2b75', 19, mint),
      ),
    ],
  );
}
