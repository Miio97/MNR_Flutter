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
            if (s.isHost && (!s.isLiveRoom || s.waiting.isNotEmpty))
              waitingRow(),
          ],
          inviteButton(secondary: true),
        );
      case Panel.reactions:
      case Panel.stickers:
        return reactions();
      case Panel.share:
        final presenter = s.remoteScreenSharer;
        if (s.sharing) {
          return (
            [
              hint(
                'Đang chia sẻ màn hình',
                '${s.sharingAppOnly ? "Chỉ một ứng dụng" : "Toàn bộ màn hình"} · ${s.sharingAudio ? "Có âm thanh hệ thống" : "Không chia sẻ âm thanh"}',
                '757d9308',
              ),
              if (s.sharingAudio)
                action('Tắt âm thanh chia sẻ', () async {
                  await s.stopLiveScreenAudio();
                  if (mounted) {
                    show(
                      'Đã tắt âm thanh chia sẻ. Hình ảnh màn hình vẫn đang phát.',
                    );
                  }
                }, icon: 'd804ab58')
              else if (s.isLiveRoom)
                hint(
                  'Âm thanh chia sẻ đang tắt',
                  'Để bật âm thanh hệ thống, hãy dừng chia sẻ rồi bắt đầu lại để cấp quyền mới.',
                  '5121705',
                ),
            ],
            primaryButton(
              'Dừng chia sẻ',
              () {
                s.media(share: false);
                close();
              },
              icon: '8ff379e6',
              danger: true,
            ),
          );
        }
        return (
          [
            if (presenter != null)
              hint(
                '${presenter.displayName} đang chia sẻ màn hình',
                'Phòng hiện đã có người trình chiếu. Nếu tiếp tục, máy chủ có thể từ chối hoặc thay thế phiên chia sẻ hiện tại.',
                '5121705',
                warn: true,
              ),
            row(
              'Toàn bộ màn hình',
              'Chia sẻ cả ứng dụng bạn đang mở',
              icon: '757d9308',
              tap: () => change(() => appOnly = false),
              end: !appOnly ? badge('Đã chọn') : const SizedBox.shrink(),
            ),
            row(
              s.isLiveRoom ? 'Chỉ một ứng dụng' : 'Chỉ một ứng dụng',
              s.isLiveRoom
                  ? 'Chọn một ứng dụng nếu Android hỗ trợ. Kiểm tra phạm vi trước khi đồng ý.'
                  : 'Giữ các ứng dụng khác ở chế độ riêng tư',
              icon: 'd9d47b92',
              tap: () => change(() => appOnly = true),
              end: appOnly ? badge('Đã chọn') : const SizedBox.shrink(),
            ),
            toggle(
              'Chia sẻ âm thanh',
              s.isLiveRoom
                  ? 'Phát âm thanh hệ thống trong cuộc họp (Android 10+)'
                  : 'Phát âm thanh thiết bị trong cuộc họp',
              'd804ab58',
              audio,
              (v) => change(() => audio = v),
            ),
            hint(
              'Bảo vệ quyền riêng tư',
              s.isLiveRoom
                  ? 'Ứng dụng sẽ hỏi xác nhận và xin quyền hệ thống trước mỗi lần chia sẻ. Micro được điều khiển độc lập.'
                  : 'Chỉ trình chiếu slide mẫu, không thu màn hình hoặc âm thanh.',
              '5121705',
            ),
          ],
          primaryButton(
            s.liveMedia?.shareStarting == true
                ? 'Đang mở quyền chia sẻ…'
                : 'Bắt đầu chia sẻ',
            s.liveMedia?.shareStarting == true
                ? null
                : () async {
                    if (!s.isLiveRoom) {
                      s.shareAppOnly = appOnly;
                      s.shareAudio = audio;
                      s.media(share: true);
                      close();
                      return;
                    }
                    final live = s.liveMedia;
                    if (live != null && !live.isScreenShareSupported) {
                      show(
                        'Thiết bị hiện tại chưa hỗ trợ chia sẻ màn hình (hiện hỗ trợ Android).',
                      );
                      return;
                    }
                    final confirmed = await showScreenSharePermissionDialog(
                      context,
                      appOnly: appOnly,
                      shareAudio: audio,
                      activePresenterName: presenter?.displayName,
                    );
                    if (!confirmed || !mounted) return;

                    final messenger = ScaffoldMessenger.maybeOf(context);
                    final outcome = await s.startLiveShare(
                      appOnly: appOnly,
                      shareAudio: audio,
                    );
                    if (!mounted) return;
                    switch (outcome) {
                      case ScreenShareOutcome.started:
                        close();
                      case ScreenShareOutcome.startedWithoutAudio:
                        final msg =
                            live?.screenShareNotice ??
                            'Đang chia sẻ hình ảnh màn hình (không có âm thanh hệ thống).';
                        close();
                        messenger
                          ?..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(content: Text(msg)));
                      case ScreenShareOutcome.audioPermissionPermanentlyDenied:
                        if (live != null) {
                          await showPermissionSettingsDialog(
                            context,
                            deviceName: 'thu âm hệ thống',
                            onOpenSettings: live.openAppSettings,
                          );
                        }
                      case ScreenShareOutcome.audioPermissionDenied:
                      case ScreenShareOutcome.unsupportedPlatform:
                      case ScreenShareOutcome.failed:
                        show(
                          live?.error ?? 'Không thể bắt đầu chia sẻ màn hình. Vui lòng thử lại.',
                        );
                      case ScreenShareOutcome.cancelled:
                        break;
                    }
                  },
            icon: '8ff379e6',
          ),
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
        return (
          [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: box(dangerTint, 16, dangerTint),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  glyph('10fffc05', 30, pink),
                  label(
                    s.recording ? 'Đang ghi hình mẫu' : 'Sẵn sàng ghi hình',
                    color: pink,
                    bold: true,
                    size: 18,
                  ),
                  label('Chưa có bản ghi cho cuộc họp này.'),
                ],
              ),
            ),
            row(
              'Lưu vào Bản ghi',
              'Chỉ chủ phòng có thể quản lý bản ghi',
              icon: '4ff40aa8',
            ),
            hint(
              'Thông báo cho mọi người',
              'Chỉ minh họa chỉ báo ghi hình trong phòng.',
              '978f5cd4',
            ),
          ],
          primaryButton(
            s.recording ? 'Dừng ghi hình' : 'Bắt đầu ghi hình',
            () {
              s.update(() => s.recording = !s.recording);
              close();
            },
            icon: 'e7ce778c',
            danger: true,
          ),
        );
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
                    onPressed: () =>
                        show('Mã mẫu ${s.code} · Không sao chép vào thiết bị.'),
                    icon: glyph('d3ccb2d1'),
                  ),
                ],
              ),
            ),
            row(
              s.title,
              '${s.demo.label} · Bắt đầu lúc ${s.startTime}',
              icon: '52aa9404',
            ),
            row(
              s.owner?.displayName ?? 'Chưa có chủ phòng trong phiên',
              'Chủ phòng',
              icon: 'c8537c1f',
            ),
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
