part of 'meeting_sheet.dart';

extension _Management on _SheetState {
  _Body management() {
    final count = s.members.length;
    final others = s.others.toList();

    final lockText = s.locked ? 'Mở khóa phòng' : 'Khóa phòng';
    if (page == Panel.leave) return leaveRoom();
    if (!s.isHost) return ([label('Chỉ dành cho chủ phòng')], null);
    switch (page) {
      case Panel.settings:
        return (
          [
            toggle(
              'Phòng chờ',
              'Phê duyệt thành viên trước khi vào',
              '5121705',
              s.approval,
              (v) => s.update(() => s.approval = v),
            ),
            toggle(
              'Âm thanh khi vào phòng',
              'Tắt micro của thành viên mới',
              '7932309d',
              s.muteOnEntry,
              (v) => s.update(() => s.muteOnEntry = v),
            ),
            for (final (p, title, desc, icon) in [
              (
                Panel.rights,
                'Phân quyền',
                'Quyền chia sẻ và trò chuyện',
                '187e51a6',
              ),
              (Panel.lock, lockText, 'Ngăn người mới tham gia', 'b306404f'),
              (
                Panel.transfer,
                'Chuyển chủ phòng',
                'Bàn giao quyền quản lý',
                'c8537c1f',
              ),
              (
                Panel.mute,
                'Tắt micro',
                'Điều phối âm thanh trong phòng',
                '55c953a9',
              ),
              (
                Panel.remove,
                'Mời ra khỏi phòng',
                'Xem lại trước khi loại thành viên',
                '30417d3d',
              ),
              (
                Panel.end,
                'Kết thúc cuộc họp',
                'Đóng phòng cho tất cả thành viên',
                '30417d3d',
              ),
            ])
              row(
                title,
                desc,
                icon: icon,
                tap: () => go(p),
                color: p == Panel.end || p == Panel.remove ? pink : ink,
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
              s.update(() => s.locked = !s.locked);
              close();
            }, icon: 'a4eead8'),
            s.locked ? 'Giữ phòng khóa' : 'Giữ phòng mở',
          ),
        );
      case Panel.rights:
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
        return (
          [
            hint(
              'Tắt tiếng tất cả',
              'Tắt micro của mọi người, trừ bạn.',
              'ac437e68',
            ),
            toggle(
              'Cho phép tự bật lại micro',
              'Thành viên có thể bật micro khi cần phát biểu',
              '7932309d',
              unmute,
              (v) => change(() => unmute = v),
            ),
            for (final p in others.where((p) => p.mediaState.micRequested))
              personRow(
                p,
                s.photos[p.participantId],
                'Micro đang bật',
                () => s.mute(p),
                glyph('f444c0e8', 16),
              ),
            if (!others.any((p) => p.mediaState.micRequested))
              label('Không có micro đang bật'),
          ],
          pair(
            primaryButton('Tắt tiếng tất cả', () {
              s.allowUnmute = unmute;
              s.mute();
              close();
            }, icon: '21454b7a'),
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
