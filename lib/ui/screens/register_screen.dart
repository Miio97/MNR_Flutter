import 'package:material_ui/material_ui.dart';

import '../../controller/auth_controller.dart';
import '../components/app_button.dart';
import '../components/app_text_field.dart';
import '../components/auth_action.dart';
import '../components/auth_layout.dart';
import 'otp_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with AuthAction {
  final _form = GlobalKey<FormState>();
  String _username = '', _name = '', _email = '', _password = '';

  Future<void> _register() async {
    if (busy || !_form.currentState!.validate()) return;
    OtpChallenge? challenge;
    final ok = await submit(() async {
      challenge = await widget.auth.register(
        username: _username,
        password: _password,
        displayName: _name,
        email: _email,
      );
    });
    if (!mounted || !ok) return;
    if (challenge != null) {
      final verified = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => OtpScreen(auth: widget.auth, challenge: challenge!),
        ),
      );
      if (!mounted || verified != true) return;
    }
    Navigator.pop(context, _username);
  }

  @override
  Widget build(BuildContext context) => AuthLayout(
    busy: busy,
    icon: Icons.person_outline_rounded,
    title: 'Tạo tài khoản',
    subtitle:
        'Dùng tên đăng nhập để vào MiniMeeting và email để nhận mã xác minh.',
    child: Form(
      key: _form,
      onChanged: clearError,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthError(errorCode, title: 'Không thể tạo tài khoản'),
          AppTextField(
            label: 'Họ và tên',
            hint: 'Nguyễn Minh Anh',
            enabled: !busy,
            capitalization: TextCapitalization.words,
            validator: AuthValidation.displayName,
            onChanged: (value) => _name = value,
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Tên đăng nhập',
            hint: 'Không chứa khoảng trắng',
            enabled: !busy,
            validator: AuthValidation.newUsername,
            onChanged: (value) => _username = value,
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Email',
            hint: 'ban@vidu.vn',
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            validator: AuthValidation.email,
            onChanged: (value) => _email = value,
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Mật khẩu',
            hint: 'Tạo mật khẩu',
            helper: AuthValidation.requirements,
            enabled: !busy,
            password: true,
            validator: AuthValidation.newPassword,
            onChanged: (value) => _password = value,
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Xác nhận mật khẩu',
            hint: 'Nhập lại mật khẩu',
            enabled: !busy,
            password: true,
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Vui lòng xác nhận mật khẩu.';
              }
              return value == _password ? null : 'Mật khẩu xác nhận chưa khớp.';
            },
            onDone: _register,
          ),
          const SizedBox(height: 18),
          AppButton(
            label: busy ? 'Đang tạo tài khoản…' : 'Tạo tài khoản',
            onPressed: _register,
            loading: busy,
          ),
          const SizedBox(height: 8),
          AuthLink(
            label: 'Đã có tài khoản? Đăng nhập',
            onPressed: busy ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    ),
  );
}
