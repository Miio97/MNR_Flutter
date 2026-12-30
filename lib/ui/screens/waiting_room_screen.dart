import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../api/api_exception.dart';
import '../../controller/account_controller.dart';
import '../../controller/effect_controller.dart';
import '../../controller/media_controller.dart';
import '../../controller/mock_join_controller.dart';
import '../../controller/mock_meeting_controller.dart';
import '../../controller/room_controller.dart';
import '../../main.dart';
import '../../model/media_device.dart';
import '../../model/participant.dart';
import '../components/audio_check.dart';
import '../../model/room.dart';
import '../../services/room_session_service.dart';
import '../dialogs/permission_dialog.dart';
import '../sheets/meeting_sheet.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'meeting_screen.dart';

/// Màn hình Xem trước camera dùng chung cho cả Tạo phòng và Tham gia phòng.
/// - Chỉ gồm khung xem trước camera thật, cụm nút bật/tắt & chọn thiết bị Mic/Cam,
///   thanh copy nhanh mã/link cho chủ phòng, và nút 'Vào phòng'.
/// - Giữ nguyên stream phần cứng chạy xuyên suốt khi vào [MeetingScreen] mẫu,
///   và chỉ giải phóng phần cứng khi người dùng thực sự rời hoặc đóng phòng.
class RoomWaitingScreen extends StatefulWidget {
  const RoomWaitingScreen({
    super.key,
    required this.controller,
    this.initialRoom,
    this.initialPreview,
    this.isHostFlow = true,
    this.mediaController,
  }) : assert(
         initialRoom != null || initialPreview != null,
         'Phải truyền initialRoom hoặc initialPreview',
       );

  final RoomController controller;
  final Room? initialRoom;
  final RoomPreview? initialPreview;
  final bool isHostFlow;
  final MediaController? mediaController;

  @override
  State<RoomWaitingScreen> createState() => _RoomWaitingScreenState();
}

class _RoomWaitingScreenState extends State<RoomWaitingScreen> {
  late MediaController _media;
  EffectController? _ownedEffects;
  late bool _ownsMedia;
  bool _mediaInitialized = false;
  bool _openingMeeting = false;
  bool _exiting = false;
  String? _errorBanner;

  RoomSessionService get _roomSession => widget.controller.roomSession;

  String get _roomTitle =>
      _roomSession.room?.name ??
      widget.initialRoom?.name ??
      widget.initialPreview?.name ??
      'Phòng họp';

  String get _joinCode =>
      _roomSession.room?.joinCode ??
      widget.initialRoom?.joinCode ??
      widget.initialPreview?.joinCode ??
      '';

