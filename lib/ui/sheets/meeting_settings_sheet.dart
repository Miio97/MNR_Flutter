part of 'meeting_sheet.dart';

extension _Management on _SheetState {
  _Body management() {
    final count = s.members.length;
    final session = s.roomSession;

    final lockText = s.locked ? 'Mở khóa phòng' : 'Khóa phòng';
    if (page == Panel.leave) return leaveRoom();
    if (!s.isHost) return ([label('Chỉ dành cho chủ phòng')], null);
    switch (page) {
      case Panel.settings:
        return (
          [
            ...admissionStatus(),
            section('Quyền vào phòng'),
            if (s.hasAdmissionView)
              toggle(
                'Phòng chờ',
                session != null &&
                        s.approval &&
                        s.waiting.isNotEmpty &&
                        !s.locked
                    ? 'Tắt để tự động duyệt những người đang chờ.'
                    : 'Phê duyệt thành viên trước khi vào',
                '5121705',
                s.approval,
                (v) {
                  if (session != null) {
                    runAction(() => session.setApproval(v));
                  } else {
                    s.update(() => s.approval = v);
                  }
                },
              ),
            row(
              lockText,
              s.locked
                  ? 'Cho phép người mới tham gia'
                  : 'Ngăn người mới tham gia',
              icon: 'b306404f',
              end: badge(s.locked ? 'Đã khóa' : 'Đang mở'),
              tap: () => go(Panel.lock),
            ),
            if (session == null) ...[
              toggle(
                'Tắt micro khi vào phòng',
                'Tắt micro của thành viên mới',
                '7932309d',
                s.muteOnEntry,
                (v) => s.update(() => s.muteOnEntry = v),
              ),
              row(
                'Quyền chung',
                'Quyền chia sẻ và trò chuyện',
                icon: '187e51a6',
                tap: () => go(Panel.rights),
              ),
            ],
            row(
              'Kết thúc cuộc họp',
              'Đóng phòng cho tất cả thành viên',
              leading: const Icon(Icons.call_end_rounded, color: pink),
              color: pink,
              fill: dangerTint,
              tap: () => go(Panel.end),
            ),
          ],
          null,
        );
      case Panel.waiting:
      case Panel.approve:
        return admission();
      case Panel.lock:
        return (
          [
            hint(
              '$count người đang trong phòng',
              'Thành viên hiện tại vẫn có thể tiếp tục cuộc gọi.',
              '187e51a6',
            ),
            hint(
              s.locked
                  ? 'Cho phép người mới tham gia'
                  : 'Người đang chờ chưa được vào',
              'Bạn có thể đổi lại trong Cài đặt cuộc họp.',
              'ddac692',
              warn: true,
            ),
          ],
          pair(
            primaryButton(s.locked ? lockText : 'Khóa phòng ngay', () {
              if (session != null) {
                runAction(() => session.setLocked(!s.locked), dismiss: true);
                return;
              }
              s.update(() => s.locked = !s.locked);
              close();
            }, icon: 'a4eead8'),
            s.locked ? 'Giữ phòng khóa' : 'Giữ phòng mở',
          ),
        );
      case Panel.rights:
        if (session != null) return members();
        return (
          [
            tabs(
              ['Mọi người', 'Chỉ chủ phòng'],
              rights.isEmpty ? 1 : 0,
              (i) => change(() {
                rights.clear();
                if (i == 0) {
                  rights.addAll([Panel.share, Panel.chat, Panel.reactions]);
                }
              }),
            ),
            for (final (p, title, desc, icon) in [
              (
                Panel.share,
                'Chia sẻ màn hình',
                'Chia sẻ cửa sổ hoặc màn hình',
                'f291dadf',
              ),
              (
                Panel.chat,
                'Gửi tin nhắn',
                'Cho phép trò chuyện chung',
                '838cb49c',
              ),
              (
                Panel.reactions,
                'Gửi biểu cảm',
                'Hiển thị phản ứng trên video',
                'f79b8a6a',
              ),
            ])
              toggle(
                title,
                desc,
                icon,
                rights.contains(p),
                (v) => change(() => v ? rights.add(p) : rights.remove(p)),
              ),
          ],
          primaryButton('Lưu quyền', () {
            s.update(
              () => s.permissions
                ..clear()
                ..addAll(rights),
            );
            close();
          }, icon: 'd2aa9561'),
        );
      case Panel.mute:
        final active = s.activeMics.toList();
        return (
          [
            hint(
              'Tắt tiếng tất cả',
              s.isLiveRoom
                  ? 'Tắt micro của mọi người trừ bạn. Thành viên có thể bật lại.'
                  : 'Tắt micro của mọi người, trừ bạn.',
              'ac437e68',
            ),
            if (!s.isLiveRoom)
              toggle(
                'Cho phép tự bật lại micro',
                'Thành viên có thể bật micro khi cần phát biểu',
                '7932309d',
                unmute,
                (v) => change(() => unmute = v),
              ),
            for (final p in active)
              personRow(
                p,
                s.photos[p.participantId],
                'Micro đang bật',
                session == null
                    ? () => s.mute(p)
                    : () => runAction(() => session.mute(p.participantId)),
                glyph('f444c0e8', 16),
              ),
            if (active.isEmpty) label('Không có micro đang bật'),
          ],
          pair(
            primaryButton(
              'Tắt tiếng tất cả',
              session != null && active.isEmpty
                  ? null
                  : () {
                      if (session != null) {
                        runGroup(
                          [for (final p in active) p.participantId],
                          session.mute,
                          'Đã gửi lệnh tắt micro cho',
                        );
                        return;
                      }
                      s.allowUnmute = unmute;
                      s.mute();
                      close();
                    },
              icon: '21454b7a',
            ),
            'Hủy',
          ),
        );
      case Panel.transfer:
      case Panel.remove:
        return transferOrRemove();
      case Panel.end:
        return leaveRoom();
      default:
        throw StateError('$page');
    }
  }
}
