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
            'Giơ tay',
            'Mỉm cười',
            'Tuyệt vời',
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
        : [
            '39adde37',
            '8a71e014',
            'caae7901',
            '7f772e18',
            '6ae8727f',
            'fc32b492',
          ];
    final colors = sticker ? [1, 5, 0, 2, 6, 4] : [0, 5, 1, 4, 2, 6];
    void hand() {
      s.update(() => s.hand = !s.hand);
      close();
    }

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
            if (category == 0 ||
                category == 1 && [0, 2, 3].contains(i) ||
                category == 2 && [1, 4, 5].contains(i))
              (
                labels[i],
                icons[i],
                colors[i],
                () {
                  if (!sticker && i == 3) {
                    hand();
                    return;
                  }
                  s.react(
                    sticker ? labels[i] : ['👍', '💚', '🎉', '✋', '😊', '✨'][i],
                    icon: sticker ? icons[i] : null,
                  );
                  close();
                },
              ),
        ]),
        if (sticker)
          hint(
            'Hiển thị trong 5 giây',
            'Nhãn dán chỉ xuất hiện trong phiên mẫu.',
            '4de1aa2d',
          )
        else
          row(
            s.hand ? 'Hạ tay' : 'Giơ tay để phát biểu',
            'Chỉ hiển thị trên thiết bị này.',
            icon: '39c0aa80',
            tap: hand,
            fill: tint,
            color: mint,
          ),
      ],
      null,
    );
  }
}
