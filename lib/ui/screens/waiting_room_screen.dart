import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../controller/account_controller.dart';
import '../../controller/mock_join_controller.dart';
import '../../controller/mock_meeting_controller.dart';
import '../../controller/preview_media_controller.dart';
import '../../controller/room_controller.dart';
import '../../main.dart';
import '../../model/participant.dart';
import '../../model/room.dart';
import '../../services/preview_camera_service.dart';
import '../../services/room_session_service.dart';
import '../dialogs/permission_dialog.dart';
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
  final PreviewMediaController? mediaController;

  @override
  State<RoomWaitingScreen> createState() => _RoomWaitingScreenState();
}

class _RoomWaitingScreenState extends State<RoomWaitingScreen> {
  late final PreviewMediaController _media;
  late final bool _ownsMedia;
  bool _openingMeeting = false;
  bool _closedByServerWhileInMeeting = false;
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
    _ownsMedia = widget.mediaController == null;
    _media = widget.mediaController ?? PreviewMediaController();
    _media.addListener(_onChanged);
    widget.controller.addListener(_onChanged);
    _roomSession.addListener(_onSessionChanged);
    _media.loadInitialDevices();
    if (widget.controller.joinError != null) {
      _errorBanner = RoomController.errorMessage(widget.controller.joinError!);
    }
  }

  @override
  void dispose() {
    _media.removeListener(_onChanged);
    widget.controller.removeListener(_onChanged);
    _roomSession.removeListener(_onSessionChanged);
    if (_ownsMedia) {
      _media.dispose();
    }
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _onSessionChanged() {
    if (!mounted) return;

    // Nếu người tham gia đang chờ duyệt và được chủ phòng chấp nhận (ROOM_JOINED):
    if (!_openingMeeting &&
        !_exiting &&
        !widget.isHostFlow &&
        _roomSession.inRoom) {
      _openMeetingScreen();
      return;
    }

    if (!_exiting && _roomSession.phase == RoomSessionPhase.closed) {
      if (_openingMeeting) {
        _closedByServerWhileInMeeting = true;
        final myRoute = ModalRoute.of(context);
        if (myRoute != null) {
          Navigator.of(context).popUntil((r) => r == myRoute);
        }
        return;
      }
      final err = _roomSession.lastError;
      // Nếu bị từ chối hoặc hết hạn chờ duyệt thì ở lại màn Xem trước để báo lỗi.
      if (err != null &&
          (err.code == 'ADMISSION_REJECTED' ||
              err.code == 'ADMISSION_EXPIRED')) {
        setState(() => _errorBanner = RoomController.errorMessage(err));
        return;
      }
      _exitToHome(
        snackMessage: err != null
            ? RoomController.errorMessage(err)
            : 'Phòng họp đã kết thúc.',
      );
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
    if (widget.controller.submitting || _openingMeeting) return;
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
    if (_openingMeeting || _exiting) return;
    _openingMeeting = true;
    _closedByServerWhileInMeeting = false;

    final room = _roomSession.room;
    final title = room?.name ?? _roomTitle;
    final code = room?.joinCode ?? _joinCode;
    final rType = room?.roomType ?? _roomType;
    final user = HomeScope.maybeOf(context)?.account.user;

    // Giữ nguyên stream camera/micro chạy nền trong suốt thời gian ở MeetingScreen mẫu.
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
        ),
      ),
    );
    _openingMeeting = false;
    if (!mounted) return;

    if (_closedByServerWhileInMeeting ||
        _roomSession.phase == RoomSessionPhase.closed) {
      final err = _roomSession.lastError;
      await _exitToHome(
        snackMessage: err != null
            ? RoomController.errorMessage(err)
            : 'Phòng họp đã đóng.',
      );
      return;
    }

    if (exit == MeetingExit.ended) {
      await _performLeaveAndExit(closeRoom: true);
      return;
    }

    // MeetingExit.left (hoặc thoát màn):
    if (!_roomSession.isHost) {
      await _performLeaveAndExit();
      return;
    }

    // Chủ phòng chọn 'Rời phòng' -> mở hộp thoại đóng hoặc chuyển chủ phòng theo thành viên thật.
    await _confirmAndLeave();
  }

  Future<void> _confirmAndLeave() async {
    if (_exiting) return;

    if (_roomSession.isWaitingApproval) {
      await widget.controller.cancelApprovalWait();
      await _exitToHome();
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
    await _performLeaveAndExit(
      closeRoom: decision.closeRoom,
      successorParticipantId: decision.successorParticipantId,
    );
  }

  Future<void> _performLeaveAndExit({
    bool? closeRoom,
    String? successorParticipantId,
  }) async {
    if (_exiting) return;
    _exiting = true;
    try {
      await widget.controller.leaveRoom(
        closeRoom: closeRoom,
        successorParticipantId: successorParticipantId,
      );
    } catch (_) {}
    await _media.releaseAll();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _exitToHome({String? snackMessage}) async {
    if (_exiting) return;
    _exiting = true;
    await _media.releaseAll();
    if (!mounted) return;
    if (snackMessage != null && snackMessage.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(snackMessage)));
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final user = HomeScope.maybeOf(context)?.account.user;
    final displayName = (user?.displayName.trim().isNotEmpty == true)
        ? user!.displayName.trim()
        : 'Bạn';
    final joinCode = _joinCode;
    final inviteLink =
        joinCode.isEmpty ? '' : widget.controller.inviteLinkFor(joinCode);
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
                // Hàng quay lại & thanh copy nhanh cho chủ phòng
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
                    const Spacer(),
                    if (widget.isHostFlow && joinCode.isNotEmpty) ...[
                      _QuickCopyChip(
                        icon: Icons.tag_rounded,
                        label: 'Mã',
                        tooltip: 'Sao chép mã phòng',
                        onTap: () => _copy('mã phòng', joinCode),
                      ),
                      const SizedBox(width: 8),
                      _QuickCopyChip(
                        icon: Icons.link_rounded,
                        label: 'Link',
                        tooltip: 'Sao chép liên kết phòng',
                        onTap: () => _copy('liên kết phòng', inviteLink),
                      ),
                      if (pin != null && pin.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        _QuickCopyChip(
                          icon: Icons.lock_outline_rounded,
                          label: 'PIN',
                          tooltip: 'Sao chép mã PIN',
                          onTap: () => _copy('mã PIN', pin),
                        ),
                      ],
                    ],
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
                  joinCode.isEmpty
                      ? _roomTitle
                      : '$_roomTitle · $joinCode',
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
                      toggleTooltip:
                          _media.micEnabled ? 'Tắt micro' : 'Bật micro',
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
                      busy: _media.camera.busy,
                      activeIcon: Icons.videocam_rounded,
                      inactiveIcon: Icons.videocam_off_outlined,
                      toggleTooltip:
                          _media.cameraEnabled ? 'Tắt camera' : 'Bật camera',
                      expandTooltip: 'Chọn camera',
                      hasMultipleDevices: _media.cameraDevices.length > 1,
                      onToggle: waitingApproval ? null : _handleToggleCamera,
                      onExpand: waitingApproval
                          ? null
                          : () => _showDevicePicker(isCamera: true),
                    ),
                  ],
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
  const _CameraPreviewFrame({
    required this.media,
    required this.displayName,
  });

  final PreviewMediaController media;
  final String displayName;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final camOn = media.cameraEnabled;
    final renderer = media.camera.renderer;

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
            if (camOn && renderer != null)
              RTCVideoView(
                renderer,
                mirror: media.camera.isFrontCamera,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              )
            else if (camOn)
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
            else
              Center(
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
            onPressed: () =>
                Navigator.of(context).pop(const _LeaveDecision()),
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
            onPressed: () => Navigator.of(
              context,
            ).pop(const _LeaveDecision(closeRoom: true)),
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
          onPressed: () => Navigator.of(
            context,
          ).pop(const _LeaveDecision(closeRoom: true)),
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
