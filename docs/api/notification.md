# Thông báo, lời mời và phản hồi

[Chỉ mục](README.md) · [WSS](signaling.md) · [notification_api.dart](../../lib/api/notification_api.dart)

## Hộp thư theo tài khoản

| type | Body | Kết quả |
|---|---|---|
| `INBOX_SYNC` | `{}` hoặc `{"before":120}` | `INBOX_PAGE` gồm `items, unread, avatarVersion` và `more` nếu còn trang |
| `INBOX_READ` | `{"id":120}` hoặc `{"all":true}` | `INBOX_UPDATED` |
| `INBOX_DELETE` | Như INBOX_READ | `INBOX_UPDATED`. Chỉ dùng all khi người dùng chủ động chọn toàn bộ. |
| `INVITE_MEMBERS` | Host trong đúng roomId gửi `{"emails":"a@example.invalid, b@example.invalid"}` | `INVITATIONS_SENT {sent,skipped}` |

Trang inbox tối đa 20 mục, ID giảm dần. Trang tiếp lấy before bằng ID nhỏ nhất đang có. Mỗi mục gồm `id, kind, detail, created, read`. `created` là epoch mili giây. Lời mời có thể có `joinCode, invitationId`. Khi nhận `INBOX_CHANGED`, gộp các yêu cầu tải gần nhau rồi đồng bộ trang đầu. Không suy ra chính xác số chưa đọc từ số push. Khi đổi tài khoản xóa cache theo phiên. Đây là push qua kết nối WSS đang sống, chưa phải thông báo hệ điều hành khi ứng dụng đã tắt.

`emails` là một chuỗi tối đa 8192 ký tự, phân cách bằng dấu phẩy, chấm phẩy hoặc khoảng trắng. Server bỏ trùng, nhận 1–100 địa chỉ, chỉ mời tài khoản đủ điều kiện. `sent` là số lời mời được xử lý. Người nhận chuyển cả joinCode và invitationId qua LOOKUP_ROOM và JOIN_ROOM, vẫn gửi `pin:""` khi không dùng PIN. Xử lý `INVITATION_EXPIRED, ROOM_LOCKED`.

## Cấu hình và hỗ trợ người dùng

Các lệnh sau trả `APP_RESULT`. Ghép bằng requestId. Trên WSS mobile trường admin bị loại. Không dùng nhóm `ADMIN_*` của Desktop.

- `APP_PROFILE {}` lấy chính sách, gồm các giá trị như `maintenance, notice, theme, KBPS, FPS, HEIGHT` nếu có. Khi nhận `APP_CHANGED`, làm mới chính sách. Lấy giới hạn thực tế trước khi hiển thị tùy chọn.
- `MY_FEEDBACK {}` hoặc `{ "before":id }` lấy `items, more?`. Mục gồm `id, title, detail, date, owner, state, reply, image`. Trường image ở danh sách là cờ có ảnh.
- `FEEDBACK_NEW {kind,detail,image}` dùng `BUG, IDEA, HELP`, nội dung tối đa 1500 ký tự. Gửi `image:""` nếu thiếu ảnh. Ảnh JPEG/PNG Base64 tối đa 80000 ký tự, mỗi cạnh tối đa 1600 pixel, vẫn phải vừa khung WSS. Sau thành công tải lại MY_FEEDBACK.

Kiểm thử đọc một mục, chuyển trang khi có push, mời trùng, chuyển tài khoản và nối lại WSS. Nguồn gồm `server/auth/Inbox.java`, `server/meeting/RoomService.java`, `server/admin/{AdminConsole,AdminPolicy}.java` và `server/signalingapi/MeetingHandler.java`.
