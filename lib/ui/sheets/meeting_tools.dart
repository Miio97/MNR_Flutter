part of 'meeting_sheet.dart';

extension _Tools on _SheetState {
  _Body tools() {
    switch (page) {
      case Panel.tools:
        final recorder = s.liveRecording;
        final recording = recorder != null && recorder.recording;
        return (
          [
            grid(
              [
                if (s.can(Panel.reactions)) ...[
                  (
                    s.hand ? 'Hạ tay' : 'Giơ tay',
                    '39c0aa80',
                    0,
                    () {
                      s.toggleHand();
                      close();
                    },
                  ),
                  ('Biểu cảm', '6d440f0e', 1, () => go(Panel.reactions)),
                ],
                if (s.can(Panel.share))
                  (
                    s.sharing ? 'Dừng chia sẻ' : 'Chia sẻ',
                    'f92851e4',
                    s.sharing ? 5 : 2,
                    () {
                      if (s.sharing) {
                        s.media(share: false);
                        close();
                      } else {
                        go(Panel.share);
                      }
                    },
                  ),
                if (s.can(Panel.board))
                  (
                    'Bảng trắng',
                    '98e3f4dd',
                    3,
                    () {
                      final draw = widget.onDraw;
                      if (draw == null) return go(Panel.board);
                      close();
                      draw(false);
                    },
                  ),
                if (s.can(Panel.files))
                  (
                    'Tệp',
                    'e9a00dc7',
                    0,
                    () {
                      final open = widget.onOpenSidePanel;
                      if (open == null) return go(Panel.files);
                      close();
                      open(Panel.files);
                    },
                  ),
                if (s.can(Panel.record))
                  (
                    recording
                        ? (recorder.paused ? 'Tạm dừng' : 'Đang ghi')
                        : 'Ghi hình',
                    '7fdd3071',
                    5,
                    () => go(Panel.record),
                  ),
              ],
              selected: s.hand ? 'Hạ tay' : null,
              quick: true,
              iconOverrides: {
                if (recording) '7fdd3071': RecordingTimer(recorder),
                if (s.sharing)
                  'f92851e4': const Icon(
                    Icons.stop_screen_share_outlined,
                    color: pink,
                  ),
              },
            ),
            if (s.sharing && s.sharingAudio)
              row(
                'Âm thanh chia sẻ',
                'Đang phát âm thanh hệ thống',
                icon: 'd804ab58',
                tap: () => go(Panel.share),
              ),
            if (s.liveMedia != null &&
                (s.sharing || s.hasRemoteScreen) &&
                widget.onDraw != null)
              row(
                'Chú thích màn hình',
                'Vẽ trên nội dung đang chia sẻ',
                leading: const Icon(Icons.draw_outlined, color: mint),
                tap: () {
                  close();
                  widget.onDraw!(true);
                },
              ),
            if (s.can(Panel.effects))
              row(
                'Camera và hiệu ứng',
                'Hình nền, bộ lọc, nhãn dán',
                leading: const Icon(Icons.auto_awesome_outlined, color: mint),
                tap: () {
                  final live = s.liveMedia;
                  if (live == null) return go(Panel.effects);
                  final nav = Navigator.of(context);
                  nav.pop();
                  showCameraEffects(nav.context, live);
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
            if (s.can(Panel.settings))
              row(
                'Cài đặt',
                '',
                leading: const Icon(Icons.settings_outlined, color: mint),
                tap: () => go(Panel.settings),
              ),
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
        return (
          [
            hint(
              'Vẽ cùng nhau',
              'Dùng bút, hình, chữ và ảnh trên bảng chung.',
              '98e3f4dd',
            ),
          ],
          primaryButton('Mở bảng', () => widget.onDraw?.call(false)),
        );
      case Panel.network:
        return ([NetworkStatsOverlay(s.liveMedia?.monitor?.linkStats)], null);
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
