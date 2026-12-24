import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../api/room_api.dart';
import '../../controller/room_controller.dart';
import '../components/email_chip_input.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Mở thẻ tạo phòng mới dạng frosted-glass nổi giữa màn hình, làm mờ nền Trang chủ.
Future<CreateRoomFlowResult?> showCreateRoomDialog(
  BuildContext context, {
  required RoomController controller,
}) {
  return showGeneralDialog<CreateRoomFlowResult>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Đóng tạo phòng mới',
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
              child: CreateRoomDialog(controller: controller),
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

/// Action card tạo phòng họp mới theo phong cách frosted glass.
class CreateRoomDialog extends StatefulWidget {
  const CreateRoomDialog({super.key, required this.controller});

  final RoomController controller;

  @override
  State<CreateRoomDialog> createState() => _CreateRoomDialogState();
}

class _CreateRoomDialogState extends State<CreateRoomDialog> {
  final _formKey = GlobalKey<FormState>();
  final _emailKey = GlobalKey<EmailChipInputState>();
  final _nameController = TextEditingController();
  final _pinController = TextEditingController();

  List<String> _emails = const [];
  bool _requirePin = false;
  String? _selectedRoomType;
  String? _emailError;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    if (widget.controller.roomTypes.isEmpty) {
      widget.controller.loadRoomTypes();
    } else {
      _selectedRoomType = widget.controller.roomTypes.first.code;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _nameController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (_selectedRoomType == null && widget.controller.roomTypes.isNotEmpty) {
      _selectedRoomType = widget.controller.roomTypes.first.code;
    }
    setState(() {});
  }

  Future<void> _submit() async {
    if (widget.controller.submitting) return;
    final committedEmails = _emailKey.currentState?.commitPending() ?? _emails;
    final emailErr = RoomController.validateInviteEmails(committedEmails);
    final formValid = _formKey.currentState?.validate() ?? false;

    setState(() {
      _emails = committedEmails;
      _emailError = emailErr;
      _submitError = null;
    });

    if (!formValid || emailErr != null) return;

    final roomType =
        _selectedRoomType ??
        (widget.controller.roomTypes.isNotEmpty
            ? widget.controller.roomTypes.first.code
            : 'MEETING');

    try {
      final result = await widget.controller.createAndEnter(
        name: _nameController.text,
        roomType: roomType,
        requirePin: _requirePin,
        pin: _pinController.text,
        inviteEmails: committedEmails,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitError = RoomController.errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final busy = widget.controller.submitting;
    final types = widget.controller.roomTypes;
    final selectedType =
        _selectedRoomType ?? (types.isNotEmpty ? types.first.code : null);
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
                          'Tạo phòng mới',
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
                          'Tên phòng',
                          style: AppTextStyles.cardTitle.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _nameController,
                          enabled: !busy,
                          maxLength: 100,
                          textInputAction: TextInputAction.next,
                          style: AppTextStyles.body.copyWith(
                            color: tokens.textPrimary,
                          ),
                          validator: (v) => RoomController.validateName(v ?? ''),
                          decoration: _fieldDecoration(
                            tokens,
                            isDark: isDark,
                            hintText: 'Ví dụ: Họp nhóm sản phẩm',
                          ),
                        ),
                        const SizedBox(height: 14),
                        EmailChipInput(
                          key: _emailKey,
                          emails: _emails,
                          enabled: !busy,
                          errorText: _emailError,
                          onChanged: (next) => setState(() {
                            _emails = next;
                            _emailError = null;
                          }),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Bảo mật',
                          style: AppTextStyles.cardTitle.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _PinToggleButton(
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
                                      enabled: !busy,
                                      keyboardType: TextInputType.number,
                                      maxLength: 6,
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
                        const SizedBox(height: 16),
                        Text(
                          'Loại phòng',
                          style: AppTextStyles.cardTitle.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _RoomTypeDropdown(
                          types: types,
                          selectedCode: selectedType,
                          loading: widget.controller.loadingTypes,
                          enabled: !busy,
                          onChanged: (code) =>
                              setState(() => _selectedRoomType = code),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                'Mã phòng được máy chủ tạo tự động.',
                                style: AppTextStyles.caption.copyWith(
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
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
                                  horizontal: 20,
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
                                  : const Text('Tạo phòng'),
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
  }) {
    return InputDecoration(
      hintText: hintText,
      counterText: '',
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

class _PinToggleButton extends StatelessWidget {
  const _PinToggleButton({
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
              'Yêu cầu PIN',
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

class _RoomTypeDropdown extends StatelessWidget {
  const _RoomTypeDropdown({
    required this.types,
    required this.selectedCode,
    required this.loading,
    required this.enabled,
    required this.onChanged,
  });

  final List<RoomTypeOption> types;
  final String? selectedCode;
  final bool loading;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (loading && types.isEmpty) {
      return Container(
        height: 52,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: isDark
              ? tokens.surfaceMuted.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          border: Border.all(color: tokens.border),
        ),
        child: const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    return DropdownButtonFormField<String>(
      initialValue: selectedCode,
      isExpanded: true,
      onChanged: enabled ? onChanged : null,
      dropdownColor: tokens.surface,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
      decoration: InputDecoration(
        filled: true,
        fillColor: isDark
            ? tokens.surfaceMuted.withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.92),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 10,
        ),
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
      ),
      items: [
        for (final type in types)
          DropdownMenuItem<String>(
            value: type.code,
            child: Row(
              children: [
                // Ô màu đơn sắc 28×28 làm chỗ trống tạm thay icon loại phòng.
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Color(type.colorValue),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    type.label,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.body.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
