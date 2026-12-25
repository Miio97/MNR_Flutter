part of 'meeting_sheet.dart';

extension _Participants on _SheetState {
  _Body members() {
    final query = search.text.trim().toLowerCase();
    final people = [
      s.self,
      ...s.others,
    ].where((p) => p.displayName.toLowerCase().contains(query));
    return (
      [
        TextField(
          controller: search,
          onChanged: (_) => change(() {}),
          decoration: InputDecoration(
            hintText: 'Tìm theo tên thành viên',
            prefixIcon: Center(widthFactor: 1, child: glyph('eb273da0', 16)),
          ),
        ),
        if (s.isHost && query.isEmpty && (!s.isLiveRoom || s.waiting.isNotEmpty))
          waitingRow(),
        if (people.isEmpty) label('Không tìm thấy thành viên', color: muted),
        SizedBox(
          height: people.isEmpty ? 0 : (people.length.clamp(1, 4) * 72.0),
          child: ListView.separated(
            primary: false,
            itemCount: people.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final p = people.elementAt(i);
              final desc = [
                if (p.isHost)
                  'Chủ phòng'
                else if (p == s.speaker && p.mediaState.micRequested)
                  'Đang phát biểu'
                else if (!p.mediaState.micRequested)
                  'Đã tắt micro'
                else
                  'Thành viên',
                if (p == s.self) 'Bạn',
              ].join(' · ');
              return personRow(
                p,
                s.photos[p.participantId],
                desc,
                () {
                  s.select(p);
                  close();
                },
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    if (s.isLiveRoom &&
                        s.isHost &&
                        p.participantId != s.selfId)
                      Tooltip(
                        message: p.stickersAllowed
                            ? 'Cho phép nhãn dán: Bật'
                            : 'Cho phép nhãn dán: Tắt',
                        child: SizedBox(
                          height: 28,
                          child: Switch(
                            key: ValueKey('sticker-switch-${p.participantId}'),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            value: p.stickersAllowed,
                            onChanged: (v) =>
                                s.liveMedia?.setStickers(p.participantId, v),
                          ),
                        ),
                      ),
                    if (p.isHost) glyph('c8537c1f', 16),
                    glyph(
                      p.mediaState.micRequested ? 'f444c0e8' : '56894fd6',
                      16,
                    ),
                    Icon(
                      p.mediaState.cameraRequested
                          ? Icons.videocam_outlined
                          : Icons.videocam_off_outlined,
                      size: 16,
                      color: p.mediaState.cameraRequested ? mint : muted,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
      inviteButton(),
    );
  }
}
