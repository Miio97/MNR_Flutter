import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../controller/media_controller.dart';
import '../../controller/mock_meeting_controller.dart';
import '../../model/room.dart';
import '../../services/room_session_service.dart';
import '../components/meeting_header.dart';
import '../components/meeting_toolbar.dart';
import '../components/meeting_widgets.dart';
import '../components/video_grid.dart';
import '../dialogs/permission_dialog.dart';
import '../overlays/reaction_overlay.dart';
import '../overlays/reconnect_overlay.dart';
import '../overlays/recording_overlay.dart';
import '../sheets/meeting_sheet.dart';

class MeetingScreen extends StatefulWidget {
  const MeetingScreen({
    super.key,
    required this.demo,
    this.host = true,
    this.scenario = Scenario.normal,
    this.roomTitle,
    this.joinCode,
    this.selfDisplayName,
    this.initialMic,
    this.initialCamera,
    this.roomSession,
    this.media,
  });

  final RoomDemo demo;
  final bool host;
  final Scenario scenario;
  final String? roomTitle;
  final String? joinCode;
  final String? selfDisplayName;
  final bool? initialMic, initialCamera;
  final RoomSessionService? roomSession;
  final MediaController? media;

  @override
  State<MeetingScreen> createState() => _MeetingScreenState();
}

class _MeetingScreenState extends State<MeetingScreen> {
  late final s = MockMeetingController(
    widget.demo,
    host: widget.host,
    scenario: widget.scenario,
    customTitle: widget.roomTitle,
    customCode: widget.joinCode,
    selfDisplayName: widget.selfDisplayName,
    roomSession: widget.roomSession,
    liveMedia: widget.media,
  );

  late final Listenable _listenable = widget.media != null
      ? Listenable.merge([s, widget.media!])
      : s;

  @override
  void initState() {
    super.initState();
    if (widget.media == null &&
        (widget.initialMic != null || widget.initialCamera != null)) {
      s.media(mic: widget.initialMic, camera: widget.initialCamera);
    }
  }

  @override
  void dispose() {
    s.dispose();
    super.dispose();
  }

  Future<void> open(Panel panel) async {
    if (!s.can(panel)) return;
    final live = widget.media;
    if (live != null &&
        (panel == Panel.effects ||
            panel == Panel.background ||
            panel == Panel.stickers)) {
      await showCameraEffects(context, live);
      return;
    }
    final result = await showModalBottomSheet<MeetingExit>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x660f2427),
      builder: (_) => Theme(
        data: meetingTheme(),
        child: MeetingSheet(session: s, initial: panel),
      ),
    );
    if (mounted &&
        result != null &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context, result);
    }
  }

  Future<void> _toggleLive(bool mic) async {
    final live = widget.media!;
    final outcome = mic ? await live.toggleMic() : await live.toggleCamera();
    if (!mounted) return;
    final deviceLabel = mic ? 'micro' : 'camera';
    switch (outcome) {
      case MediaToggleOutcome.enabled:
      case MediaToggleOutcome.disabled:
        return;
      case MediaToggleOutcome.permissionDenied:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Bạn chưa cấp quyền truy cập $deviceLabel.'),
            ),
          );
      case MediaToggleOutcome.permissionPermanentlyDenied:
        await showPermissionSettingsDialog(
          context,
          deviceName: deviceLabel,
          onOpenSettings: live.openAppSettings,
        );
      case MediaToggleOutcome.hardwareFailed:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                live.error ?? 'Không thể mở $deviceLabel trên thiết bị này.',
              ),
            ),
          );
    }
  }

  void toggle(bool mic) {
    if (widget.media != null) {
      unawaited(_toggleLive(mic));
      return;
    }
    if (s.scenario == Scenario.denied ||
        mic && !s.self.mediaState.micRequested && !s.isHost && !s.allowUnmute) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.scenario == Scenario.denied
                ? 'Quyền thiết bị bị từ chối (mô phỏng)'
                : 'Chủ phòng đã tắt quyền bật micrô.',
          ),
        ),
      );
      return;
    }
    if (mic) {
      s.media(mic: !s.self.mediaState.micRequested);
    } else {
      s.media(camera: !s.self.mediaState.cameraRequested);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: meetingTheme(),
    child: PopScope<MeetingExit>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) open(Panel.leave);
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _listenable,
            builder: (_, _) {
              final livePhase = widget.roomSession?.phase;
              final liveScenario = livePhase == RoomSessionPhase.reconnecting
                  ? Scenario.reconnecting
                  : s.scenario;
              if ([
                Scenario.loading,
                Scenario.empty,
                Scenario.error,
                Scenario.disconnected,
                Scenario.reconnecting,
                Scenario.waiting,
              ].contains(liveScenario)) {
                return ReconnectOverlay(
                  liveScenario,
                  onLeave: () => open(Panel.leave),
                  onContinue: s.continuePreview,
                );
              }
              final wide =
                  MediaQuery.orientationOf(context) == Orientation.landscape;
              final overlay =
                  wide && s.demo.type == RoomType.meeting && !s.sharing;
              final micOn = widget.media != null
                  ? widget.media!.micEnabled
                  : s.self.mediaState.micRequested;
              final camOn = widget.media != null
                  ? widget.media!.cameraEnabled
                  : s.self.mediaState.cameraRequested;
              final bar = MeetingToolbar(
                mic: micOn,
                camera: camOn,
                onMic: () => toggle(true),
                onCamera: () => toggle(false),
                open: open,
                wide: wide,
              );
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  wide ? 2 : 10,
                  16,
                  wide ? 4 : 12,
                ),
                child: Column(
                  spacing: wide ? 6 : 12,
                  children: [
                    MeetingHeader(s, open, wide: wide),
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(bottom: overlay ? 16 : 0),
                            child: VideoGrid(s, open, wide: wide),
                          ),
                          if (overlay)
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: bar,
                            ),
                          if (s.reaction != null)
                            ReactionOverlay(s.reaction!, s.stickerIcon),
                          if (s.recording ||
                              s.hand ||
                              s.scenario == Scenario.denied ||
                              widget.media?.sharing == true ||
                              widget.media?.usingTurn == true ||
                              widget.media?.error != null)
                            Positioned(
                              top: 50,
                              left: 8,
                              right: 8,
                              child: Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  if (widget.media?.sharing == true)
                                    badge(
                                      widget.media!.sharingAudio
                                          ? 'Đang chia sẻ · Có âm thanh'
                                          : 'Đang chia sẻ màn hình',
                                    ),
                                  if (s.recording)
                                    RecordingOverlay(
                                      onTap: () => open(Panel.record),
                                    ),
                                  if (s.hand) badge('✋ Giơ tay'),
                                  if (s.scenario == Scenario.denied)
                                    badge(
                                      'Thiếu quyền micrô, camera',
                                      color: pink,
                                      fill: dangerTint,
                                    ),
                                  if (widget.media?.usingTurn == true)
                                    badge('Đang dùng TURN'),
                                  if (widget.media?.error != null)
                                    badge(
                                      widget.media!.error!,
                                      color: pink,
                                      fill: dangerTint,
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!overlay) bar,
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}
