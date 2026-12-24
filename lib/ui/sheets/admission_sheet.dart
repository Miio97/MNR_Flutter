part of 'meeting_sheet.dart';

extension _Admission on _SheetState {
  _Body admission() {
    final review = page == Panel.approve;
    final n = s.waiting.length;
    return (
      [
        if (!review || n == 0)
          hint(
            '$n người đang chờ',
            'Những người này chưa thể nghe hoặc xem cuộc họp.',
            '5121705',
          ),
        if (s.locked)
          hint(
            'Phòng đang khóa',
            'Mở khóa phòng trước khi cho người mới vào.',
            'ddac692',
            warn: true,
          ),
        for (final guest in s.waiting)
          Container(
            padding: review ? const EdgeInsets.all(8) : null,
            decoration: review ? box() : null,
            child: Column(
              spacing: 6,
              children: [
                row(
                  guest.name,
                  'Đang chờ phê duyệt',
                  leading: avatar(null, guest.name),
                  end: glyph(review ? '4de1aa2d' : 'b7c96cd0', 16),
                  tap: review ? null : () => go(Panel.approve),
                ),
                if (review)
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: action(
                          'Từ chối',
                          () => s.admit(guest.userId, false),
                        ),
                      ),
                      Expanded(
                        child: action(
                          'Cho vào',
                          s.locked ? null : () => s.admit(guest.userId, true),
                          icon: 'e0b535c0',
                          fill: tint,
                          color: mint,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
      ],
      review
          ? primaryButton(
              'Cho cả $n người vào',
              s.locked || n == 0
                  ? null
                  : () {
                      for (final i in s.waiting.toList()) {
                        s.admit(i.userId, true);
                      }
                      close();
                    },
              icon: 'fc02592d',
            )
          : pair(
              primaryButton(
                'Xem yêu cầu',
                () => go(Panel.approve),
                icon: 'd2aa9561',
              ),
              'Quay lại danh sách',
              () => go(Panel.members),
            ),
    );
  }
}
