import 'package:material_ui/material_ui.dart';

import '../../controller/auth_controller.dart';
import '../../services/session_service.dart';
import '../components/app_button.dart';
import '../components/app_text_field.dart';
import '../components/auth_action.dart';
import '../components/auth_layout.dart';
import '../theme/app_colors.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';
import 'saved_accounts_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.session});

  final SessionService session;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with AuthAction {
  late final _auth = AuthController(widget.session);
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _remember = false;
  bool _hideRestoreError = false;
  bool _leaving = false;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (busy || !_form.currentState!.validate()) return;
    _leaving = false;
    widget.session.cancelRestoreRetry();
    final ok = await submit(
      () => _auth.login(
        username: _username.text,
        password: _password.text,
        remember: _remember,
      ),
    );
    if (ok) {
      _password.clear();
      _hideRestoreError = false;
    }
  }

  void _edited() {
    widget.session.cancelRestoreRetry();
    if (!_hideRestoreError) setState(() => _hideRestoreError = true);
    clearError();
  }

  Future<void> _open(Widget page, {String? message}) async {
    widget.session.cancelRestoreRetry();
    FocusScope.of(context).unfocus();
    final username = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (!mounted || username == null) return;
    _form.currentState?.reset();
    _username.text = username;
    _password.clear();
    _edited();
    _hideRestoreError = !widget.session.signedIn;
    setState(() => _remember = false);
    if (message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _choose() => _open(SavedAccountsScreen(auth: _auth));

  Future<void> _leave({required bool keepSaved}) async {
    _leaving = true;
    _username.clear();
    _password.clear();
    _remember = false;
    _hideRestoreError = true;
    final ok = await submit(keepSaved ? _auth.switchAccount : _auth.logout);
    if (!mounted) return;
    if (ok) _leaving = false;
    if (ok && keepSaved) await _choose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final user = session.user;
    if (user != null) {
      return AuthLayout(
        showBack: false,
        icon: Icons.check_circle_outline_rounded,
        title: 'Đăng nhập thành công',
        subtitle: 'Xin chào, ${user.displayName}!',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (session.remembered) ...[
              const Text(
                'Đổi tài khoản để giữ phiên đã lưu trên thiết bị. Đăng xuất sẽ bỏ lưu tài khoản này.',
                style: TextStyle(color: AppColors.muted, height: 1.5),
              ),
              const SizedBox(height: 18),
              AppButton(
                label: 'Đổi tài khoản',
                icon: Icons.switch_account_outlined,
                onPressed: busy ? null : () => _leave(keepSaved: true),
              ),
              const SizedBox(height: 12),
            ],
            AppButton(
              label: 'Đăng xuất',
              secondary: session.remembered,
              onPressed: busy ? null : () => _leave(keepSaved: false),
            ),
          ],
        ),
      );
    }
    if (session.restoring) {
      return const AuthLayout(
        showBack: false,
        icon: Icons.videocam_outlined,
        title: 'Chào mừng trở lại',
        subtitle: 'Đang xác minh phiên đăng nhập…',
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final compact = MediaQuery.sizeOf(context).width < 360;
    final restoreError = _hideRestoreError ? null : session.lastError?.code;
    return AuthLayout(
      showBack: false,
      icon: Icons.videocam_outlined,
      title: 'Chào mừng trở lại',
      subtitle: 'Đăng nhập để bắt đầu cuộc họp hoặc kết nối với đồng đội.',
      footer: AuthLink(
        label: 'Chưa có tài khoản? Đăng ký',
        onPressed: busy
            ? null
            : () => _open(
                RegisterScreen(auth: _auth),
                message: 'Tạo tài khoản thành công. Hãy đăng nhập bằng mật khẩu của bạn.',
              ),
      ),
      child: Form(
        key: _form,
        onChanged: _edited,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthError(
              errorCode ?? restoreError,
              title: _leaving
                  ? 'Chưa thể xác nhận kết thúc phiên'
                  : errorCode == null
                  ? 'Không thể khôi phục phiên'
                  : 'Không thể đăng nhập',
            ),
            AppTextField(
              label: 'Tên đăng nhập',
              hint: 'Nhập tên đăng nhập',
              controller: _username,
              autofillHints: const [AutofillHints.username],
              enabled: !busy,
              validator: AuthValidation.username,
            ),
            SizedBox(height: compact ? 12 : 16),
            AppTextField(
              label: 'Mật khẩu',
              hint: 'Nhập mật khẩu',
              password: true,
              controller: _password,
              autofillHints: const [AutofillHints.password],
              enabled: !busy,
              validator: AuthValidation.password,
              onDone: _login,
            ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MergeSemantics(
                  child: InkWell(
                    onTap: busy
                        ? null
                        : () => setState(() => _remember = !_remember),
                    borderRadius: BorderRadius.circular(12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _remember,
                          visualDensity: VisualDensity.compact,
                          onChanged: busy
                              ? null
                              : (v) => setState(() => _remember = v!),
                        ),
                        const Flexible(
                          child: Text(
                            'Lưu tài khoản',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.ink,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AuthLink(
                  label: 'Quên mật khẩu?',
                  onPressed: busy
                      ? null
                      : () => _open(
                          ForgotPasswordScreen(auth: _auth),
                          message: 'Đã đặt lại mật khẩu. Hãy đăng nhập bằng mật khẩu mới.',
                        ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppButton(
              label: busy
                  ? (_leaving ? 'Vui lòng chờ…' : 'Đang đăng nhập…')
                  : 'Đăng nhập',
              onPressed: _login,
              loading: busy,
            ),
            const SizedBox(height: 14),
            AppButton(
              label: 'Dùng tài khoản đã lưu',
              secondary: true,
              icon: Icons.person_outline_rounded,
              onPressed: busy ? null : _choose,
            ),
          ],
        ),
      ),
    );
  }
}
