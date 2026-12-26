part of 'meeting_sheet.dart';

extension _Admission on _SheetState {
  List<Widget> admissionStatus() {
    final session = s.roomSession;
    if (session == null) return const [];
    if (session.admissionLoading) {
      return [label('Đang cập nhật phòng chờ…', color: muted)];
    }
    final error = session.admissionError;
    if (error == null && s.hasAdmissionView) return const [];
    return [
      label(
        error == null
            ? 'Chưa tải được phòng chờ.'
            : RoomController.errorMessage(error),
        color: pink,
      ),
      action('Tải lại phòng chờ', session.refreshAdmission),
    ];
  }

  void decide(int userId, bool approve) {
    final session = s.roomSession;
    if (session == null) {
      s.admit(userId, approve);
    } else {
      runAction(() => session.decideAdmission(userId, approve: approve));
    }
  }

  _Body admission() {
    final review = page == Panel.approve;
    final n = s.waiting.length;
    final session = s.roomSession;
    return (
      [
        ...admissionStatus(),
        if (s.hasAdmissionView && (!review || n == 0))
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
                          () => decide(guest.userId, false),
                        ),
                      ),
                      Expanded(
                        child: action(
                          'Cho vào',
                          s.locked ? null : () => decide(guest.userId, true),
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
                      if (session != null) {
                        runGroup(
                          [for (final guest in s.waiting) guest.userId],
                          (id) => session.decideAdmission(id, approve: true),
                          'Đã duyệt',
                        );
                        return;
                      }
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
