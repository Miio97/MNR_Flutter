import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../controller/chat_controller.dart';
import '../../controller/assistant_controller.dart';
import '../sheets/assistant_sheet.dart';
import '../overlays/assistant_overlay.dart';
import '../../controller/file_controller.dart';
import '../../controller/media_controller.dart';
import '../../controller/live_recording_controller.dart';
import '../../controller/recording_controller.dart';
import '../../services/recording_capture.dart';
import '../../controller/mock_meeting_controller.dart';
import '../../model/room.dart';
import '../../services/room_session_service.dart';
import '../components/meeting_header.dart';
import '../components/meeting_toolbar.dart';
import '../components/meeting_widgets.dart';
import '../components/video_grid.dart';
import '../dialogs/permission_dialog.dart';
import '../overlays/chat_file_drawer.dart';
import '../overlays/game_overlay.dart';
import '../overlays/reaction_overlay.dart';
import '../overlays/reconnect_overlay.dart';
import '../overlays/recording_overlay.dart';
import '../sheets/game_sheet.dart';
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
    this.chatController,
    this.fileController,
    this.recordingLibrary,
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
  final ChatController? chatController;
  final FileController? fileController;
  final RecordingController? recordingLibrary;

  @override
  State<MeetingScreen> createState() => _MeetingScreenState();
}

class _MeetingScreenState extends State<MeetingScreen> {
  LiveRecordingController? _recording;
  AssistantController? _assistant;
  bool get _hasRecordingBadge {
    final r = _recording;
    final state = r?.state;
    return r != null &&
        state != null &&
        (r.recording ||
            state.active.isNotEmpty ||
            state.paused.isNotEmpty ||
            r.isHost && state.requested.isNotEmpty);
  }

  bool _wasRecording = false;

