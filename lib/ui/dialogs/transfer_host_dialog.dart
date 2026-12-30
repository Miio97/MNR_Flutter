part of '../sheets/meeting_sheet.dart';

extension _TransferOrRemove on _SheetState {
  _Body transferOrRemove() {
    final others = s.others.toList();
    final session = s.roomSession;
    final selected = targetId == null && session == null
        ? others.firstOrNull
        : others.where((p) => p.participantId == targetId).firstOrNull;
    final direct = _parents.lastOrNull == Panel.members;
    if (others.isEmpty && !direct) {
      return (
        [label('Chưa có thành viên khác.')],
        action('Quay lại', () => go(Panel.settings)),
      );
    }
    final transfer = page == Panel.transfer;
    return (
      [
        if (direct && selected != null)
          personRow(
            selected,
            s.photos[selected.participantId],
            'Thành viên đã chọn',
            null,
            const Icon(Icons.check_circle_outline, color: mint),
          )
        else if (!direct)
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
                  () => change(() => targetId = p.participantId),
                  p == selected ? badge('Đã chọn') : glyph('2f2ddc09', 16),
                );
              },
            ),
          ),
        if (targetId != null && selected == null)
          label('Thành viên đã chọn vừa rời phòng.', color: pink),
        if (transfer)
          hint(
            'Bạn vẫn ở trong cuộc họp',
            'Sau khi bàn giao, vai trò của bạn sẽ đổi thành thành viên.',
            '978f5cd4',
          )
        else if (session == null)
          toggle(
            'Chặn tham gia lại',
            'Không cho người này quay lại bằng mã phòng',
            '5121705',
            block,
            (v) => change(() => block = v),
          ),
      ],
      selected == null
          ? primaryButton('Chọn thành viên', null)
          : transfer
          ? primaryButton(
              'Chuyển quyền cho ${shortName(selected.displayName)}',
              () {
                if (session != null) {
                  runAction(
                    () => session.transferHost(selected.participantId),
                    dismiss: true,
                  );
                  return;
                }
                s.transfer(selected);
                close();
              },
              icon: '1f3f8452',
            )
          : pair(
              primaryButton(
                'Mời ${selected.displayName} rời phòng',
                () {
                  if (session != null) {
                    runAction(
                      () => session.kick(selected.participantId),
                      dismiss: true,
                    );
                    return;
                  }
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
