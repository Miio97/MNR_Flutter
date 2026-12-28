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
        if (s.isHost && query.isEmpty) waitingRow(),
        if (people.isEmpty) label('Không tìm thấy thành viên', color: muted),
        SizedBox(
          height: people.isEmpty ? 0 : (people.length.clamp(1, 4) * 72.0),
          child: ListView.separated(
            primary: false,
            itemCount: people.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final p = people.elementAt(i);
              final id = p.participantId;
              final raised = s.interactions?.raised(id) == true;
              final camera =
                  p.mediaState.cameraRequested || p.mediaState.videoPublishing;
              final screen =
                  p.mediaState.shareRequested || p.mediaState.sharePublishing;
              final manage = s.isLiveRoom && s.isHost && id != s.selfId;
              final cameraIcon = Icon(
                camera ? Icons.videocam_outlined : Icons.videocam_off_outlined,
                size: 16,
                color: camera ? mint : muted,
              );
              final desc = [
                if (raised) '✋ Giơ tay',
                if (p.isHost)
                  'Chủ phòng'
                else if (s.speaking(p))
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
                    if (p.isHost) glyph('c8537c1f', 16),
                    glyph(
                      p.mediaState.micRequested ? 'f444c0e8' : '56894fd6',
                      16,
                    ),
                    if (manage && (raised || camera || screen))
                      PopupMenuButton<String>(
                        key: ValueKey('manage-$id'),
                        tooltip: 'Quản lý ${p.displayName}',
                        enabled: !busy,
                        padding: EdgeInsets.zero,
                        onSelected: (action) => runAction(
                          () => switch (action) {
                            'hand' => s.interactions!.lower(id),
                            'video' => s.roomSession!.stopCamera(id),
                            _ => s.roomSession!.stopScreen(id),
                          },
                        ),
                        itemBuilder: (_) => [
                          if (raised)
                            const PopupMenuItem(
                              value: 'hand',
                              child: Text('Hạ tay'),
                            ),
                          if (camera)
                            const PopupMenuItem(
                              value: 'video',
                              child: Text('Tắt camera'),
                            ),
                          if (screen)
                            const PopupMenuItem(
                              value: 'screen',
                              child: Text('Dừng chia sẻ màn hình'),
                            ),
                        ],
                        child: SizedBox(
                          height: 42,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              cameraIcon,
                              const Icon(Icons.more_vert, size: 20),
                            ],
                          ),
                        ),
                      )
                    else
                      cameraIcon,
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
