import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.hint,
    required this.validator,
    this.controller,
    this.onChanged,
    this.onDone,
    this.errorText,
    this.enabled = true,
    this.password = false,
    this.keyboardType,
    this.inputFormatters,
    this.capitalization = TextCapitalization.none,
    this.autofillHints,
    this.helper,
  });

  final String label;
  final String hint;
  final FormFieldValidator<String> validator;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onDone;
  final String? errorText;
  final bool enabled;
  final bool password;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization capitalization;
  final Iterable<String>? autofillHints;
  final String? helper;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _visible = false;

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color),
  );

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 360;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.label,
          style: TextStyle(
            fontSize: compact ? 13 : 14.5,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
            letterSpacing: 0,
          ),
        ),
        SizedBox(height: compact ? 6 : 8),
        Semantics(
          label: widget.label,
          child: TextFormField(
            controller: widget.controller,
            autofillHints: widget.autofillHints,
            enabled: widget.enabled,
            validator: widget.validator,
            forceErrorText: widget.errorText,
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            onChanged: widget.onChanged,
            onFieldSubmitted: widget.onDone == null
                ? null
                : (_) => widget.onDone!(),
            textInputAction: widget.onDone == null
                ? TextInputAction.next
                : TextInputAction.done,
            keyboardType:
                widget.keyboardType ??
                (widget.password
                    ? TextInputType.visiblePassword
                    : TextInputType.text),
            textCapitalization: widget.capitalization,
            inputFormatters: widget.inputFormatters,
            obscureText: widget.password && (!_visible || !widget.enabled),
            autocorrect: false,
            enableSuggestions: !widget.password,
            style: TextStyle(
              fontSize: compact ? 13 : 14.5,
              color: AppColors.ink,
              height: 1.4,
              letterSpacing: 0,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: widget.hint,
              helperText: widget.helper,
              helperMaxLines: 4,
              helperStyle: const TextStyle(
                color: AppColors.muted,
                fontSize: 12.5,
                height: 1.4,
              ),
              hintStyle: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w400,
              ),
              contentPadding: EdgeInsets.symmetric(
                horizontal: compact ? 12 : 15,
                vertical: compact ? 12 : 14,
              ),
              suffixIconConstraints: const BoxConstraints(
                minWidth: 44,
                minHeight: 44,
              ),
              isDense: true,
              border: _border(AppColors.border),
              enabledBorder: _border(AppColors.border),
              disabledBorder: _border(AppColors.border),
              focusedBorder: _border(AppColors.primary),
              errorBorder: _border(const Color(0xFFE24A51)),
              focusedErrorBorder: _border(AppColors.error),
              errorStyle: const TextStyle(
                color: AppColors.error,
                fontSize: 12.5,
                height: 1.35,
              ),
              errorMaxLines: 3,
              suffixIcon: widget.password
                  ? IconButton(
                      tooltip: _visible ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
                      icon: Icon(
                        _visible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      color: AppColors.muted,
                      visualDensity: compact
                          ? VisualDensity.compact
                          : VisualDensity.standard,
                      iconSize: 20,
                      onPressed: widget.enabled
                          ? () => setState(() => _visible = !_visible)
                          : null,
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}
