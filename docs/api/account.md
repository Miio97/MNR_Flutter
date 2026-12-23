# Tài khoản và ảnh đại diện

[Chỉ mục](README.md) · [Xác thực](authentication.md) · [Mã lỗi](error_codes.md)

## Hồ sơ

Gửi `POST /api/v1/auth` kèm Bearer phiên. Gắn `action` và các trường tương ứng vào cùng một object JSON. Dùng [AuthResponse](../../lib/model/user.dart) cho kết quả.

| action | Dữ liệu | Lưu ý |
|---|---|---|
| `UPDATE_PROFILE` | `username, displayName, email` | Gửi đủ giá trị muốn giữ. Email bị bỏ trống có thể làm mất giá trị cũ. Đọc lại `user.emailVerified`. |
| `CHANGE_PASSWORD` | `password, newPassword` | Mật khẩu hiện tại và mới phải khác nhau. |
| `REQUEST_EMAIL_VERIFICATION` | `email` | Phải khớp email tài khoản. |
| `VERIFY_EMAIL` | `email, otp` | Cập nhật trạng thái xác minh từ server. |
| `REQUEST_ACCOUNT_PASSWORD_RESET` | `email` | Bắt đầu đặt lại bằng OTP khi có phiên. |
| `RESET_ACCOUNT_PASSWORD` | `email, otp, password` | Dùng trường `password` cho giá trị mới. |

Chỉ cập nhật trường phiên nếu phản hồi thực sự trả trường đó. Tách lỗi của một thao tác khỏi trạng thái đăng nhập. Thử đổi tên, mở lại ứng dụng và xác minh tên trên phiên khôi phục. Dùng tài khoản thử nghiệm riêng khi thay đổi mật khẩu.

## Ảnh

Cả ba thao tác đều là POST, không truyền query string. Đọc JSON riêng `{success, version?, image?, code?}`. Không yêu cầu `message` trong lỗi ảnh.

| Đường dẫn | Header và body | Xử lý |
|---|---|---|
| `/api/v1/avatar/get` | Bearer, body rỗng. Tùy chọn `X-Avatar-Target` là userId dạng số và `X-Avatar-Version` là version đã biết | Nếu bỏ target hoặc bằng 0 thì lấy chính mình. Ảnh người khác cần quyền xem. |
| `/api/v1/avatar/upload` | Bearer phiên hoặc vé ảnh, body là byte PNG/JPEG | Tối đa 5 MiB và 32 triệu pixel. Server cắt vuông ở giữa, chuyển thành JPEG 256×256, trả version và ảnh Base64. |
| `/api/v1/avatar/delete` | Bearer phiên, body rỗng | Xóa ảnh bản thân. Chỉ dọn cache sau khi thành công. |

Với upload hãy gửi ảnh trực tiếp, chẳng hạn `Content-Type: image/jpeg`. Server dùng bộ đọc ảnh để kiểm tra định dạng. Vé được lấy khỏi kho ngay khi bắt đầu xử lý upload. Nếu ảnh không hợp lệ, chuẩn bị đăng nhập để thử lại bằng Bearer phiên.

Khi `version` rỗng, chuyển về avatar mặc định. Khi trùng version và không có `image`, giữ cache của đúng người. Nếu cache bị mất, gọi lại không kèm phiên bản. `version` là khóa đối chiếu, không nối vào URL. Kiểm thử [trường hợp chưa có ảnh](examples/responses/http-avatar.json), ảnh không đổi, sai định dạng và thiếu quyền.

Nguồn Java gồm `server/api/controllers/AccountController.java` và `server/auth/Avatars.java`. Phần Dart tương ứng là [account_api.dart](../../lib/api/account_api.dart).
