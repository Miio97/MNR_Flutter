part of 'meeting_sheet.dart';

enum _MemberAction {
  mute,
  video,
  askMic,
  askCamera,
  hand,
  screen,
  stickers,
  recording,
  transfer,
  remove,
}

extension _Participants on _SheetState {
  void _manage(Participant original, _MemberAction action, bool canRecord) {
    if (!mounted || busy || !s.isHost) return;
    final id = original.participantId;
    final p = s.others
        .where((member) => member.participantId == id)
        .firstOrNull;
    if (p == null) {
      show('Thành viên đã rời phòng.', error: true);
      return;
    }
    final session = s.roomSession;
    switch (action) {
      case _MemberAction.askMic:
      case _MemberAction.askCamera:
        if (!s.can(Panel.chat)) return;
        final device = action == _MemberAction.askMic ? 'micro' : 'camera';
        close();
        widget.onRequestDevice?.call(
          '@${p.displayName}, bạn vui lòng bật $device nếu đồng ý nhé.',
        );
      case _MemberAction.mute:
        if (session == null) return s.mute(p);
        runAction(() => session.mute(id));
      case _MemberAction.video:
        if (session == null) return s.managePreviewMember(p, stopVideo: true);
        runAction(() => session.stopCamera(id));
      case _MemberAction.hand:
        final interactions = s.interactions;
        if (interactions != null) runAction(() => interactions.lower(id));
      case _MemberAction.screen:
        if (session != null) runAction(() => session.stopScreen(id));
      case _MemberAction.stickers:
        final allow = !original.stickersAllowed;
        if (allow == p.stickersAllowed) return;
        if (session == null) return s.managePreviewMember(p, stickers: allow);
        setStickers(p, allow);
      case _MemberAction.recording:
        final recorder = s.liveRecording;
        if (recorder == null ||
            recorder.busy ||
            recorder.state?.allowed.contains(id) != canRecord) {
          return;
        }
        runAction(() async {
          if (!await recorder.setPermission(id, !canRecord)) {
            show(
              recorder.error ?? 'Không thể đổi quyền ghi hình.',
              error: true,
            );
          }
        });
      case _MemberAction.transfer:
        go(Panel.transfer, memberId: id);
      case _MemberAction.remove:
        go(Panel.remove, memberId: id);
    }
  }

  PopupMenuItem<_MemberAction> _option(
    _MemberAction action,
    IconData icon,
    String title,
  ) {
    final color = action == _MemberAction.remove ? pink : ink;
    return PopupMenuItem(
      value: action,
      child: Row(
        spacing: 12,
        children: [
          Icon(icon, size: 20, color: color),
          Expanded(child: Text(title, style: type(14, color))),
        ],
      ),
    );
  }

  _Body members() {
    final query = searchText(search.text);
    final people = [s.self, ...s.others]
        .where(
          (p) => query.isEmpty || searchText(p.displayName).contains(query),
        )
        .toList();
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
        if (s.isHost && query.isEmpty) ...[
          waitingRow(),
          if (s.activeMics.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: busy ? null : () => go(Panel.mute),
                icon: const Icon(Icons.mic_off_outlined, size: 18),
                label: const Text('Tắt micro tất cả'),
              ),
            ),
        ],
        if (people.isEmpty) label('Không tìm thấy thành viên', color: muted),
        SizedBox(
          height: people.isEmpty ? 0 : (people.length.clamp(1, 4) * 72.0),
          child: ListView.separated(
            primary: false,
            itemCount: people.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final p = people[i];
              final mic =
                  p.mediaState.micRequested || p.mediaState.audioPublishing;
              final request =
                  widget.onRequestDevice != null && s.can(Panel.chat);
              final id = p.participantId;
              final raised = s.interactions?.raised(id) == true;
              final camera =
                  p.mediaState.cameraRequested || p.mediaState.videoPublishing;
              final screen =
                  p.mediaState.shareRequested || p.mediaState.sharePublishing;
              final manage = s.isHost && id != s.selfId;
              final recorder = s.liveRecording;
              final canRecord = recorder?.state?.allowed.contains(id) == true;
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
                    cameraIcon,
                    if (manage)
                      PopupMenuButton<_MemberAction>(
                        key: ValueKey('manage-$id'),
                        tooltip: 'Quản lý ${p.displayName}',
                        enabled: !busy,
                        padding: EdgeInsets.zero,
                        onSelected: (action) => _manage(p, action, canRecord),
                        itemBuilder: (_) => [
                          if (mic)
                            _option(
                              _MemberAction.mute,
                              Icons.mic_off_outlined,
                              'Tắt micro',
                            )
                          else if (request)
                            _option(
                              _MemberAction.askMic,
                              Icons.mic_outlined,
                              'Đề nghị bật micro qua chat chung',
                            ),
                          if (camera)
                            _option(
                              _MemberAction.video,
                              Icons.videocam_off_outlined,
                              'Tắt camera',
                            )
                          else if (request)
                            _option(
                              _MemberAction.askCamera,
                              Icons.videocam_outlined,
                              'Đề nghị bật camera qua chat chung',
                            ),
                          if (raised)
                            _option(
                              _MemberAction.hand,
                              Icons.back_hand_outlined,
                              'Hạ tay',
                            ),
                          if (screen && s.isLiveRoom)
                            _option(
                              _MemberAction.screen,
                              Icons.stop_screen_share_outlined,
                              'Dừng chia sẻ màn hình',
                            ),
                          _option(
                            _MemberAction.stickers,
                            Icons.emoji_emotions_outlined,
                            p.stickersAllowed
                                ? 'Thu hồi quyền nhãn dán'
                                : 'Cho phép dùng nhãn dán',
                          ),
                          if (recorder != null &&
                              recorder.ready &&
                              !recorder.busy)
                            _option(
                              _MemberAction.recording,
                              Icons.radio_button_checked,
                              canRecord
                                  ? 'Thu hồi quyền ghi hình'
                                  : 'Cho phép ghi hình',
                            ),
                          const PopupMenuDivider(),
                          _option(
                            _MemberAction.transfer,
                            Icons.manage_accounts_outlined,
                            'Chuyển chủ phòng',
                          ),
                          _option(
                            _MemberAction.remove,
                            Icons.person_remove_outlined,
                            'Mời ra khỏi phòng',
                          ),
                        ],
                        child: const SizedBox(
                          width: 36,
                          height: 44,
                          child: Icon(Icons.more_vert, size: 20),
                        ),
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
