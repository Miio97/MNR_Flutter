part of 'meeting_sheet.dart';

extension _Reactions on _SheetState {
  _Body reactions() {
    final sticker = page == Panel.stickers;
    final labels = sticker
        ? [
            'Tuyệt vời',
            'Cảm ơn',
            'Làm tốt lắm',
            'Ý hay!',
            'Chúc mừng',
            'Xin chào',
          ]
        : [
            'Tán thành',
            'Yêu thích',
            'Chúc mừng',
            'Vỗ tay',
            'Cười vui',
            'Ngạc nhiên',
          ];
    final icons = sticker
        ? [
            '82c6e64f',
            '8a71e014',
            '39adde37',
            'af85ecf9',
            '9110e7da',
            '7f772e18',
          ]
        : ['👍', '💚', '🎉', '👏', '😂', '😮'];
    final colors = sticker ? [1, 5, 0, 2, 6, 4] : [0, 5, 1, 4, 2, 6];

    return (
      [
        if (sticker)
          tabs(
            ['Nổi bật', 'Công việc', 'Vui vẻ'],
            category,
            (i) => change(() => category = i),
          ),
        grid([
          for (int i = 0; i < 6; i++)
            if (!sticker ||
                category == 0 ||
                category == 1 && [0, 2, 3].contains(i) ||
                category == 2 && [1, 4, 5].contains(i))
              (
                labels[i],
                icons[i],
                colors[i],
                () {
                  s.react(
                    sticker ? labels[i] : icons[i],
                    icon: sticker ? icons[i] : null,
                  );
                  close();
                },
              ),
        ], emoji: !sticker),
        if (sticker)
          hint(
            'Hiển thị trong 5 giây',
            'Nhãn dán chỉ xuất hiện trong phiên mẫu.',
            '4de1aa2d',
          ),
      ],
      null,
    );
  }
}
