/// Điểm cấu hình chung. Đặt API_BASE_URL khi tích hợp Backend.
abstract final class AppConfig {
  static const name = 'Mini Meeting Room';
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL');
}
