part of 'meeting_sheet.dart';

extension _Chat on _SheetState {
  _Body chat() {
    final busy =
        s.scenario == Scenario.chatLoading || s.scenario == Scenario.chatError;
    void send() {
      if (input.text.trim().isEmpty) return;
      s.send(input.text);
      input.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });
    }

    return (
      [
        if (busy) ...[
          if (s.scenario == Scenario.chatLoading)
            const LinearProgressIndicator(),
          label(s.scenario.label),
          action('Thử lại', () => s.update(() => s.scenario = Scenario.normal)),
        ] else if (s.messages.isEmpty)
          label('Chưa có tin nhắn', color: muted)
        else ...[
          label(
            s.messages.first.sentAt
                .toLocal()
                .toIso8601String()
                .substring(0, 10)
                .split('-')
                .reversed
                .join('/'),
            size: 12,
            color: muted,
          ),
          for (final m in s.messages)
            MessageBubble(m, mine: m.userId == s.selfUserId),
        ],
      ],
      ChatInput(input: input, busy: busy, send: send),
    );
  }
}
