part of 'meeting_sheet.dart';

extension _LiveRecordingPanel on _SheetState {
  _Body liveRecordingPanel() {
    final recorder = s.liveRecording;
    if (recorder == null) {
      return ([label('Chưa kết nối được với thư viện bản ghi.')], null);
    }
    final state = recorder.state;
    final recording = recorder.recording;
    final paused = recorder.paused;
    final busy = recorder.busy;
    final pending = state?.requested ?? const <String>{};
    final members = s.others.toList();
    final participants = [
      ...members.where((p) => pending.contains(p.participantId)),
      ...members.where((p) => !pending.contains(p.participantId)),
    ];
    Future<void> start() async {
      final started = await recorder.start();
      if (started && mounted && ModalRoute.of(context)?.isCurrent == true) {
        close();
      }
    }

    Widget? controls;
    if (recorder.supported && recorder.ready) {
      if (recording) {
        controls = pair(
          primaryButton(
            'Dừng và lưu bản ghi',
            busy ? null : recorder.stop,
            danger: true,
          ),
          paused ? 'Tiếp tục ghi' : 'Tạm dừng',
          paused ? recorder.resume : recorder.pause,
        );
      } else if (recorder.canRecord) {
        controls = primaryButton(
          'Bắt đầu ghi hình',
          busy ? null : start,
          icon: 'e7ce778c',
        );
      } else {
        controls = primaryButton(
          recorder.requested
              ? 'Đang chờ chủ phòng duyệt'
              : 'Xin quyền ghi hình',
          busy || recorder.requested ? null : recorder.requestPermission,
        );
      }
    }
    return (
      [
        if (busy) const LinearProgressIndicator(minHeight: 3, color: mint),
        if (recorder.error case final error?) ...[
          label(error, color: pink),
          if (!busy) action('Đồng bộ lại', recorder.sync),
        ],
        if (recorder.message case final message?)
          row(
            message,
            'Mở tab Bản ghi để xem lại.',
            icon: '4ff40aa8',
            fill: tint,
            color: mint,
          ),
        if (!recorder.supported)
          label(
            'Thiết bị này chưa hỗ trợ ghi hình. Bạn vẫn có thể xem trạng thái ghi của phòng.',
            color: muted,
          )
        else if (recording)
          row(
            paused ? 'Đã tạm dừng' : 'Đang ghi hình',
            'Dừng để lưu video MP4 vào Bản ghi.',
            icon: '10fffc05',
            color: paused ? gold : pink,
            fill: paused ? warningTint : dangerTint,
            end: RecordingTimer(recorder),
          )
        else if (recorder.canRecord)
          hint(
            'Lưu MP4 trên thiết bị này',
            'Video ưu tiên màn hình đang chia sẻ, sau đó là các camera. Âm thanh gồm tiếng trong phòng và mic của bạn khi bật.',
            '4ff40aa8',
          )
        else if (recorder.ready)
          label(
            recorder.requested
                ? 'Chủ phòng đã nhận yêu cầu của bạn.'
                : 'Bạn cần được chủ phòng cho phép trước khi ghi.',
          ),
        if (recorder.canRecord && recorder.supported)
          label(
            'Mọi người trong phòng sẽ thấy chỉ báo ghi hình. Ghi hình tự dừng khi bạn rời phòng, mất kết nối hoặc chuyển ứng dụng vào nền.',
            size: 13,
            color: muted,
          ),
        if (state != null) ...[
          for (final p in members)
            if (state.active.contains(p.participantId) ||
                state.paused.contains(p.participantId))
              row(
                p.displayName,
                state.paused.contains(p.participantId)
                    ? 'Đã tạm dừng ghi'
                    : 'Đang ghi hình',
                leading: avatar(null, p.displayName),
              ),
          if (s.isHost && participants.isNotEmpty) ...[
            label('Quyền ghi hình', bold: true, size: 16),
            for (final p in participants)
              if (pending.contains(p.participantId)) ...[
                row(
                  p.displayName,
                  'Đang xin quyền ghi hình',
                  leading: avatar(null, p.displayName),
                ),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: action(
                        'Từ chối',
                        busy
                            ? null
                            : () => recorder.setPermission(
                                p.participantId,
                                false,
                              ),
                      ),
                    ),
                    Expanded(
                      child: primaryButton(
                        'Cho phép',
                        busy
                            ? null
                            : () =>
                                  recorder.setPermission(p.participantId, true),
                      ),
                    ),
                  ],
                ),
              ] else
                toggle(
                  p.displayName,
                  'Cho phép lưu bản ghi trên thiết bị',
                  '7fdd3071',
                  state.allowed.contains(p.participantId),
                  (value) {
                    if (!busy) recorder.setPermission(p.participantId, value);
                  },
                ),
          ],
        ],
      ],
      controls == null ? null : AbsorbPointer(absorbing: busy, child: controls),
    );
  }
}
