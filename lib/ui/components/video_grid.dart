import 'dart:math' as math;

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../../controller/mock_meeting_controller.dart';
import '../../controller/board_controller.dart';
import '../overlays/whiteboard_overlay.dart';
import '../sheets/screen_scan_sheet.dart';
import 'meeting_widgets.dart';
import '../../model/room.dart';
import '../../model/participant.dart';
import 'video_tile.dart';
import 'recording_stage.dart';

class _ZoomPresentation extends StatefulWidget {
  const _ZoomPresentation({super.key, required this.child});
  final Widget child;
  @override
  State<_ZoomPresentation> createState() => _ZoomPresentationState();
}

class _ZoomPresentationState extends State<_ZoomPresentation> {
  final transform = TransformationController();

  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onDoubleTapDown: (tap) {
      final p = tap.localPosition;
      transform.value = transform.value.getMaxScaleOnAxis() > 1.01
          ? Matrix4.identity()
          : (Matrix4.identity()
              ..setEntry(0, 0, 2)
              ..setEntry(1, 1, 2)
              ..setEntry(0, 3, -p.dx)
              ..setEntry(1, 3, -p.dy));
    },
    child: InteractiveViewer(
      transformationController: transform,
      minScale: 1,
      maxScale: 4,
      child: widget.child,
    ),
  );
}

class VideoGrid extends StatelessWidget {
  VideoGrid(
    this.s,
    this.open, {
    super.key,
    required this.wide,
    this.annotations,
    this.onAnnotate,
    this.allowSelection = true,
  });
  final BoardController? annotations;
  final VoidCallback? onAnnotate;
  final MockMeetingController s;
  final ValueChanged<Panel> open;
  final bool wide;
  final bool allowSelection;
  final Set<String> _renderedTileIds = <String>{};

  Widget? _liveVideoFor(Participant p, {required bool mine}) {
    final live = s.liveMedia;
    if (live == null) return null;
    if (mine) {
      if (!live.cameraEnabled) return null;
      final view = live.camera.view;
      if (view != null) {
        return RTCVideoView(
          view,
          mirror: live.camera.isFrontCamera,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
        );
      }
      return ColoredBox(
        key: const ValueKey('self-live-camera-active'),
        color: Colors.black87,
        child: Center(
          child: Icon(Icons.videocam_rounded, color: videoMint, size: 36),
        ),
      );
    }
    if (!live.hasRemoteVideo(p.participantId)) return null;
    final renderer = live.rendererFor(p.participantId);
    if (renderer != null) {
      return RTCVideoView(
        renderer,
        key: ValueKey('remote-rtc-${p.participantId}'),
        objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
      );
    }
    return ColoredBox(
      key: ValueKey('remote-video-${p.participantId}'),
      color: Colors.black87,
      child: Center(
        child: Icon(Icons.videocam_rounded, color: videoMint, size: 36),
      ),
    );
  }

  Widget tile(
    Participant p, {
    bool small = false,
    double radius = 20,
    String? caption,
  }) {
    _renderedTileIds.add(p.participantId);
    final mine = p.participantId == s.selfId;
    return VideoTile(
      p,
      photo: s.photos[p.participantId],
      active: s.isLiveRoom
          ? s.speaking(p) || s.focused == p.participantId
          : p == s.speaker,
      onTap: allowSelection ? () => s.select(p) : null,
      radius: radius,
      caption: s.interactions?.raised(p.participantId) == true
          ? '✋ ${caption ?? p.displayName}'
          : caption,
      small: small,
      effect: mine ? s.effect : 0,
      strength: s.intensity,
      background: mine ? s.background : 0,
      liveVideo: _liveVideoFor(p, mine: mine),
    );
  }

