part of 'meeting_sheet.dart';

extension _Tools on _SheetState {
  _Body tools() {
    switch (page) {
      case Panel.tools:
        return (
          [
            grid([
              for (final (p, id, color) in [
                (Panel.chat, '838cb49c', 0),
                (Panel.reactions, '6d440f0e', 1),
                (Panel.share, 'f92851e4', 2),
                (Panel.board, '98e3f4dd', 3),
                (Panel.notes, '44172921', 1),
                (Panel.files, 'e9a00dc7', 0),
                (Panel.effects, 'e0fe15ed', 4),
                (Panel.background, '15511cdd', 2),
                (Panel.stickers, '1984709a', 6),
                (Panel.record, '7fdd3071', 5),
                (Panel.info, '3694087', 2),
                (Panel.settings, '2e1030d1', 0),
              ])
                if (s.can(p))
                  (
                    p == Panel.settings ? 'Cài đặt' : p.title,
                    id,
                    color,
                    () {
                      if ((p == Panel.chat || p == Panel.files) &&
                          widget.onOpenSidePanel != null) {
                        final cb = widget.onOpenSidePanel!;
                        Navigator.of(context).pop();
                        cb(p);
                        return;
                      }
                      if (s.liveMedia != null &&
                          (p == Panel.effects ||
                              p == Panel.background ||
                              p == Panel.stickers)) {
                        final live = s.liveMedia!;
                        final nav = Navigator.of(context);
                        final hostCtx = nav.context;
                        nav.pop();
                        showCameraEffects(hostCtx, live);
                        return;
                      }
                      go(p);
                    },
                  ),
            ]),
            if (widget.onAssistant != null)
              for (final replay in [false, true])
                row(
                  replay ? 'Nghe bù' : 'Trợ lý cuộc họp',
                  replay
                      ? 'Nghe lại tối đa 10 phút trên thiết bị'
                      : 'Gọi tên, câu hỏi, cử chỉ và camera',
                  leading: Icon(
                    replay ? Icons.history_rounded : Icons.auto_awesome_rounded,
                    color: mint,
                  ),
                  tap: () {
                    close();
                    widget.onAssistant!(replay);
                  },
                ),
            if (s.game != null && widget.onOpenGame != null)
              row(
                'Mini Game',
                'Vòng quay, đua vịt và roulette',
                leading: const Icon(Icons.sports_esports_rounded, color: mint),
                tap: () {
                  close();
                  widget.onOpenGame!();
                },
              ),
            if (s.isHost) waitingRow(),
          ],
          inviteButton(secondary: true),
        );
      case Panel.reactions:
      case Panel.stickers:
        return reactions();
      case Panel.share:
        return (
          [
            row(
              'Toàn bộ màn hình',
              'Chia sẻ cả ứng dụng bạn đang mở',
              icon: '757d9308',
              tap: () => change(() => appOnly = false),
              end: !appOnly ? badge('Đã chọn') : const SizedBox.shrink(),
            ),
            row(
              s.isLiveRoom ? 'Chọn trong Android' : 'Chỉ một ứng dụng',
              s.isLiveRoom
                  ? 'Chọn một ứng dụng nếu Android hỗ trợ. Kiểm tra phạm vi trước khi đồng ý.'
                  : 'Giữ các ứng dụng khác ở chế độ riêng tư',
              icon: 'd9d47b92',
              tap: () => change(() => appOnly = true),
              end: appOnly ? badge('Đã chọn') : const SizedBox.shrink(),
            ),
            if (!s.isLiveRoom)
              toggle(
                'Chia sẻ âm thanh',
                'Phát âm thanh thiết bị trong cuộc họp',
                'd804ab58',
                audio,
                (v) => change(() => audio = v),
              ),
            hint(
              'Bảo vệ quyền riêng tư',
              s.isLiveRoom
                  ? 'Chỉ chia sẻ hình ảnh. Micro được bật và tắt riêng. Không chia sẻ âm thanh hệ thống.'
                  : 'Chỉ trình chiếu slide mẫu, không thu màn hình hoặc âm thanh.',
              '5121705',
            ),
          ],
          primaryButton(s.sharing ? 'Dừng chia sẻ' : 'Bắt đầu chia sẻ', () {
            s.shareAppOnly = appOnly;
            s.shareAudio = !s.isLiveRoom && audio;
            s.media(share: !s.sharing);
            close();
          }, icon: '8ff379e6'),
        );
      case Panel.board:
        return board();
      case Panel.notes:
        return (
          [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: box(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  label(s.title, size: 18, bold: true),
                  label(
                    '${s.startedAt.toLocal().day} tháng ${s.startedAt.toLocal().month} · ${s.startTime}',
                    size: 12,
                    color: muted,
                  ),
                  TextFormField(
                    initialValue: s.notes,
                    minLines: 4,
                    maxLines: 8,
                    onChanged: (v) => s.notes = v,
                    style: type(14, ink, FontWeight.w400),
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: 'Nhập thêm ghi chú…',
                    ),
                  ),
                ],
              ),
            ),
            label('●  Chỉ giữ trong phiên mẫu', size: 12, color: muted),
          ],
          primaryButton('Hoàn tất', close, icon: 'd2aa9561'),
        );
      case Panel.files:
        return filePanel();
      case Panel.effects:
      case Panel.background:
        return effects();
      case Panel.record:
        return liveRecordingPanel();
      case Panel.info:
        return (
          [
            Container(
              decoration: box(tint),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('MÃ PHÒNG', color: mint, size: 12),
                        label(s.code, size: 17, bold: true),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sao chép',
                    style: IconButton.styleFrom(
                      backgroundColor: surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: s.code.isEmpty ? null : copyRoomCode,
                    icon: glyph('d3ccb2d1'),
                  ),
                ],
              ),
            ),
            row(
              s.title,
              s.isLiveRoom
                  ? s.demo.label
                  : '${s.demo.label} · Bắt đầu lúc ${s.startTime}',
              icon: '52aa9404',
            ),
            row(
              s.owner?.displayName ?? 'Chưa có chủ phòng trong phiên',
              'Chủ phòng',
              icon: 'c8537c1f',
            ),
            if (s.hasAdmissionView)
              row(
                s.approval ? 'Phòng chờ đang bật' : 'Phòng chờ đang tắt',
                s.approval
                    ? 'Yêu cầu chủ phòng phê duyệt'
                    : 'Không yêu cầu phê duyệt',
                icon: '5121705',
                end: badge(s.approval ? 'Đang bật' : 'Đang tắt'),
              ),
          ],
          inviteButton(),
        );
      case Panel.invite:
        return invite();
      default:
        throw StateError('$page');
    }
  }
}