  String get _roomType =>
      _roomSession.room?.roomType ??
      widget.initialRoom?.roomType ??
      widget.initialPreview?.roomType ??
      'MEETING';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    _roomSession.addListener(_onSessionChanged);
    if (widget.controller.joinError != null) {
      _errorBanner = RoomController.errorMessage(widget.controller.joinError!);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mediaInitialized) return;
    _mediaInitialized = true;
    _ownsMedia = widget.mediaController == null;
    if (widget.mediaController != null) {
      _media = widget.mediaController!;
    } else {
      final scope = HomeScope.maybeOf(context);
      final effects =
          scope?.effects ??
          (_ownedEffects = EffectController(widget.controller.session));
      _media = MediaController(
        effects,
        roomSession: _roomSession,
        initialFrontCamera: scope?.settings.frontCamera ?? true,
        initialInputId: scope?.settings.inputId,
        initialOutputId: scope?.settings.outputId,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) effects.activate();
      });
    }
    _media.addListener(_onChanged);
    _media.loadInitialDevices();
  }

  @override
  void dispose() {
    if (_mediaInitialized) {
      _media.removeListener(_onChanged);
    }
    widget.controller.removeListener(_onChanged);
    _roomSession.removeListener(_onSessionChanged);
    if (_mediaInitialized && _ownsMedia) {
      _media.dispose();
    }
    _ownedEffects?.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _onSessionChanged() {
    if (!mounted || _exiting) return;

    // Nếu người tham gia đang chờ duyệt và được chủ phòng chấp nhận (ROOM_JOINED):
    if (!_openingMeeting &&
        !widget.isHostFlow &&
        _roomSession.phase == RoomSessionPhase.joined) {
      unawaited(_openMeetingScreen());
      return;
    }

    if (_roomSession.phase == RoomSessionPhase.closed) {
      final err = _roomSession.lastError;
      // Nếu bị từ chối hoặc hết hạn chờ duyệt thì ở lại màn Xem trước để báo lỗi.
      if (err != null &&
          (err.code == 'ADMISSION_REJECTED' ||
              err.code == 'ADMISSION_EXPIRED')) {
        setState(() => _errorBanner = RoomController.errorMessage(err));
        return;
      }
      final message = switch (err?.code) {
        'ROOM_CLOSED' when _roomSession.closedByHost =>
          'Chủ phòng đã kết thúc cuộc họp.',
        'ROOM_CLOSED' ||
        'ROOM_NOT_ACTIVE' ||
        'ROOM_NOT_FOUND' => 'Phòng họp đã kết thúc.',
        'NOT_A_MEMBER' => 'Bạn không còn là thành viên của phòng họp.',
        null => 'Bạn đã rời phòng họp.',
        _ => RoomController.errorMessage(err!),
      };
      unawaited(_exitToHome(snackMessage: message));
      return;
    }

    setState(() {});
  }

  Future<void> _copy(String labelText, String value) async {
    String message = 'Đã sao chép $labelText.';
    try {
      await Clipboard.setData(ClipboardData(text: value));
    } on PlatformException {
      message = 'Không thể sao chép $labelText.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleToggleMic() async {
    final outcome = await _media.toggleMic();
    if (!mounted) return;
    await _handleMediaOutcome(outcome, deviceName: 'micro');
  }

  Future<void> _handleToggleCamera() async {
    final outcome = await _media.toggleCamera();
    if (!mounted) return;
    await _handleMediaOutcome(outcome, deviceName: 'camera');
  }

  Future<void> _handleMediaOutcome(
    MediaToggleOutcome outcome, {
    required String deviceName,
  }) async {
    switch (outcome) {
      case MediaToggleOutcome.enabled:
      case MediaToggleOutcome.disabled:
        return;
      case MediaToggleOutcome.permissionDenied:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Cần cấp quyền $deviceName để bật tính năng này.'),
            ),
          );
      case MediaToggleOutcome.permissionPermanentlyDenied:
        await showPermissionSettingsDialog(
          context,
          deviceName: deviceName,
          onOpenSettings: _media.openAppSettings,
        );
      case MediaToggleOutcome.hardwareFailed:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Không thể mở $deviceName trên thiết bị.')),
          );
    }
  }

  Future<void> _showDevicePicker({required bool isCamera}) async {
    final devices = isCamera ? _media.cameraDevices : _media.micDevices;
    if (devices.length <= 1) return;
    final selectedId = isCamera
        ? _media.camera.selectedDeviceId
        : _media.audio.selectedDeviceId;

    final chosen = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => _DevicePickerSheet(
        title: isCamera ? 'Chọn camera' : 'Chọn thiết bị thu âm',
        icon: isCamera ? Icons.videocam_outlined : Icons.mic_none_rounded,
        devices: devices,
        selectedDeviceId: selectedId,
      ),
    );
    if (!mounted || chosen == null) return;
    if (isCamera) {
      await _media.selectCameraDevice(chosen);
    } else {
      await _media.selectMicDevice(chosen);
    }
  }

  Future<void> _handleEnterPressed() async {
    if (widget.controller.submitting || _openingMeeting || _exiting) return;
    setState(() => _errorBanner = null);

    try {
      final outcome = await widget.controller.enterFromPreview(
        mic: _media.micEnabled,
        camera: _media.cameraEnabled,
      );
      if (!mounted) return;
      if (outcome == EnterRoomOutcome.entered) {
        await _openMeetingScreen();
      }
      // Nếu waitingApproval: giao diện tự chuyển sang khung 'Đang chờ chủ phòng phê duyệt…'
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorBanner = RoomController.errorMessage(e));
    }
  }

  Future<void> _openMeetingScreen() async {
    if (_openingMeeting ||
        _exiting ||
        _roomSession.phase != RoomSessionPhase.joined ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _openingMeeting = true;

    final room = _roomSession.room;
    final title = room?.name ?? _roomTitle;
    final code = room?.joinCode ?? _joinCode;
    final rType = room?.roomType ?? _roomType;
    final home = HomeScope.maybeOf(context);
    final user = home?.account.user;

    // Dùng lại camera và renderer của phòng chờ.
    // và không chặn chuyển màn hình bởi các yêu cầu ICE_CONFIG / MEDIA_WATCH trên mạng chậm.
    _media.setMeetingViewActive(true);
    unawaited(_media.activateRoomMedia(inMeeting: true));
    final exit = await Navigator.of(context).push<MeetingExit>(
      MaterialPageRoute(
        builder: (_) => MeetingScreen(
          demo: JoinRoom.demoFor(rType),
          host: _roomSession.isHost,
          roomTitle: title,
          joinCode: code,
          selfDisplayName: user?.displayName,
          initialMic: _media.micEnabled,
          initialCamera: _media.cameraEnabled,
          roomSession: _roomSession,
          recordingLibrary: home?.recording,
          media: _media,
        ),
      ),
    );
    _openingMeeting = false;
    // Khi máy chủ kết thúc phiên, _exitToHome đã nhận trách nhiệm dọn cả hai màn.
    if (!mounted || _exiting) return;
    if (!_media.closed) {
      _media.setMeetingViewActive(false);
    }

    if (exit == MeetingExit.ended) {
      await _exitToHome(leaveRoom: true, closeRoom: true);
      return;
    }

    // MeetingExit.left (hoặc thoát màn):
    if (!_roomSession.isHost) {
      await _exitToHome(leaveRoom: true);
      return;
    }

    // Chủ phòng chọn 'Rời phòng' -> mở hộp thoại đóng hoặc chuyển chủ phòng theo thành viên thật.
    await _confirmAndLeave();
  }

  Future<void> _confirmAndLeave() async {
    if (_exiting) return;

    if (_roomSession.isWaitingApproval) {
      await _exitToHome(leaveRoom: true);
      return;
    }

    if (!_roomSession.inRoom) {
      _roomSession.clear();
      await _exitToHome();
      return;
    }

    final decision = await showDialog<_LeaveDecision>(
      context: context,
      builder: (_) => _LeaveRoomConfirmDialog(
        isHost: _roomSession.isHost,
        otherParticipants: _roomSession.otherParticipants,
      ),
    );
    if (!mounted || decision == null) return;
    await _exitToHome(
      leaveRoom: true,
      closeRoom: decision.closeRoom,
      successorParticipantId: decision.successorParticipantId,
    );
  }

  Future<void> _exitToHome({
    String? snackMessage,
    bool leaveRoom = false,
    bool? closeRoom,
    String? successorParticipantId,
  }) async {
    if (!mounted || _exiting) return;
    _exiting = true;
    final waitingRoute = ModalRoute.of(context);
    if (leaveRoom) {
      try {
        await widget.controller.leaveRoom(
          closeRoom: closeRoom,
          successorParticipantId: successorParticipantId,
        );
      } catch (error) {
        snackMessage = RoomController.errorMessage(
          ApiException.transport(error),
        );
      }
    }
    await _media.releaseAll();
    // Trong lúc dọn media, màn chờ có thể đã bị gỡ nhưng vẫn còn mounted
    // cho đến khi kết thúc hiệu ứng chuyển màn. Không pop qua màn gốc.
    if (!mounted || waitingRoute == null || !waitingRoute.isActive) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route == waitingRoute || route.isFirst);
    if (!waitingRoute.isCurrent ||
        waitingRoute.isFirst ||
        !navigator.canPop()) {
      return;
    }
    if (snackMessage != null && snackMessage.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(snackMessage)));
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final user = HomeScope.maybeOf(context)?.account.user;
    final displayName = (user?.displayName.trim().isNotEmpty == true)
        ? user!.displayName.trim()
        : 'Bạn';
    final joinCode = _joinCode;
    final inviteLink = joinCode.isEmpty
        ? ''
        : widget.controller.inviteLinkFor(joinCode);
    final pin = _roomSession.activePin;
    final waitingApproval = _roomSession.isWaitingApproval;
    final submitting = widget.controller.submitting;
    final inviteResult = widget.controller.lastInviteResult;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmAndLeave();
        }
      },
      child: Scaffold(
        backgroundColor: tokens.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.screenPadding,
              AppDimensions.space8,
              AppDimensions.screenPadding,
              AppDimensions.space16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Hàng quay lại, thanh copy nhanh cho chủ phòng & nút Hiệu ứng / Loa ngoài
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Quay lại',
                      style: IconButton.styleFrom(
                        backgroundColor: tokens.surface,
                        side: BorderSide(color: tokens.border),
                      ),
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: tokens.textPrimary,
                      ),
                      onPressed: _confirmAndLeave,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.isHostFlow && joinCode.isNotEmpty) ...[
                                _QuickCopyChip(
                                  icon: Icons.tag_rounded,
                                  label: 'Mã',
                                  tooltip: 'Sao chép mã phòng',
                                  onTap: () => _copy('mã phòng', joinCode),
                                ),
                                const SizedBox(width: 6),
                                _QuickCopyChip(
                                  icon: Icons.link_rounded,
                                  label: 'Link',
                                  tooltip: 'Sao chép liên kết phòng',
                                  onTap: () =>
                                      _copy('liên kết phòng', inviteLink),
                                ),
                                if (pin != null && pin.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  _QuickCopyChip(
                                    icon: Icons.lock_outline_rounded,
                                    label: 'PIN',
                                    tooltip: 'Sao chép mã PIN',
                                    onTap: () => _copy('mã PIN', pin),
                                  ),
                                ],
                                const SizedBox(width: 6),
                              ],
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Hiệu ứng camera',
                                style: IconButton.styleFrom(
                                  backgroundColor: tokens.surface,
                                  side: BorderSide(color: tokens.border),
                                ),
                                icon: Icon(
                                  Icons.auto_awesome_outlined,
                                  size: 19,
                                  color: tokens.primary,
                                ),
                                onPressed: () =>
                                    showCameraEffects(context, _media),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: _media.speakerphoneOn
                                    ? 'Đang bật loa ngoài'
                                    : 'Đang dùng loa thoại / tai nghe',
                                style: IconButton.styleFrom(
                                  backgroundColor: tokens.surface,
                                  side: BorderSide(color: tokens.border),
                                ),
                                icon: Icon(
                                  _media.speakerphoneOn
                                      ? Icons.volume_up_rounded
                                      : Icons.hearing_rounded,
                                  size: 19,
                                  color: _media.speakerphoneOn
                                      ? tokens.primary
                                      : tokens.textPrimary,
                                ),
                                onPressed: _media.toggleSpeakerphone,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'TRƯỚC KHI THAM GIA',
                  style: AppTextStyles.overline.copyWith(color: tokens.primary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Xem trước camera',
                  style: AppTextStyles.pageTitle.copyWith(
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  joinCode.isEmpty ? _roomTitle : '$_roomTitle · $joinCode',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.cardSubtitle.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                if (widget.isHostFlow && inviteResult != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    inviteResult.skipped > 0
                        ? 'Đã gửi ${inviteResult.sent} lời mời, bỏ qua ${inviteResult.skipped}.'
                        : 'Đã gửi ${inviteResult.sent} lời mời qua ứng dụng.',
                    style: AppTextStyles.caption.copyWith(
                      color: tokens.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                // Khung xem trước camera
                Expanded(
                  child: _CameraPreviewFrame(
                    media: _media,
                    displayName: displayName,
                  ),
                ),
                const SizedBox(height: 16),

                // Cụm nút bật/tắt Mic và Camera kèm mũi tên chọn thiết bị khi có >1 thiết bị
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _ExpandableMediaButton(
                      enabled: _media.micEnabled,
                      busy: _media.audio.busy,
                      activeIcon: Icons.mic_rounded,
                      inactiveIcon: Icons.mic_off_outlined,
                      toggleTooltip: _media.micEnabled
                          ? 'Tắt micro'
                          : 'Bật micro',
                      expandTooltip: 'Chọn thiết bị thu âm',
                      hasMultipleDevices: _media.micDevices.length > 1,
                      onToggle: waitingApproval ? null : _handleToggleMic,
                      onExpand: waitingApproval
                          ? null
                          : () => _showDevicePicker(isCamera: false),
                    ),
                    const SizedBox(width: 14),
                    _ExpandableMediaButton(
                      enabled: _media.cameraEnabled,
                      busy: _media.starting,
                      activeIcon: Icons.videocam_rounded,
                      inactiveIcon: Icons.videocam_off_outlined,
                      toggleTooltip: _media.cameraEnabled
                          ? 'Tắt camera'
                          : 'Bật camera',
                      expandTooltip: 'Chọn camera',
                      hasMultipleDevices: _media.cameraDevices.length > 1,
                      onToggle: waitingApproval ? null : _handleToggleCamera,
                      onExpand: waitingApproval
                          ? null
                          : () => _showDevicePicker(isCamera: true),
                    ),
                  ],
                ),

                if (!waitingApproval &&
                    defaultTargetPlatform == TargetPlatform.android)
                  AudioCheck(
                    trackId: _media.audio.stream
                        ?.getAudioTracks()
                        .firstOrNull
                        ?.id,
                  ),
                if (waitingApproval) ...[
                  const SizedBox(height: 14),
                  _ApprovalPendingBanner(
                    onCancel: () async {
                      await widget.controller.cancelApprovalWait();
                      if (mounted) {
                        setState(() {});
                      }
                    },
                  ),
                ] else if (_errorBanner != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: dangerTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      _errorBanner!,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // Nút Vào phòng
                FilledButton(
                  onPressed: (submitting || waitingApproval)
                      ? null
                      : _handleEnterPressed,
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(
                      AppDimensions.primaryButtonHeight,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusMedium,
                      ),
                    ),
                  ),
                  child: submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.arrow_forward_rounded, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'Vào phòng',
                              style: AppTextStyles.button.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickCopyChip extends StatelessWidget {
  const _QuickCopyChip({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: tokens.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: tokens.primary),
              const SizedBox(width: 4),
              Text(
                label,
                style: AppTextStyles.caption.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.copy_rounded, size: 13, color: tokens.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _CameraPreviewFrame extends StatelessWidget {
  const _CameraPreviewFrame({required this.media, required this.displayName});

  final MediaController media;
  final String displayName;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final camOn = media.cameraEnabled;
    final view = media.inMeetingView ? null : media.camera.view;

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        decoration: BoxDecoration(
          color: camOn ? Colors.black : tokens.mintSoft.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: tokens.border),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (view != null)
              RTCVideoView(
                view,
                mirror: media.camera.isFrontCamera,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
            if (camOn && view == null)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.videocam_rounded,
                      size: 44,
                      color: Colors.white70,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      media.camera.selectedDevice?.label ?? 'Đang bật camera',
                      style: AppTextStyles.body.copyWith(color: Colors.white),
                    ),
                  ],
                ),
              )
            else if (!camOn)
              ColoredBox(
                color: tokens.mintSoft.withValues(alpha: 0.96),
                child: Center(
                  child: CircleAvatar(
                    radius: 46,
                    backgroundColor: tokens.primary,
                    child: Text(
                      AccountController.initialsOf(displayName),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),

            // Nhãn tên người dùng ở góc dưới bên trái như ảnh mẫu
            Positioned(
              left: 14,
              right: 14,
              bottom: 16,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xA6000000),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        camOn
                            ? Icons.videocam_outlined
                            : Icons.videocam_off_outlined,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '$displayName (Bạn)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (media.micEnabled) ...[
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.mic_rounded,
                          color: videoMint,
                          size: 15,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpandableMediaButton extends StatelessWidget {
  const _ExpandableMediaButton({
    required this.enabled,
    required this.busy,
    required this.activeIcon,
    required this.inactiveIcon,
    required this.toggleTooltip,
    required this.expandTooltip,
    required this.hasMultipleDevices,
    required this.onToggle,
    required this.onExpand,
  });

  final bool enabled;
  final bool busy;
  final IconData activeIcon;
  final IconData inactiveIcon;
  final String toggleTooltip;
  final String expandTooltip;
  final bool hasMultipleDevices;
  final VoidCallback? onToggle;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final bg = enabled ? tokens.primary : AppColors.ink;

    if (!hasMultipleDevices) {
      return Tooltip(
        message: toggleTooltip,
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: busy ? null : onToggle,
            child: SizedBox(
              width: 54,
              height: 54,
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        enabled ? activeIcon : inactiveIcon,
                        color: Colors.white,
                        size: 23,
                      ),
              ),
            ),
          ),
        ),
      );
    }

    // Nút viên thuốc tách đôi [Icon bật/tắt | ▾] khi có nhiều hơn 1 thiết bị.
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 54,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: toggleTooltip,
              child: InkWell(
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(999),
                ),
                onTap: busy ? null : onToggle,
                child: SizedBox(
                  width: 52,
                  height: 54,
                  child: Center(
                    child: busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            enabled ? activeIcon : inactiveIcon,
                            color: Colors.white,
                            size: 22,
                          ),
                  ),
                ),
              ),
            ),
            Container(
              width: 1,
              height: 26,
              color: Colors.white.withValues(alpha: 0.24),
            ),
            Tooltip(
              message: expandTooltip,
              child: InkWell(
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(999),
                ),
                onTap: busy ? null : onExpand,
                child: const SizedBox(
                  width: 36,
                  height: 54,
                  child: Center(
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DevicePickerSheet extends StatelessWidget {
  const _DevicePickerSheet({
    required this.title,
    required this.icon,
    required this.devices,
    required this.selectedDeviceId,
  });

  final String title;
  final IconData icon;
  final List<MediaDeviceOption> devices;
  final String? selectedDeviceId;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: AppTextStyles.sectionTitle.copyWith(
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          for (final device in devices)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: Icon(icon, color: tokens.primary),
              title: Text(
                device.label,
                style: AppTextStyles.body.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: device.deviceId == selectedDeviceId
                      ? FontWeight.w700
                      : FontWeight.w400,
                ),
              ),
              trailing: device.deviceId == selectedDeviceId
                  ? Icon(Icons.check_rounded, color: tokens.primary)
                  : null,
              onTap: () => Navigator.of(context).pop(device.deviceId),
            ),
        ],
      ),
    );
  }
}

