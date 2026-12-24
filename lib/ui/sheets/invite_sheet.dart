part of 'meeting_sheet.dart';

extension _Invite on _SheetState {
  _Body invite() {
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
          tap: () => show('Mã mẫu ${s.code} · Không sao chép vào thiết bị.'),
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
