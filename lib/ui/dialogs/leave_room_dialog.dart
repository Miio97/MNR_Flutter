part of '../sheets/meeting_sheet.dart';

extension _LeaveRoom on _SheetState {
  _Body leaveRoom() {
    final count = s.members.length;
    final others = s.others;
    if (page == Panel.leave) {
      return (
        [
          if (s.isHost) ...[
            hint(
              'Bạn đang là chủ phòng',
              'Nếu muốn bàn giao quyền quản lý, hãy chuyển chủ phòng trước khi rời.',
              'ebb95349',
              warn: true,
            ),
            if (others.isNotEmpty)
              row(
                'Chuyển chủ phòng',
                'Chọn một thành viên trong phòng',
                icon: 'c8537c1f',
                tap: () => go(Panel.transfer),
              ),
          ] else
            row(s.title, '$count thành viên', icon: '52aa9404'),
        ],
        pair(
          primaryButton(
            'Rời phòng',
            () => Navigator.pop(context, MeetingExit.left),
            icon: '9fc0aef',
            danger: true,
          ),
          'Ở lại cuộc họp',
        ),
      );
    }

    return (
      [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: box(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              label(s.title, size: 18, bold: true),
              Wrap(
                spacing: 8,
                children: [badge(s.demo.time), badge('$count thành viên')],
              ),
            ],
          ),
        ),
        hint(
          'Phiên họp mẫu',
          'Không lưu ghi chú hoặc bản ghi sau khi thoát.',
          '4ff40aa8',
        ),
      ],
      pair(
        primaryButton(
          'Kết thúc cho tất cả',
          () => Navigator.pop(context, MeetingExit.ended),
          icon: '9fc0aef',
          danger: true,
        ),
        'Tiếp tục cuộc họp',
      ),
    );
  }
}