class _ApprovalPendingBanner extends StatelessWidget {
  const _ApprovalPendingBanner({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.mintSoft,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        border: Border.all(color: tokens.mintBorder),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: tokens.primaryDark,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Đang chờ chủ phòng phê duyệt…',
              style: AppTextStyles.caption.copyWith(
                color: tokens.primaryDark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: onCancel,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Hủy yêu cầu'),
          ),
        ],
      ),
    );
  }
}

final class _LeaveDecision {
  final bool? closeRoom;
  final String? successorParticipantId;

  const _LeaveDecision({this.closeRoom, this.successorParticipantId});
}

class _LeaveRoomConfirmDialog extends StatefulWidget {
  const _LeaveRoomConfirmDialog({
    required this.isHost,
    required this.otherParticipants,
  });

  final bool isHost;
  final List<Participant> otherParticipants;

  @override
  State<_LeaveRoomConfirmDialog> createState() =>
      _LeaveRoomConfirmDialogState();
}

class _LeaveRoomConfirmDialogState extends State<_LeaveRoomConfirmDialog> {
  String? _selectedSuccessor;

  @override
  void initState() {
    super.initState();
    if (widget.otherParticipants.isNotEmpty) {
      _selectedSuccessor = widget.otherParticipants.first.participantId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final hasOthers = widget.otherParticipants.isNotEmpty;

    if (!widget.isHost) {
      return AlertDialog(
        title: const Text('Rời phòng?'),
        content: const Text('Bạn có chắc chắn muốn rời khỏi phòng họp này?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(const _LeaveDecision()),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Rời phòng'),
          ),
        ],
      );
    }

