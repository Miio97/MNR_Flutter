part of '../sheets/meeting_sheet.dart';

extension _TransferOrRemove on _SheetState {
  _Body transferOrRemove() {
    final others = s.others.toList();
    final selected = target ?? others.firstOrNull;
    if (selected == null) {
      return (
        [label('Chưa có thành viên khác.')],
        action('Quay lại', () => go(Panel.settings)),
      );
    }
    final transfer = page == Panel.transfer;
    return (
      [
        SizedBox(
          height: others.length.clamp(1, 3) * 72.0,
          child: ListView.separated(
            primary: false,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemCount: others.length,
            itemBuilder: (_, i) {
              final p = others[i];
              return personRow(
                p,
                s.photos[p.participantId],
                'Đang trong cuộc họp',
                () => change(() => target = p),
                p == selected ? badge('Đã chọn') : glyph('2f2ddc09', 16),
              );
            },
          ),
        ),
        if (transfer)
          hint(
            'Bạn vẫn ở trong cuộc họp',
            'Sau khi bàn giao, vai trò của bạn sẽ đổi thành thành viên.',
            '978f5cd4',
          )
        else
          toggle(
            'Chặn tham gia lại',
            'Không cho người này quay lại bằng mã phòng',
            '5121705',
            block,
            (v) => change(() => block = v),
          ),
      ],
      transfer
          ? primaryButton(
              'Chuyển quyền cho ${shortName(selected.displayName)}',
              () {
                s.transfer(selected);
                close();
              },
              icon: '1f3f8452',
            )
          : pair(
              primaryButton(
                'Mời ${selected.displayName} rời phòng',
                () {
                  s.remove(selected, block: block);
                  close();
                },
                icon: '9fc0aef',
                danger: true,
              ),
              'Hủy',
            ),
    );
  }
}