  void _onRecordingChanged() {
    final recorder = _recording!;
    if (recorder.recording) {
      _wasRecording = true;
    } else if (_wasRecording && !recorder.busy) {
      _wasRecording = false;
      final feedback = [recorder.error, recorder.message].nonNulls.join(' ');
      if (feedback.isNotEmpty &&
          mounted &&
          ModalRoute.of(context)?.isCurrent == true) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(feedback)));
      }
    }
  }

  late final s = MockMeetingController(
    widget.demo,
    host: widget.host,
    scenario: widget.scenario,
    customTitle: widget.roomTitle,
    customCode: widget.joinCode,
    selfDisplayName: widget.selfDisplayName,
    roomSession: widget.roomSession,
    liveMedia: widget.media,
    liveRecording: _recording,
    assistant: _assistant,
  );

  late final ChatController _chat;
  late final bool _ownsChat;
  late final FileController _files;
  late final bool _ownsFiles;
  late final Listenable _listenable;

  @override
  void initState() {
    super.initState();
    final room = widget.roomSession;
    final media = widget.media;
    final library = widget.recordingLibrary;
    if (room != null && media != null && library != null) {
      _recording = LiveRecordingController(
        room,
        capture: AndroidRoomCapture(media),
        library: library,
      )..addListener(_onRecordingChanged);
    }

    _ownsChat = widget.chatController == null;
    _chat =
        widget.chatController ??
        ChatController(roomSession: widget.roomSession);
    _ownsFiles = widget.fileController == null;
    _files =
        widget.fileController ??
        FileController(roomSession: widget.roomSession);

    if (room != null &&
        media != null &&
        room.phase == RoomSessionPhase.joined &&
        room.selfParticipantId != null) {
      _assistant = AssistantController(room, media, _chat, _recording);
    }
    _listenable = Listenable.merge([
      s,
      ?_assistant,
      _chat,
      _files,
      ?widget.media,
    ]);
    if (widget.media == null &&
        (widget.initialMic != null || widget.initialCamera != null)) {
      s.media(mic: widget.initialMic, camera: widget.initialCamera);
    }
  }

  @override
  void dispose() {
    _assistant?.dispose();
    if (_ownsChat) _chat.dispose();
    if (_ownsFiles) _files.dispose();
    s.dispose();
    _recording?.removeListener(_onRecordingChanged);
    _recording?.dispose();
    super.dispose();
  }

  void _showAssistant(bool replay, {bool questions = false}) async {
    final a = _assistant;
    if (!mounted || a == null || a.ended) return;
    final target = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => AssistantSheet(a, replay: replay, questions: questions),
    );
    if (mounted && !a.ended && target != null) {
      await _openSideDrawer(ChatFileTab.chat, messageId: target);
    }
  }

  Future<void> _openSideDrawer(ChatFileTab tab, {int? messageId}) async {
    await showChatFileDrawer(
      context,
      chatController: _chat,
      focusId: messageId,
      fileController: _files,
      initialTab: tab,
      canChat: s.can(Panel.chat),
    );
  }

  void _openGame() {
    final game = s.game;
    if (game == null || !mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x660f2427),
      builder: (_) => Theme(
        data: meetingTheme(),
        child: GameSheet(controller: game),
      ),
    );
  }

  Future<void> open(Panel panel) async {
    if (!s.can(panel)) return;
    if (panel == Panel.chat) {
      await _openSideDrawer(ChatFileTab.chat);
      return;
    }
    if (panel == Panel.files) {
      await _openSideDrawer(ChatFileTab.files);
      return;
    }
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
        child: MeetingSheet(
          session: s,
          initial: panel,
          onOpenGame: _openGame,
          onAssistant: _assistant == null ? null : _showAssistant,
          onOpenSidePanel: (sidePanel) {
            unawaited(
              _openSideDrawer(
                sidePanel == Panel.files ? ChatFileTab.files : ChatFileTab.chat,
              ),
            );
          },
        ),
      ),
    );
    if (mounted &&
        result != null &&
        ModalRoute.of(context)?.isCurrent == true) {
      await _recording?.finish();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.pop(context, result);
    }
  }

  Future<void> _toggleLive(bool mic) async {
    final live = widget.media!;
    final a = _assistant;
    if (mic && !live.micEnabled && a != null && a.audio.replay) {
      if (!await confirmAudioSwitch(context, openingMic: true) ||
          !mounted ||
          a.ended ||
          live.micEnabled) {
        return;
      }
      a.audio.control('live');
    }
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
              final screenSize = MediaQuery.sizeOf(context);
              final wide = screenSize.width > screenSize.height;
              final horizontalPad = screenSize.width < 360 ? 8.0 : 16.0;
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
                unreadChat: _chat.unreadCount,
                unreadFiles: _files.unreadCount,
              );
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  wide ? 2 : 10,
                  horizontalPad,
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
                          if (s.hand ||
                              s.scenario == Scenario.denied ||
                              widget.media?.usingTurn == true ||
                              widget.media?.error != null)
                            Positioned(
                              top: 50,
                              left: 8,
                              right: 8,
                              child: Wrap(
                                spacing: 4,
                                children: [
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
                          if (s.game case final game?)
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: overlay ? 62 : 0,
                              ),
                              child: GameOverlay(
                                controller: game,
                                onManage: _openGame,
                              ),
                            ),
                          if (_assistant case final a?)
                            Positioned(
                              top: _hasRecordingBadge ? 44 : 0,
                              right: 4,
                              left: 4,
                              child: AssistantOverlay(
                                a,
                                questions: () =>
                                    _showAssistant(false, questions: true),
                                replay: () => _showAssistant(true),
                                share: () {
                                  if (a.canShare && s.can(Panel.share)) {
                                    open(Panel.share);
                                  }
                                },
                              ),
                            ),
                          if (_recording case final recorder?)
                            Positioned(
                              top: 0,
                              left: 4,
                              child: LiveRecordingOverlay(
                                controller: recorder,
                                onTap: () => open(Panel.record),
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
