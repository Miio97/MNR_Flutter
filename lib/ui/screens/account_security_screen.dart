import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controller/account_controller.dart';
import '../../controller/auth_controller.dart';
import '../components/account_widgets.dart';
import '../components/app_button.dart';
import '../components/app_text_field.dart';
import '../components/auth_action.dart';
import '../theme/app_theme.dart';

/// Các thao tác bảo mật có phiên, dùng đúng email đã lưu trong hồ sơ.
class AccountSecurityScreen extends StatefulWidget {
  const AccountSecurityScreen({
    super.key,
    required this.account,
    this.verifyEmail = false,
  });

  final AccountController account;
  final bool verifyEmail;

  @override
  State<AccountSecurityScreen> createState() => _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends State<AccountSecurityScreen>
    with AuthAction {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _otp = TextEditingController();
  bool _reset = false;
  bool _enterCode = false;
  bool _sending = false;
  Timer? _timer;
  int _wait = 0;

  bool get _needsCode => widget.verifyEmail || _reset;
  String get _title => widget.verifyEmail
      ? 'Xác minh email'
      : _reset
      ? 'Đặt lại mật khẩu'
      : 'Đổi mật khẩu';

  @override
  void dispose() {
    _timer?.cancel();
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    _otp.dispose();
    super.dispose();
  }

  void _toggleReset() {
    FocusScope.of(context).unfocus();
    _timer?.cancel();
    _form.currentState?.reset();
    _current.clear();
    _password.clear();
    _confirm.clear();
    _otp.clear();
    setState(() {
      _reset = !_reset;
      _enterCode = false;
      _wait = 0;
      errorCode = null;
    });
  }

  Future<void> _sendCode() async {
    if (busy || _wait > 0) return;
    _sending = true;
    final ok = await submit(
      widget.verifyEmail
          ? widget.account.requestEmailVerification
          : widget.account.requestPasswordReset,
    );
    if (!mounted) return;
    _sending = false;
    // Khi mở lại màn hình trong thời gian chờ, người dùng vẫn có thể nhập mã cũ.
    if (!ok && errorCode != 'OTP_COOLDOWN') return;
    if (ok) _otp.clear();
    setState(() {
      _enterCode = true;
      _wait = 60;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _wait = (60 - timer.tick).clamp(0, 60));
      if (_wait == 0) timer.cancel();
    });
  }

  Future<void> _save() async {
    if (busy || !_form.currentState!.validate()) return;
    final account = widget.account;
    final ok = await submit(() {
      if (widget.verifyEmail) return account.verifyEmail(_otp.text);
      if (_reset) {
        return account.resetPassword(otp: _otp.text, password: _password.text);
      }
      return account.changePassword(
        password: _current.text,
        newPassword: _password.text,
      );
    });
    if (!mounted) return;
    if (!ok) {
      if (errorCode == 'OTP_LOCKED' || errorCode == 'OTP_EXPIRED') {
        setState(() => _enterCode = false);
      }
      return;
    }
    accountMessage(
      context,
      widget.verifyEmail
          ? 'Đã xác minh email.'
          : 'Đã cập nhật mật khẩu và đăng xuất các thiết bị khác.',
    );
    Navigator.pop(context);
  }

