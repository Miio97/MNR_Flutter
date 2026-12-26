part of 'meeting_sheet.dart';

extension _FilePanel on _SheetState {
  _Body filePanel() {
    return (
      [
        hint(
          'Chưa có tệp chia sẻ',
          'Mở thẻ Tệp chia sẻ trượt từ cạnh phải để chọn tệp hệ thống và truyền tệp.',
          'e9a00dc7',
        ),
      ],
      primaryButton(
        'Chọn tệp từ thiết bị',
        () => show('Hãy mở thẻ Tệp chia sẻ trong phòng họp thực tế.'),
        icon: '53138893',
      ),
    );
  }
}
