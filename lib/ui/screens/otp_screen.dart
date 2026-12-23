import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controller/auth_controller.dart';
import '../components/app_button.dart';
import '../components/app_text_field.dart';
import '../components/auth_action.dart';
import '../components/auth_layout.dart';
import '../theme/app_colors.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.auth, required this.challenge});

  final AuthController auth;
  final OtpChallenge challenge;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> with AuthAction {
  final _code = TextEditingController();
  final _focus = FocusNode();
  final _form = GlobalKey<FormState>();
  String _password = '';
  late Timer _timer;
  int _seconds = 300, _cooldown = 60;
  bool _resending = false;
  bool _locked = false;
  bool get _reset => widget.challenge.resettingPassword;
  bool get _invalid =>
      errorCode == 'OTP_INVALID' || errorCode == 'OTP_INCOMPLETE';

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _seconds = 300;
    _cooldown = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _seconds = (300 - timer.tick).clamp(0, 300);
        _cooldown = (60 - timer.tick).clamp(0, 60);
      });
      if (_seconds == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _resend() async {
    if (busy || _cooldown > 0) return;
    _resending = true;
    final ok = await submit(() => widget.auth.resend(widget.challenge));
    if (!ok || !mounted) return;
    _resending = false;
    _timer.cancel();
    _code.clear();
    _locked = false;
    _startCountdown();
    _focus.requestFocus();
  }

  Future<void> _verify() async {
    if (busy || _seconds == 0 || _locked) return;
    _resending = false;
    if (_code.text.length != 6) {
      setState(() => errorCode = 'OTP_INCOMPLETE');
      _focus.requestFocus();
      return;
    }
    if (!_form.currentState!.validate()) return;
    final ok = await submit(
      () => widget.auth.confirm(
        widget.challenge,
        _code.text,
        newPassword: _reset ? _password : null,
      ),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    if (errorCode == 'OTP_EXPIRED' || errorCode == 'OTP_LOCKED') {
      _locked = true;
    } else if (_invalid) {
      _focus.requestFocus();
      _code.selection = const TextSelection(baseOffset: 0, extentOffset: 6);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.challenge.email;
    final minutes = (_seconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_seconds % 60).toString().padLeft(2, '0');
    final exhausted = _seconds == 0 || _locked;
    final error = _seconds == 0 && !_resending
        ? 'OTP_EXPIRED'
        : errorCode ?? (exhausted ? 'OTP_EXPIRED' : null);
    return AuthLayout(
      busy: busy,
      icon: _reset ? Icons.verified_user_outlined : Icons.mail_outline_rounded,
      title: _reset ? 'Đặt lại mật khẩu' : 'Xác minh OTP',
      subtitle: _reset
          ? 'Nếu $email thuộc tài khoản đang hoạt động, bạn sẽ nhận được mã khôi phục gồm 6 chữ số.'
          : 'Nhập mã gồm 6 chữ số đã gửi đến $email.',
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _reset ? 'Mã khôi phục' : 'Mã xác minh',
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            _codeField(exhausted),
            const SizedBox(height: 14),
            if (error != null)
              AuthError(
                error,
                title: _resending
                    ? 'Không thể gửi lại mã'
                    : _invalid && !exhausted
                    ? 'Mã xác minh không hợp lệ'
                    : 'Chưa thể xác minh',
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Mã còn hiệu lực trong $minutes:$seconds',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_reset) ...[
              const SizedBox(height: 14),
              AppTextField(
                label: 'Mật khẩu mới',
                hint: 'Nhập mật khẩu mới',
                helper: AuthValidation.requirements,
                password: true,
                enabled: !busy,
                validator: AuthValidation.newPassword,
                onChanged: (value) => _password = value,
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Xác nhận mật khẩu',
                hint: 'Nhập lại mật khẩu mới',
                password: true,
                enabled: !busy,
                validator: (value) =>
                    value != null && value.isNotEmpty && value == _password
                    ? null
                    : 'Mật khẩu xác nhận chưa khớp.',
                onDone: _verify,
              ),
            ],
            const SizedBox(height: 16),
            AppButton(
              label: busy && !_resending
                  ? 'Đang xác minh…'
                  : _reset
                  ? 'Lưu mật khẩu'
                  : _invalid
                  ? 'Thử lại'
                  : 'Xác minh',
              onPressed: exhausted || busy ? null : _verify,
              loading: busy && !_resending,
            ),
            const SizedBox(height: 8),
            Center(
              child: AuthLink(
                label: busy && _resending
                    ? 'Đang gửi…'
                    : _cooldown > 0
                    ? 'Gửi lại mã sau ${_cooldown}s'
                    : 'Gửi lại mã',
                onPressed: busy || _cooldown > 0 ? null : _resend,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // One editable field keeps paste, autofill and backspace working across cells.
  Widget _codeField(bool expired) {
    return SizedBox(
      height: 58,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            label: 'Mã xác minh gồm 6 chữ số',
            child: TextSelectionTheme(
              data: const TextSelectionThemeData(
                selectionColor: Colors.transparent,
              ),
              child: TextField(
                controller: _code,
                focusNode: _focus,
                readOnly: expired || busy,
                keyboardType: TextInputType.number,
                textInputAction: _reset
                    ? TextInputAction.next
                    : TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                style: const TextStyle(color: Colors.transparent),
                decoration: null,
                showCursor: false,
                onTap: () {
                  _code.selection = TextSelection(
                    baseOffset: _invalid && _code.text.length == 6
                        ? 0
                        : _code.text.length,
                    extentOffset: _code.text.length,
                  );
                },
                onChanged: (_) => setState(() {
                  _resending = false;
                  errorCode = null;
                }),
                onSubmitted: _reset ? null : (_) => _verify(),
              ),
            ),
          ),
          IgnorePointer(
            child: ExcludeSemantics(
              child: ListenableBuilder(
                listenable: _focus,
                builder: (context, _) => Row(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < 6; i++)
                      Expanded(child: _cell(i, _invalid || expired)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cell(int index, bool error) {
    final filled = index < _code.text.length;
    final active = _focus.hasFocus && index == _code.text.length;
    final border = active ? AppColors.primary : AppColors.border;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: error ? AppColors.error : border),
      ),
      child: Text(
        filled ? _code.text[index] : '·',
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: filled ? AppColors.ink : AppColors.muted,
        ),
      ),
    );
  }
}
