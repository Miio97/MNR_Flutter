import 'package:material_ui/material_ui.dart';

import '../../controller/auth_controller.dart';
import '../components/app_button.dart';
import '../components/app_text_field.dart';
import '../components/auth_action.dart';
import '../components/auth_layout.dart';
import 'otp_screen.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen>
    with AuthAction {
  final _form = GlobalKey<FormState>();
  String _email = '';

  Future<void> _request() async {
    if (busy || !_form.currentState!.validate()) return;
    late final OtpChallenge challenge;
    final ok = await submit(() async {
      challenge = await widget.auth.requestPasswordReset(_email);
    });
    if (!mounted || !ok) return;
    final finished = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OtpScreen(auth: widget.auth, challenge: challenge),
      ),
    );
    // A reset response never discloses the username for this address.
    if (mounted && finished == true) Navigator.pop(context, '');
  }

  @override
  Widget build(BuildContext context) => AuthLayout(
    busy: busy,
    icon: Icons.lock_outline_rounded,
    title: 'Quên mật khẩu?',
    subtitle: 'Nhập email đã đăng ký để nhận mã khôi phục mật khẩu.',
    child: Form(
      key: _form,
      onChanged: clearError,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthError(errorCode, title: 'Không thể yêu cầu mã'),
          AppTextField(
            label: 'Email',
            hint: 'ban@vidu.vn',
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            validator: AuthValidation.email,
            onChanged: (value) => _email = value,
            onDone: _request,
          ),
          const SizedBox(height: 20),
          AppButton(
            label: busy ? 'Đang gửi yêu cầu…' : 'Gửi mã khôi phục',
            onPressed: _request,
            loading: busy,
          ),
          const SizedBox(height: 8),
          AuthLink(
            label: 'Quay lại đăng nhập',
            onPressed: busy ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    ),
  );
}
