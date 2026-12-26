part of 'meeting_sheet.dart';

extension _Invite on _SheetState {
  void sendInvites() {
    final emails = RoomController.normalizeEmails(
      search.text.split(RegExp(r'[,;\s]+')),
    );
    final error = RoomController.validateInviteEmails(emails);
    if (emails.isEmpty || error != null) {
      show(error ?? 'Nhập ít nhất một địa chỉ email.', error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    runAction(() async {
      final result = await s.invite(emails);
      if (!mounted) return;
      search.clear();
      show('Đã gửi ${result.sent} lời mời · Bỏ qua ${result.skipped}.');
    });
  }

  _Body invite() {
    if (!s.isHost) return ([label('Chỉ dành cho chủ phòng')], null);
    if (s.isLiveRoom) {
      return (
        [
          TextField(
            controller: search,
            readOnly: busy,
            onChanged: (_) => change(() => notice = null),
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'Nhập địa chỉ email',
              prefixIcon: Center(widthFactor: 1, child: glyph('4909fd2e')),
            ),
          ),
          label(
            'Lời mời sẽ xuất hiện trong ứng dụng. Dùng dấu phẩy, chấm phẩy hoặc khoảng trắng để phân cách các email.',
            size: 13,
            color: muted,
          ),
          row(
            'Mã phòng',
            s.code,
            icon: '9ab7a360',
            end: badge('Sao chép'),
            tap: s.code.isEmpty ? null : copyRoomCode,
          ),
        ],
        primaryButton(
          'Gửi lời mời',
          search.text.trim().isEmpty ? null : sendInvites,
          icon: '8dd23d1a',
        ),
      );
    }
    return (
      [
        TextField(
          controller: search,
          onChanged: (_) => change(() {}),
          decoration: InputDecoration(
            hintText: 'Nhập địa chỉ email mẫu',
            prefixIcon: Center(widthFactor: 1, child: glyph('4909fd2e')),
          ),
        ),
        label('GỢI Ý', size: 12, color: muted),
        for (final (i, email) in const [
          'a@example.invalid',
          'b@example.invalid',
        ].indexed)
          row(
            email,
            '',
            leading: avatar(null, email),
            end: invited.contains(i) ? badge('Đã chọn') : glyph('2f2ddc09'),
            tap: () => change(() {
              if (!invited.remove(i)) invited.add(i);
            }),
          ),
        row(
          'Liên kết tham gia',
          'Mã phòng · ${s.code}',
          icon: '9ab7a360',
          end: badge('Sao chép'),
          tap: copyRoomCode,
        ),
      ],
      primaryButton(
        'Gửi lời mời',
        invited.isEmpty && search.text.trim().isEmpty
            ? null
            : () => show('Lời mời minh họa · Không gửi email.'),
        icon: '8dd23d1a',
      ),
    );
  }
}
