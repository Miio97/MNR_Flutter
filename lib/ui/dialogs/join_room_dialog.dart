import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../controller/room_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Mở action card Tham gia phòng dạng frosted-glass nổi giữa màn hình, làm mờ nền Trang chủ.
Future<JoinLookupResult?> showJoinRoomDialog(
  BuildContext context, {
  required RoomController controller,
  String? initialCodeOrLink,
  bool initialRequirePin = false,
  String? initialError,
}) {
  return showGeneralDialog<JoinLookupResult>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Đóng tham gia phòng',
    barrierColor: Colors.black.withValues(alpha: 0.24),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.screenPadding,
                vertical: AppDimensions.space16,
              ),
              child: JoinRoomDialog(
                controller: controller,
                initialCodeOrLink: initialCodeOrLink,
                initialRequirePin: initialRequirePin,
                initialError: initialError,
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Action card tham gia phòng họp theo phong cách frosted glass.
/// Chỉ yêu cầu mã/liên kết phòng và tùy chọn PIN (tự mở ô PIN nếu máy chủ báo cần PIN).
class JoinRoomDialog extends StatefulWidget {
  const JoinRoomDialog({
    super.key,
    required this.controller,
    this.initialCodeOrLink,
    this.initialRequirePin = false,
    this.initialError,
  });

  final RoomController controller;
  final String? initialCodeOrLink;
  final bool initialRequirePin;
  final String? initialError;

  @override
  State<JoinRoomDialog> createState() => _JoinRoomDialogState();
}

class _JoinRoomDialogState extends State<JoinRoomDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  final _pinController = TextEditingController();
  final _pinFocus = FocusNode();

  bool _requirePin = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _codeController = TextEditingController(text: widget.initialCodeOrLink ?? '');
    _requirePin = widget.initialRequirePin;
    _submitError = widget.initialError;
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _codeController.dispose();
    _pinController.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _pasteFromClipboard() async {
    if (widget.controller.submitting) return;
    try {
      final raw = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
      if (!mounted) return;
      if (raw == null || raw.isEmpty) {
        setState(() => _submitError = 'Bộ nhớ tạm đang trống.');
        return;
      }
      setState(() {
        _codeController.text = raw;
        _submitError = null;
      });
    } on PlatformException {
      if (mounted) {
        setState(() => _submitError = 'Không thể đọc bộ nhớ tạm.');
      }
    }
  }

  Future<void> _submit() async {
    if (widget.controller.submitting) return;
    setState(() => _submitError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    try {
      final result = await widget.controller.lookupForJoin(
        rawCodeOrLink: _codeController.text,
        requirePin: _requirePin,
        pin: _pinController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (!_requirePin && RoomController.isPinError(e)) {
        setState(() {
          _requirePin = true;
          _submitError = 'Phòng này yêu cầu mã PIN. Vui lòng nhập PIN 4–6 chữ số.';
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _pinFocus.requestFocus();
        });
        return;
      }
      setState(() => _submitError = RoomController.errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final busy = widget.controller.submitting;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset > 0 ? 8 : 0),
        child: Material(
          color: Colors.transparent,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [
                            tokens.surface.withValues(alpha: 0.86),
                            tokens.background.withValues(alpha: 0.82),
                          ]
                        : [
                            Colors.white.withValues(alpha: 0.88),
                            const Color(0xFFF0F9F5).withValues(alpha: 0.82),
                          ],
                  ),
                  borderRadius: BorderRadius.circular(
                    AppDimensions.radiusLarge,
                  ),
                  border: Border.all(
                    color: isDark
                        ? tokens.border.withValues(alpha: 0.75)
                        : Colors.white.withValues(alpha: 0.85),
                    width: 1.3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Tham gia phòng họp',
                          style: AppTextStyles.userGreetingName.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                        if (_submitError != null) ...[
                          const SizedBox(height: 12),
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
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  size: 18,
                                  color: AppColors.error,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _submitError!,
                                    style: AppTextStyles.caption.copyWith(
                                      color: AppColors.error,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Text(
                          'Mã hoặc liên kết phòng',
                          style: AppTextStyles.cardTitle.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _codeController,
                          enabled: !busy,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: _requirePin
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onFieldSubmitted: (_) {
                            if (!_requirePin) _submit();
                          },
                          style: AppTextStyles.body.copyWith(
                            color: tokens.textPrimary,
                          ),
                          validator: (v) =>
                              RoomController.validateCodeOrLink(v ?? ''),
                          decoration: _fieldDecoration(
                            tokens,
                            isDark: isDark,
                            hintText: 'MMR-… hoặc liên kết tham gia',
                            suffixIcon: IconButton(
                              tooltip: 'Dán từ bộ nhớ tạm',
                              icon: Icon(
                                Icons.content_paste_rounded,
                                size: 19,
                                color: tokens.primary,
                              ),
                              onPressed: busy ? null : _pasteFromClipboard,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Bảo mật',
                          style: AppTextStyles.cardTitle.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _JoinPinToggleButton(
                          active: _requirePin,
                          enabled: !busy,
                          onTap: () => setState(() {
                            _requirePin = !_requirePin;
                            if (!_requirePin) _pinController.clear();
                          }),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          child: _requirePin
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    const SizedBox(height: 14),
                                    Text(
                                      'PIN',
                                      style: AppTextStyles.cardTitle.copyWith(
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _pinController,
                                      focusNode: _pinFocus,
                                      enabled: !busy,
                                      keyboardType: TextInputType.number,
                                      maxLength: 6,
                                      textInputAction: TextInputAction.done,
                                      onFieldSubmitted: (_) => _submit(),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                        LengthLimitingTextInputFormatter(6),
                                      ],
                                      style: AppTextStyles.body.copyWith(
                                        color: tokens.textPrimary,
                                        letterSpacing: 1.5,
                                      ),
                                      validator: (v) =>
                                          RoomController.validatePin(
                                            v ?? '',
                                            requirePin: _requirePin,
                                          ),
                                      decoration: _fieldDecoration(
                                        tokens,
                                        isDark: isDark,
                                        hintText: 'PIN gồm 4–6 chữ số',
                                      ),
                                    ),
                                  ],
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: tokens.textPrimary,
                                side: BorderSide(color: tokens.border),
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 12,
                                ),
                              ),
                              child: const Text('Hủy'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: busy ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: tokens.primaryDark,
                                foregroundColor: Colors.white,
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 22,
                                  vertical: 12,
                                ),
                              ),
                              child: busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Tham gia'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(
    AppColorTokens tokens, {
    required bool isDark,
    required String hintText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      counterText: '',
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: isDark
          ? tokens.surfaceMuted.withValues(alpha: 0.9)
          : Colors.white.withValues(alpha: 0.92),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintStyle: AppTextStyles.body.copyWith(color: tokens.textSecondary),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        borderSide: BorderSide(color: tokens.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        borderSide: BorderSide(color: tokens.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        borderSide: BorderSide(color: tokens.primary, width: 1.5),
      ),
    );
  }
}

class _JoinPinToggleButton extends StatelessWidget {
  const _JoinPinToggleButton({
    required this.active,
    required this.enabled,
    required this.onTap,
  });

  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: active
              ? tokens.mintSoft
              : (isDark
                    ? tokens.surfaceMuted.withValues(alpha: 0.9)
                    : Colors.white.withValues(alpha: 0.9)),
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          border: Border.all(
            color: active ? tokens.primary : tokens.border,
            width: active ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              active ? Icons.lock_rounded : Icons.lock_open_rounded,
              size: 19,
              color: active ? tokens.primaryDark : tokens.textSecondary,
            ),
            const SizedBox(width: 8),
            Text(
              'Phòng có PIN',
              style: AppTextStyles.button.copyWith(
                fontSize: 14,
                color: active ? tokens.primaryDark : tokens.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
