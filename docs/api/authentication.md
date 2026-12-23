# Xác thực, đăng ký và khôi phục mật khẩu

[Chỉ mục](README.md) · [Đặc tả HTTPS](openapi.yaml) · [Hồ sơ và avatar](account.md)

Mọi lệnh dưới đây dùng `POST /api/v1/auth`, `Content-Type: application/json`. Body là object có `action` viết hoa. Backend xóa trường `token` trong JSON rồi lấy token từ `Authorization: Bearer <token>` nếu có. Một token sai định dạng có thể khiến cả LOGIN bị HTTP 401. Gỡ header cũ khi đăng nhập mới.

## Các lệnh trước khi có phiên

| action | Trường gửi ngoài action | Cách xử lý khi thành công |
|---|---|---|
| `REGISTER` | `username, password, displayName, email` | Đọc `code`. Với `OTP_REQUIRED`, giữ `registrationChallenge` cùng email và chuyển màn hình OTP. |
| `RESEND_REGISTRATION_OTP` | `email, registrationChallenge` | Giữ mã challenge của đúng lần đăng ký. Cập nhật bằng giá trị trả về. |
| `VERIFY_REGISTRATION` | `email, otp, registrationChallenge` | `OK` xác nhận tài khoản. Nếu có vé ảnh, xử lý như mô tả dưới đây. Yêu cầu đăng nhập. |
| `REQUEST_PASSWORD_RESET` | `email` | Hiển thị thông báo chung. `OK` không xác nhận email có tài khoản hay thư đã đến. |
| `RESET_PASSWORD` | `email, otp, password` | `password` là mật khẩu mới. Quay lại đăng nhập. |
| `LOGIN` | `username, password` và `clientInfo` tùy chọn | Đọc `user, token, expiresAt`. Mở [WSS](signaling.md) với token vừa cấp. |

## Khôi phục và kết thúc phiên

- `RESUME_SESSION` gửi Bearer và cùng `clientInfo` đã dùng khi `LOGIN`. Nếu phiên đã lưu trường này, Java kiểm tra khớp khi khôi phục. Mobile tự gắn trường này ở [ApiClient](../../lib/api/api_client.dart). Nếu server trả `SESSION_EXPIRED` thì dọn phiên và về đăng nhập. Nếu mạng tạm lỗi, giữ phiên ở trạng thái chưa xác nhận.
- `LOGOUT` gửi Bearer của phiên đang dùng. Ngừng listener, xóa token và dữ liệu tạm gắn với người dùng. Nếu lỗi mạng, đừng thông báo server đã thu hồi phiên thành công.
- Bốn lệnh email đã đăng nhập cùng hai lệnh sửa hồ sơ, mật khẩu ở [account.md](account.md). `RESUME_ROOM` là thao tác khác, chỉ dùng sau khi WSS đã xác thực.

## Quy tắc nhập

Tên đăng nhập dài 1–50 ký tự, khi đăng ký không có khoảng trắng. Tên hiển thị sau khi cắt khoảng trắng dài 1–100. Email tối đa 255. Mật khẩu mới dài 8–128, có chữ hoa, chữ thường, chữ số và ký tự đặc biệt. Khi LOGIN chỉ kiểm tra độ dài 1–128 để hỗ trợ tài khoản cũ. Không trim mật khẩu. Server có thể thu hồi phiên cũ khi đăng nhập lại cùng tài khoản với cùng `clientInfo`. Mỗi bản cài Mobile dùng một ID ngẫu nhiên riêng theo server.

Trên luồng đăng ký có OTP, tài khoản được tạo khi xác minh thành công. OTP là chuỗi 6 chữ số, giữ số 0 ở đầu. Hiệu lực 5 phút, tối đa 5 lần đoán sai, các lần gửi cách nhau ít nhất 60 giây và tối đa 5 lần mỗi giờ theo email và mục đích. Dùng mã lỗi server để quyết định khi nào cho gửi lại. Khi dịch vụ OTP không gắn vào server, REGISTER có nhánh trả `OK` trực tiếp.

**Trường có hai ý nghĩa.** Với `OTP_REQUIRED` của đăng ký, `registrationChallenge` ghép OTP với yêu cầu. Sau `VERIFY_REGISTRATION` thành công, cùng tên trường có thể chứa vé upload ảnh một lần, hiệu lực 5 phút. Tách hai biến trong controller. Không dùng vé ảnh để mở phiên WSS.

## Thử với dữ liệu mẫu

1. Đối chiếu [đăng ký](examples/requests/http-register.json) với [OTP_REQUIRED](examples/responses/http-register.json), tiếp theo [xác minh](examples/requests/http-verify.json) và [phản hồi](examples/responses/http-verify.json).
2. Đọc [LOGIN](examples/requests/http-login.json) và thử parse [thành công](examples/responses/http-login.json) cùng [sai mật khẩu](examples/responses/http-wrongPassword.json) bằng [AuthResponse.fromJson](../../lib/model/user.dart). Cả hai có thể mang HTTP 200.
3. [RESUME_SESSION](examples/requests/http-resume.json) cần header riêng. Không dùng giá trị minh họa để xác thực thật.

Nguồn Java trong repo chính, tính từ `src/main/java/` gồm `server/MeetingServerMain.java`, `server/api/controllers/AuthController.java`, `server/auth/{AuthService,EmailOtpService}.java` và `common/auth/AuthValidation.java`. Gateway dùng `auth::handle`. Không gửi lệnh phòng kiểu desktop đến đường dẫn này.