  Future<void> _verifyMailbox() async {
    FocusScope.of(context).unfocus();
    clearError();
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AccountSecurityScreen(account: widget.account, verifyEmail: true),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final email = widget.account.email;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: colors.background,
          foregroundColor: colors.textPrimary,
          surfaceTintColor: Colors.transparent,
          title: Text(_title, style: AppTextStyles.sectionTitle),
          leading: IconButton(
            tooltip: 'Quay lại',
            onPressed: busy ? null : () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                child: _fields(colors, email),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fields(AppColorTokens colors, String email) {
    final verified = widget.account.user?.emailVerified == true;
    final canSend = AuthValidation.email(email) == null;
    final request = _needsCode && !_enterCode;
    final label = switch ((request, widget.verifyEmail)) {
      (true, _) when _wait > 0 => 'Gửi lại mã sau ${_wait}s',
      (true, true) => 'Gửi mã xác minh',
      (true, false) => 'Gửi mã khôi phục',
      (false, true) => 'Xác minh',
      (false, false) => 'Lưu mật khẩu',
    };
    return Form(
      key: _form,
      onChanged: clearError,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _summary(colors, email, verified, canSend),
          const SizedBox(height: 20),
          if (!_needsCode) ...[
            AppTextField(
              label: 'Mật khẩu hiện tại',
              hint: 'Nhập mật khẩu hiện tại',
              controller: _current,
              password: true,
              enabled: !busy,
              autofillHints: const [AutofillHints.password],
              validator: AuthValidation.password,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: busy ? null : _toggleReset,
                child: const Text('Quên mật khẩu?'),
              ),
            ),
          ],
          if (_enterCode) ...[
            AppTextField(
              label: 'Mã xác minh',
              hint: 'Nhập 6 chữ số',
              controller: _otp,
              enabled: !busy,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              autofillHints: const [AutofillHints.oneTimeCode],
              validator: (text) =>
                  text?.length == 6 ? null : 'Vui lòng nhập đủ 6 chữ số.',
              onDone: widget.verifyEmail ? _save : null,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: busy || _wait > 0 ? null : _sendCode,
                child: Text(
                  _wait > 0
                      ? 'Gửi lại mã sau ${_wait}s'
                      : _sending
                      ? 'Đang gửi…'
                      : 'Gửi lại mã',
                ),
              ),
            ),
          ],
          if (!widget.verifyEmail && !request) ..._newPasswordFields(),
          if (errorCode != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  errorCode == 'VALIDATION_ERROR' && !_needsCode && !verified
                      ? 'Vui lòng xác minh email trong Hồ sơ trước khi đổi mật khẩu.'
                      : accountError(errorCode!),
                  style: AppTextStyles.body.copyWith(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFFFFA5A1)
                        : AppColors.error,
                  ),
                ),
              ),
            ),
          if (!_needsCode || canSend)
            AppButton(
              label: label,
              loading: busy && (request || !_sending),
              onPressed: busy || (request && _wait > 0)
                  ? null
                  : request
                  ? _sendCode
                  : _save,
            ),
          if (_reset)
            TextButton(
              onPressed: busy ? null : _toggleReset,
              child: const Text('Dùng mật khẩu hiện tại'),
            ),
        ],
      ),
    );
  }

  Widget _summary(
    AppColorTokens colors,
    String email,
    bool verified,
    bool canSend,
  ) {
    final details = _needsCode
        ? !canSend
              ? 'Hãy lưu email hợp lệ trong Hồ sơ trước khi yêu cầu mã.'
              : _enterCode
              ? 'Nhập mã gồm 6 chữ số gửi đến $email. Mã có hiệu lực trong 5 phút.'
              : 'MiniMeeting sẽ gửi mã gồm 6 chữ số đến $email.'
        : 'Sau khi đổi mật khẩu, chỉ thiết bị này giữ phiên đăng nhập.';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.mintSoft,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            _needsCode ? Icons.mark_email_read_outlined : Icons.shield_outlined,
            color: colors.primary,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  details,
                  style: AppTextStyles.body.copyWith(color: colors.textPrimary),
                ),
                if (!verified && !_needsCode && canSend)
                  TextButton(
                    onPressed: busy ? null : _verifyMailbox,
                    child: const Text('Xác minh email'),
                  ),
                if (_reset && _enterCode) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Các thiết bị khác sẽ đăng xuất sau khi đặt lại mật khẩu.',
                    style: AppTextStyles.cardSubtitle.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _newPasswordFields() => [
    AppTextField(
      label: 'Mật khẩu mới',
      hint: 'Nhập mật khẩu mới',
      controller: _password,
      password: true,
      enabled: !busy,
      helper: AuthValidation.requirements,
      autofillHints: const [AutofillHints.newPassword],
      validator: (value) =>
          !_reset && value != null && value.isNotEmpty && value == _current.text
          ? 'Mật khẩu mới phải khác mật khẩu hiện tại.'
          : AuthValidation.newPassword(value),
    ),
    const SizedBox(height: 14),
    AppTextField(
      label: 'Xác nhận mật khẩu',
      hint: 'Nhập lại mật khẩu mới',
      controller: _confirm,
      password: true,
      enabled: !busy,
      autofillHints: const [AutofillHints.newPassword],
      validator: (value) =>
          value != null && value.isNotEmpty && value == _password.text
          ? null
          : 'Mật khẩu xác nhận chưa khớp.',
      onDone: _save,
    ),
    const SizedBox(height: 20),
  ];
}
