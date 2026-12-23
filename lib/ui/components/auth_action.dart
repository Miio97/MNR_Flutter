import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import 'auth_layout.dart';

/// Progress and errors belong to the route that submitted the form.
mixin AuthAction<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? errorCode;

  void clearError() {
    if (errorCode != null) setState(() => errorCode = null);
  }

  Future<bool> submit(Future<void> Function() action) async {
    if (busy) return false;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      errorCode = null;
    });
    try {
      await action();
      return mounted;
    } on ApiException catch (e) {
      if (mounted) errorCode = e.code;
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class AuthError extends StatelessWidget {
  const AuthError(this.code, {super.key, this.title = 'Không thể hoàn tất'});

  final String? code;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (code == null) return const SizedBox.shrink();
    final message = switch (code) {
      'INVALID_CREDENTIALS' =>
        'Tên đăng nhập hoặc mật khẩu chưa đúng. Vui lòng thử lại.',
      'USERNAME_TAKEN' => 'Tên đăng nhập đã được sử dụng. Hãy chọn tên khác.',
      'EMAIL_TAKEN' =>
        'Email đã được sử dụng. Bạn có thể đăng nhập hoặc khôi phục mật khẩu.',
      'VALIDATION_ERROR' => 'Vui lòng kiểm tra lại thông tin đã nhập.',
      'SESSION_LIMIT' => 'Tài khoản đã đạt giới hạn phiên đăng nhập.',
      'SESSION_INVALID' || 'SESSION_EXPIRED' || 'SESSION_REVOKED' =>
        'Phiên đã hết hiệu lực. Vui lòng đăng nhập lại bằng mật khẩu.',
      'OTP_INCOMPLETE' => 'Vui lòng nhập đủ 6 chữ số.',
      'OTP_INVALID' => 'Mã chưa đúng hoặc không còn hiệu lực. Kiểm tra mã mới nhất trong email.',
      'OTP_LOCKED' => 'Bạn đã nhập sai 5 lần. Hãy yêu cầu mã mới.',
      'OTP_EXPIRED' => 'Mã đã hết hạn. Hãy yêu cầu mã mới.',
      'OTP_COOLDOWN' =>
        'Chờ ít nhất 60 giây giữa các lần gửi. Mỗi giờ được gửi tối đa 5 lần.',
      'OTP_UNAVAILABLE' ||
      'MAIL_UNAVAILABLE' => 'Chưa thể gửi mã xác minh. Vui lòng thử lại sau.',
      'RATE_LIMIT' ||
      'HTTP_429' => 'Bạn đã gửi quá nhiều yêu cầu. Vui lòng thử lại sau.',
      'TIMEOUT' => 'Máy chủ chưa phản hồi. Kiểm tra kết quả trước khi thử lại.',
      'TLS_ERROR' => 'Không xác minh được chứng chỉ của máy chủ.',
      'NETWORK_ERROR' || 'CONNECTION_CLOSED' =>
        'Không kết nối được với máy chủ. Kiểm tra mạng và thử lại.',
      'STORAGE_ERROR' || 'STORAGE_OR_RESPONSE_ERROR' =>
        'Không truy cập được phiên đã lưu trên thiết bị.',
      'INVALID_RESPONSE' || 'INVALID_SESSION_RESPONSE' =>
        'Phản hồi xác thực của máy chủ không hợp lệ.',
      'MAINTENANCE' => 'Hệ thống đang bảo trì. Vui lòng thử lại sau.',
      _ => 'Dịch vụ hiện không khả dụng. Vui lòng thử lại sau.',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AuthNotice(title: title, message: message),
    );
  }
}
