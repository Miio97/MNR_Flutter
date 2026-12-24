part of '../sheets/meeting_sheet.dart';

extension _Board on _SheetState {
  _Body board() {
    return (
      [
        GestureDetector(
          onTapDown: (d) => change(() => marks.add(d.localPosition)),
          child: Container(
            height: 240,
            clipBehavior: Clip.antiAlias,
            decoration: box(const Color(0xffe9f4ef), 18),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/meeting/art3150.png',
                    fit: BoxFit.fill,
                  ),
                ),
                Positioned(
                  top: 14,
                  left: 16,
                  child: label('SƠ ĐỒ TRIỂN KHAI', size: 12, color: mint),
                ),
                for (final (x, y, text, fill) in [
                  (-.8, -.15, 'Ý tưởng', 0xfffff4d6),
                  (.8, -.15, 'Bản nháp', 0xffcef6e2),
                  (.8, .68, 'Phản hồi', 0xffdceafe),
                ])
                  Align(
                    alignment: Alignment(x, y),
                    child: FractionallySizedBox(
                      widthFactor: .37,
                      child: Container(
                        decoration: box(
                          Color(fill),
                          10,
                          const Color(0xffb6d5c8),
                        ),
                        padding: const EdgeInsets.all(8),
                        child: label(text, color: mint, lines: 1),
                      ),
                    ),
                  ),
                for (final point in marks)
                  Positioned(
                    left: point.dx - 8,
                    top: point.dy - 8,
                    child: const Icon(Icons.check, color: mint, size: 18),
                  ),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 4,
          children: [
            for (final (icon, text) in [
              ('d718e72f', 'Đánh dấu'),
              ('2c8e7239', 'Nhãn dán'),
              ('d3ac09fa', 'Thêm'),
              ('ff706522', 'Hoàn tác'),
            ])
              IconButton(
                tooltip: text,
                style: IconButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: line),
                  ),
                  backgroundColor: surface,
                  minimumSize: const Size.square(48),
                ),
                icon: glyph(icon),
                onPressed: () {
                  if (text == 'Hoàn tác') {
                    if (marks.isNotEmpty) change(() => marks.removeLast());
                  } else if (text == 'Nhãn dán' && s.can(Panel.stickers)) {
                    go(Panel.stickers);
                  } else {
                    show('Chạm vào sơ đồ để đánh dấu.');
                  }
                },
              ),
          ],
        ),
      ],
      action(
        'Lưu bản sao',
        () => show('Bản mẫu không tạo tệp trên thiết bị.'),
        icon: '1322d71e',
      ),
    );
  }
}