    if (!hasOthers) {
      return AlertDialog(
        title: const Text('Đóng và rời phòng?'),
        content: const Text(
          'Bạn là người duy nhất trong phòng. Phòng sẽ đóng khi bạn rời đi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context)
                    .pop(const _LeaveDecision(closeRoom: true)),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Đóng phòng'),
          ),
        ],
      );
    }

    return AlertDialog(
      title: const Text('Rời phòng với vai trò chủ phòng'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Chọn thành viên nhận quyền chủ phòng trước khi rời, hoặc đóng phòng cho tất cả.',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _selectedSuccessor,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Chuyển chủ phòng cho',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            items: [
              for (final p in widget.otherParticipants)
                DropdownMenuItem(
                  value: p.participantId,
                  child: Text(p.displayName, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => _selectedSuccessor = v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Ở lại'),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(const _LeaveDecision(closeRoom: true)),
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          child: const Text('Đóng cho mọi người'),
        ),
        FilledButton(
          onPressed: _selectedSuccessor == null
              ? null
              : () => Navigator.of(context).pop(
                  _LeaveDecision(
                    closeRoom: false,
                    successorParticipantId: _selectedSuccessor,
                  ),
                ),
          style: FilledButton.styleFrom(backgroundColor: tokens.primaryDark),
          child: const Text('Chuyển và rời'),
        ),
      ],
    );
  }
}