  Widget tag(String icon, String text) => Positioned(
    left: 12,
    top: 12,
    child: Container(
      decoration: box(const Color(0xe30a1716), 10, const Color(0x40a7f3d0)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        spacing: 6,
        children: [
          glyph(icon, 13, videoMint),
          Text(text, style: type(10, videoMint)),
        ],
      ),
    ),
  );
  Widget team() {
    final speaker = s.speaker;
    final rest = [
      if (speaker != s.self) s.self,
      ...s.others.where((p) => p != speaker),
    ];
    final speakerTile = Stack(
      fit: StackFit.expand,
      children: [
        tile(speaker, radius: 25),
        if (s.speaking(speaker)) tag('4899744', 'Đang nói'),
        if (!wide && rest.isNotEmpty)
          Positioned(
            right: 14,
            top: 12,
            child: SizedBox(
              width: 108,
              height: 144,
              child: tile(
                rest.first,
                small: true,
                caption: rest.first == s.self ? 'Bạn' : null,
              ),
            ),
          ),
      ],
    );
    if (wide && rest.isNotEmpty) {
      return Row(
        spacing: 8,
        children: [
          Expanded(flex: 73, child: speakerTile),
          Expanded(
            flex: 27,
            child: Column(
              spacing: 8,
              children: [
                Expanded(
                  child: Row(
                    spacing: 8,
                    children: [
                      for (final p in rest.take(2))
                        Expanded(
                          child: tile(
                            p,
                            small: true,
                            radius: 16,
                            caption: p == s.self ? 'Bạn' : null,
                          ),
                        ),
                    ],
                  ),
                ),
                if (s.can(Panel.chat))
                  SizedBox(
                    width: double.infinity,
                    child: action(
                      'Trò chuyện',
                      () => open(Panel.chat),
                      icon: '8ddebb7c',
                      size: 12,
                    ),
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      );
    }
    final faces = rest.skip(1).take(3).toList();
    return Column(
      spacing: 8,
      children: [
        Expanded(child: speakerTile),
        Container(
          decoration: box(),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            spacing: 10,
            children: [
              if (faces.isNotEmpty)
                SizedBox(
                  width: 76,
                  height: 30,
                  child: Stack(
                    children: [
                      for (int i = 0; i < faces.length; i++)
                        Positioned(
                          left: i * 23,
                          child: avatar(
                            s.photos[faces[i].participantId],
                            faces[i].displayName,
                            size: 30,
                          ),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(
                      'Đồng đội trong phòng',
                      size: 12,
                      bold: true,
                      lines: 1,
                    ),
                    label(
                      '${s.members.where((p) => p.mediaState.micRequested).length} micrô đang bật',
                      size: 10,
                      color: muted,
                      lines: 1,
                    ),
                  ],
                ),
              ),
              if (s.can(Panel.chat))
                IconButton(
                  tooltip: 'Trò chuyện',
                  onPressed: () => open(Panel.chat),
                  icon: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: box(tint, 12, tint),
                    child: glyph('4ba2177a', 18, mint),
                  ),
                  padding: EdgeInsets.zero,
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<Participant> get _socialOrder {
    final primary = s.speaker;
    return [primary, ...s.members.where((p) => p != primary)];
  }

  Widget social(BuildContext context) {
    final compact = wide && MediaQuery.sizeOf(context).height < 390;
    final list = _socialOrder;
    final cols = compact && list.length > 6
        ? (list.length / 2).ceil().clamp(4, 6)
        : wide
        ? (list.length <= 4
              ? 2
              : list.length <= 9
              ? 3
              : 4)
        : (list.length <= 6 ? 2 : 3);
    final rows = (list.length / cols).ceil();
    return Column(
      spacing: 8,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (_, c) {
              final h = math.max(58.0, (c.maxHeight - (rows - 1) * 8) / rows);
              return GridView.builder(
                padding: EdgeInsets.zero,
                itemCount: list.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: h,
                ),
                itemBuilder: (_, i) =>
                    tile(list[i], small: cols > 2, radius: cols > 2 ? 14 : 20),
              );
            },
          ),
        ),
        if (!compact && s.can(Panel.reactions))
          Row(
            spacing: 7,
            children: [
              for (final e in ['👏', '💚', '🎉']) action(e, () => s.react(e)),
              Expanded(
                child: action(
                  'Biểu cảm',
                  () => open(Panel.reactions),
                  icon: '4d7e8886',
                  size: 12,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget slide(bool talk) {
    final share = s.sharing;
    final remote = s.liveMedia?.remoteScreen;
    if (remote != null) {
      final presenterName = s.remoteScreenSharer?.displayName ?? 'Thành viên';
      return ClipRRect(
        key: presentationKey,
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.black,
              child: _ZoomPresentation(
                key: ValueKey(s.liveMedia?.remoteScreenPublicationId ?? remote),
                child: AnnotatedPresentation(remote, annotations),
              ),
            ),
            if (annotations != null)
              Positioned(
                right: 8,
                bottom: 8,
                child: IconButton.filled(
                  tooltip: 'Chú thích màn hình',
                  onPressed: onAnnotate,
                  icon: const Icon(Icons.draw_outlined),
                ),
              ),
            Positioned(
              left: 12,
              top: 12,
              right: 62,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Container(
                    decoration: box(
                      const Color(0xe30a1716),
                      10,
                      const Color(0x40a7f3d0),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        Icon(
                          Icons.present_to_all_rounded,
                          size: 14,
                          color: videoMint,
                        ),
                        Flexible(
                          child: Text(
                            '$presenterName đang chia sẻ',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(11, videoMint),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (s.hasRemoteScreenAudio)
                    Container(
                      decoration: box(
                        const Color(0xe30a1716),
                        10,
                        const Color(0x40a7f3d0),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 5,
                        children: [
                          Icon(
                            Icons.volume_up_rounded,
                            size: 14,
                            color: videoMint,
                          ),
                          Text('Có âm thanh', style: type(11, videoMint)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (s.liveMedia case final media?)
              Positioned(right: 8, top: 8, child: ScanButton(media)),
          ],
        ),
      );
    }
    if (share && s.liveMedia != null) {
      final scopeLabel = s.sharingAppOnly
          ? 'Chỉ một ứng dụng'
          : 'Toàn bộ màn hình';
      final audioLabel = s.sharingAudio
          ? 'Có âm thanh hệ thống'
          : 'Không âm thanh';
      final notice = s.liveMedia?.screenShareNotice;
      return Container(
        key: presentationKey,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff0d2b26), Color(0xff143d35)],
          ),
          border: Border.all(color: const Color(0x40a7f3d0)),
        ),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: const Color(0x26a7f3d0),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.present_to_all_rounded,
                    color: videoMint,
                    size: 28,
                  ),
                ),
                Text(
                  'Bạn đang chia sẻ màn hình',
                  textAlign: TextAlign.center,
                  style: type(16, surface, FontWeight.w700),
                ),
                ScanButton(s.liveMedia!),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: box(
                        const Color(0x26a7f3d0),
                        10,
                        const Color(0x40a7f3d0),
                      ),
                      child: Text(scopeLabel, style: type(11, videoMint)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: box(
                        const Color(0x26a7f3d0),
                        10,
                        const Color(0x40a7f3d0),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 5,
                        children: [
                          Icon(
                            s.sharingAudio
                                ? Icons.volume_up_rounded
                                : Icons.volume_off_rounded,
                            size: 13,
                            color: videoMint,
                          ),
                          Text(audioLabel, style: type(11, videoMint)),
                        ],
                      ),
                    ),
                  ],
                ),
                if (notice != null && notice.isNotEmpty)
                  Text(
                    notice,
                    textAlign: TextAlign.center,
                    style: type(11, const Color(0xffd4efe5), FontWeight.w400),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xffb5ded3)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xffe0f7ee),
            talk ? const Color(0xfff6fffa) : const Color(0xffedf5ff),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -76,
            top: talk ? 53 : 111,
            child: Container(
              width: 220,
              height: 220,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0x442fc78f), Colors.transparent],
                ),
              ),
            ),
          ),
          if (talk)
            for (int i = 0; i < 4; i++)
              Positioned(
                right: -4 - i * 13,
                top: 70 - i * 9,
                child: Container(
                  width: 94 + i * 27,
                  height: 94 + i * 27,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0x44007858)),
                  ),
                ),
              ),
          Positioned.fill(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 11,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      glyph('75e1aeec', 16, mint),
                      Expanded(
                        child: Text(
                          share
                              ? 'BẠN ĐANG CHIA SẺ · MÔ PHỎNG'
                              : talk
                              ? 'HỘI THẢO TRỰC TUYẾN'
                              : 'THẦY QUANG ĐANG CHIA SẺ',
                          style: type(10, mint),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 1, color: Color(0x33007858)),
                  Text(
                    talk
                        ? 'Làm việc từ xa,\ngần nhau hơn.'
                        : 'Từ ý tưởng đến\nnguyên mẫu',
                    style: type(
                      talk ? 28 : 26,
                      ink,
                      FontWeight.w700,
                    ).copyWith(height: 1.18),
                  ),
                  label(
                    talk
                        ? 'Thực hành cộng tác trong các nhóm phân tán.'
                        : 'Bài 03  ·  Quy trình thiết kế',
                    color: muted,
                    size: 12,
                  ),
                  if (talk)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: box(surface, 10, line),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            glyph('5ce7aa92', 13),
                            Flexible(
                              child: label(
                                'Phiên 01  ·  ${s.speaker.displayName}',
                                size: 10,
                                color: mint,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Row(
                      spacing: 8,
                      children: [
                        for (int i = 0; i < 3; i++)
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: box(
                                i == 1 ? const Color(0xffbcefdc) : surface,
                                10,
                                Colors.transparent,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  label(
                                    '0${i + 1}',
                                    color: mint,
                                    size: 11,
                                    bold: true,
                                  ),
                                  label(
                                    ['Khảo sát', 'Ý tưởng', 'Thử nghiệm'][i],
                                    size: 10,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget stage(bool talk) {
    final count = s.members.length;
    final presenters = s.members.where((p) => p != s.speaker);
    final detail = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (s.sharing) ...[
          label(
            s.isLiveRoom
                ? '${s.sharingAppOnly ? "Chỉ một ứng dụng" : "Toàn màn hình"} · ${s.sharingAudio ? "Có âm thanh hệ thống" : "Không âm thanh"}'
                : '${s.shareAppOnly ? "Một ứng dụng" : "Toàn màn hình"} · ${s.shareAudio ? "Có âm thanh mẫu" : "Không âm thanh"}',
            size: 12,
            color: muted,
          ),
          SizedBox(height: 124, child: tile(s.self)),
          if (annotations != null && onAnnotate != null)
            action('Chú thích màn hình', onAnnotate!, icon: '98e3f4dd'),
          if (s.sharingAudio && s.isLiveRoom)
            action(
              'Tắt âm thanh chia sẻ',
              () => s.stopLiveScreenAudio(),
              icon: 'd804ab58',
            ),
          action(
            'Dừng chia sẻ',
            () => s.media(share: false),
            fill: pink,
            color: surface,
          ),
        ] else if (talk) ...[
          label('Diễn giả', size: 13, bold: true),
          SizedBox(
            height: 122,
            child: Row(
              spacing: 8,
              children: [
                Expanded(child: tile(s.speaker, radius: 16)),
                for (final p in presenters.take(1))
                  Expanded(child: tile(p, radius: 16)),
              ],
            ),
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: action(
                  '$count người',
                  () => open(Panel.members),
                  icon: '16e18d1c',
                  size: 12,
                ),
              ),
              if (s.can(Panel.chat))
                Expanded(
                  child: action(
                    'Hỏi đáp   5',
                    () => open(Panel.chat),
                    icon: '8ddebb7c',
                    size: 12,
                  ),
                ),
            ],
          ),
          label(
            'Hỏi đáp với diễn giả trong phiên trực tiếp.',
            size: 11,
            color: muted,
          ),
        ] else ...[
          SizedBox(
            height: 129,
            child: Row(
              spacing: 16,
              children: [
                Expanded(flex: 44, child: tile(s.speaker)),
                Expanded(
                  flex: 56,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: label('Tương tác lớp học', size: 12, bold: true),
                      ),
                      action(
                        s.hand ? 'Hạ tay' : 'Giơ tay',
                        s.toggleHand,
                        icon: 'f293e5e1',
                        size: 12,
                      ),
                      action(
                        'Bảng trắng',
                        () => open(Panel.board),
                        icon: '42400fd7',
                        size: 12,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (presenters.isNotEmpty)
            SizedBox(
              height: 96,
              child: Row(
                spacing: 8,
                children: [
                  for (final p in presenters.take(3))
                    Expanded(child: tile(p, small: true, radius: 14)),
                ],
              ),
            ),
          Row(
            spacing: 8,
            children: [
              glyph('ced926e6', 15),
              Expanded(
                child: label(
                  'Học viên  ·  $count người đang tham gia',
                  size: 11,
                  color: muted,
                ),
              ),
            ],
          ),
        ],
      ],
    );
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Expanded(flex: 6, child: slide(talk)),
          Expanded(flex: 4, child: SingleChildScrollView(child: detail)),
        ],
      );
    }
    return LayoutBuilder(
      builder: (_, c) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            SizedBox(
              height: math.max(230, c.maxHeight - (talk ? 256 : 286)),
              child: slide(talk),
            ),
            detail,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _renderedTileIds.clear();
    final Widget layout;
    if (s.sharing || s.liveMedia?.remoteScreen != null) {
      layout = stage(false);
    } else {
      layout = switch (s.demo.type) {
        RoomType.social => social(context),
        RoomType.personal => Stack(
          fit: StackFit.expand,
          children: [
            Flex(
              direction: wide ? Axis.horizontal : Axis.vertical,
              spacing: 8,
              children: [
                for (final p in s.members.take(2))
                  Expanded(
                    child: tile(
                      p,
                      radius: 25,
                      caption: p == s.self ? '${p.displayName} (Bạn)' : null,
                    ),
                  ),
              ],
            ),
            tag('957ec7e8', 'Cuộc gọi riêng'),
          ],
        ),
        RoomType.classroom => stage(false),
        RoomType.webinar => stage(true),
        _ => team(),
      };
    }

    final live = s.liveMedia;
    if (live == null) return layout;

    // Đối với các ô thành viên được dựng thông qua LayoutBuilder/GridView.builder (ví dụ SOCIAL),
    // hoặc các bố cục dựng trực tiếp, tính toán tập thành viên khác đang hiển thị và ô tiêu điểm.
    final visibleRemotes = s.demo.type == RoomType.social
        ? {
            for (final p in _socialOrder.take(12))
              if (p.participantId != s.selfId) p.participantId,
          }
        : {
            for (final id in _renderedTileIds)
              if (id != s.selfId) id,
          };
    final speakerId = s.speaker.participantId;
    final highPriorityId = speakerId != s.selfId
        ? speakerId
        : (visibleRemotes.length == 1 ? visibleRemotes.first : null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!live.closed) {
        live.updateViewport(
          visibleParticipantIds: visibleRemotes,
          highPriorityParticipantId: highPriorityId,
        );
      }
    });

    return layout;
  }
}
