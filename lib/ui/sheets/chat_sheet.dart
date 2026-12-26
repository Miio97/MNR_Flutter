part of 'meeting_sheet.dart';

extension _Chat on _SheetState {
  _Body chat() {
    return (
      [
        hint(
          'Chưa có tin nhắn',
          'Khung trò chuyện thời gian thực mở ở thẻ trượt bên phải màn hình.',
          '838cb49c',
        ),
      ],
      ChatInput(
        input: input,
        busy: false,
        send: () => show('Hãy mở thẻ Trò chuyện trong phòng họp thực tế.'),
      ),
    );
  }
}
