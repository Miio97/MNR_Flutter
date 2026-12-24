import 'package:material_ui/material_ui.dart';

import '../../controller/room_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Ô nhập nhiều địa chỉ email dạng chip.
/// Tự tách chip khi nhập dấu phẩy, chấm phẩy, khoảng trắng hoặc nhấn Enter.
class EmailChipInput extends StatefulWidget {
  const EmailChipInput({
    super.key,
    required this.emails,
    required this.onChanged,
    this.hintText = 'Mời qua email (tùy chọn)',
    this.helperText =
        'Tối đa 100 email, cách nhau bằng dấu phẩy, chấm phẩy, khoảng trắng hoặc xuống dòng.',
    this.errorText,
    this.enabled = true,
  });

  final List<String> emails;
  final ValueChanged<List<String>> onChanged;
  final String hintText;
  final String? helperText;
  final String? errorText;
  final bool enabled;

  @override
  State<EmailChipInput> createState() => EmailChipInputState();
}

class EmailChipInputState extends State<EmailChipInput> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _focused = false;

  static final RegExp _separator = RegExp(r'[,;\s]+');

  @override
  void initState() {
    super.initState();
    _focus.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focus.removeListener(_handleFocusChange);
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_focused != _focus.hasFocus) {
      setState(() => _focused = _focus.hasFocus);
    }
    if (!_focus.hasFocus) {
      commitPending();
    }
  }

  /// Chuyển phần chữ đang gõ dở (nếu có) thành chip email.
  List<String> commitPending() {
    final text = _input.text.trim();
    if (text.isEmpty) return widget.emails;
    final parts = text
        .split(_separator)
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    _input.clear();
    return _addEmails(parts);
  }

  void _onTextChanged(String value) {
    if (!value.contains(_separator)) return;
    final endsWithSep = _separator.hasMatch(value[value.length - 1]);
    final segments = value.split(_separator);
    final toCommit = endsWithSep
        ? segments
        : segments.sublist(0, segments.length - 1);
    final remainder = endsWithSep ? '' : segments.last;

    _addEmails(toCommit.map((e) => e.trim()).where((e) => e.isNotEmpty));
    _input.value = TextEditingValue(
      text: remainder,
      selection: TextSelection.collapsed(offset: remainder.length),
    );
  }

  List<String> _addEmails(Iterable<String> additions) {
    final existingKeys = widget.emails.map((e) => e.toLowerCase()).toSet();
    final next = List<String>.from(widget.emails);
    bool changed = false;

    for (final raw in additions) {
      if (next.length >= RoomController.maxInviteEmails) break;
      final key = raw.toLowerCase();
      if (existingKeys.add(key)) {
        next.add(raw);
        changed = true;
      }
    }
    if (changed) {
      widget.onChanged(List.unmodifiable(next));
    }
    return next;
  }

  void _removeAt(int index) {
    if (!widget.enabled) return;
    final next = List<String>.from(widget.emails)..removeAt(index);
    widget.onChanged(List.unmodifiable(next));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasInvalid = widget.emails.any((e) => !RoomController.isValidEmail(e));
    final effectiveError =
        widget.errorText ??
        (hasInvalid ? 'Một số email chưa đúng định dạng (tô đỏ).' : null);

    final borderColor = effectiveError != null
        ? AppColors.error
        : _focused
        ? tokens.primary
        : tokens.border;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? () => _focus.requestFocus() : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? tokens.surfaceMuted.withValues(alpha: 0.9)
                  : Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
              border: Border.all(
                color: borderColor,
                width: _focused || effectiveError != null ? 1.5 : 1,
              ),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (int i = 0; i < widget.emails.length; i++)
                  _EmailChip(
                    email: widget.emails[i],
                    valid: RoomController.isValidEmail(widget.emails[i]),
                    enabled: widget.enabled,
                    onRemove: () => _removeAt(i),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 120),
                  child: IntrinsicWidth(
                    child: TextField(
                      controller: _input,
                      focusNode: _focus,
                      enabled: widget.enabled,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: AppTextStyles.body.copyWith(
                        color: tokens.textPrimary,
                      ),
                      onChanged: _onTextChanged,
                      onSubmitted: (_) {
                        commitPending();
                        _focus.requestFocus();
                      },
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        hintText: widget.emails.isEmpty
                            ? widget.hintText
                            : 'Thêm email…',
                        hintStyle: AppTextStyles.body.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (effectiveError != null) ...[
          const SizedBox(height: 6),
          Text(
            effectiveError,
            style: AppTextStyles.caption.copyWith(color: AppColors.error),
          ),
        ] else if (widget.helperText != null) ...[
          const SizedBox(height: 6),
          Text(
            widget.helperText!,
            style: AppTextStyles.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _EmailChip extends StatelessWidget {
  const _EmailChip({
    required this.email,
    required this.valid,
    required this.enabled,
    required this.onRemove,
  });

  final String email;
  final bool valid;
  final bool enabled;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final bg = valid
        ? tokens.mintSoft.withValues(alpha: 0.75)
        : dangerTint;
    final fg = valid ? tokens.textPrimary : AppColors.error;
    final border = valid ? tokens.mintBorder : AppColors.error.withValues(alpha: 0.55);

    return Container(
      constraints: const BoxConstraints(maxWidth: 230),
      padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            valid ? Icons.mail_outline_rounded : Icons.error_outline_rounded,
            size: 15,
            color: valid ? tokens.primary : AppColors.error,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 2),
          InkWell(
            onTap: enabled ? onRemove : null,
            borderRadius: BorderRadius.circular(99),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                Icons.close_rounded,
                size: 15,
                color: valid ? tokens.textSecondary : AppColors.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
