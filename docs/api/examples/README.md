# Mẫu thử ngoại tuyến

[Chỉ mục API](../README.md) · [OpenAPI](../openapi.yaml) · [Quy tắc WSS](../signaling.md)

Mỗi file JSON là một ví dụ độc lập. Tất cả ID, ngày giờ, tài khoản, token và nội dung đều minh họa. Không gửi nguyên bộ mẫu vào máy đang vận hành. Một số mẫu dùng dữ liệu rút gọn hoặc dung lượng và thời điểm khác nhau để kiểm thử parser.

## HTTPS

Tệp http-*.json chỉ chứa body. Header, method và yêu cầu xác thực xem [đặc tả](../openapi.yaml). Dấu gạch ngang nghĩa là body rỗng hoặc chỉ minh họa phản hồi.

| Thao tác | Request | Response |
|---|---|---|
| GET health | — | [OK](responses/http-health.json) |
| GET config | — | [Kết nối](responses/http-config.json) |
| POST auth · đăng ký | [REGISTER](requests/http-register.json) | [Bắt đầu OTP](responses/http-register.json) |
| POST auth · xác minh | [VERIFY_REGISTRATION](requests/http-verify.json) | [Thành công](responses/http-verify.json) |
| POST auth · đăng nhập | [LOGIN](requests/http-login.json) | [OK](responses/http-login.json) hoặc [sai mật khẩu](responses/http-wrongPassword.json) |
| POST auth · khôi phục | [RESUME_SESSION](requests/http-resume.json) | Cùng dạng AuthResponse như LOGIN |
| GET rooms | — | [Danh sách](responses/http-list.json) |
| POST rooms | [Tạo](requests/http-create.json) hoặc [tìm](requests/http-lookup.json) | [room](responses/http-create.json) hoặc [preview](responses/http-lookup.json) |
| POST room-control | [Bật duyệt](requests/http-approval.json) hoặc [duyệt một người](requests/http-approve.json) | [Cấu trúc RoomResponse](responses/http-control.json) của host còn người chờ |
| GET ice | — | [Không có máy ICE](responses/http-ice.json) |
| POST avatar/get | — | [Chưa có ảnh](responses/http-avatar.json) |
| Endpoint yêu cầu phiên | — | [HTTP 401](responses/http-invalidSession.json) |
| POST transfers | [Chuỗi hex FILE_LIST](requests/mmrf-list.hex) | [Định dạng khung](../file_transfer.md) |

## WebSocket

Tệp ws-*.json chứa cả phong bì. Khi kết nối thật lấy định danh từ WELCOME vừa nhận. Lúc reconnect phải thay bằng bộ định danh mới. Trong các mẫu, requestId giống nhau thể hiện yêu cầu và kết quả tương ứng. Push không có requestId.

| Gửi | Nhận | Object đưa vào model hoặc controller |
|---|---|---|
| Kết nối | [WELCOME](responses/ws-welcome.json) | Lưu bộ ba định danh ở đỉnh, config trong body |
| [Xác thực](requests/ws-authenticate.json) | [AUTHENTICATED](responses/ws-authenticate.json) | body |
| [Theo dõi sảnh](requests/ws-watch.json) | [Snapshot](responses/ws-watch.json) | body → RoomCatalog |
| [Tham gia](requests/ws-join.json) | [Đã vào](responses/ws-join.json) hoặc [chờ](responses/ws-error.json) | body.join → RoomJoinReply hoặc body.code |
| [Trạng thái duyệt](requests/ws-admission.json) | [Hàng chờ](responses/ws-admission.json) | body.admission → AdmissionState |
| [Gửi chat](requests/ws-chat.json) | [ACK](responses/ws-chat.json) và [push](responses/ws-message.json) | body → ChatAck hoặc Message |
| [Lịch sử](requests/ws-history.json) | [Trang tin](responses/ws-history.json) | body.messages → danh sách Message |
| [Tra cứu tin](requests/ws-status.json) | [Biên nhận](responses/ws-status.json) | ChatAck.status(body) |
| [Xem tệp](requests/ws-files.json) | [Trang](responses/ws-files.json) và [thay đổi](responses/ws-fileDelta.json) | body → FilePage hoặc FileDelta |
| [Xem lịch](requests/ws-schedule.json) | [Lịch](responses/ws-schedule.json) | body → ScheduleBoard |
| [Khôi phục phòng](requests/ws-resume.json) | [ROOM_RESUMED](responses/ws-resume.json) | body.join → RoomJoinReply |
| [Đóng phòng với quyền host](requests/ws-leave.json) | [Đã rời](responses/ws-leave.json) | body.ok |

Ví dụ đọc một kết quả mà không cần mở socket. Dùng đoạn này trong test Dart chạy từ thư mục dự án Flutter.

```dart
import 'dart:convert';
import 'dart:io';
import 'package:mnr_flutter/model/room.dart';

void main() {
  final source = File('docs/api/examples/responses/ws-join.json');
  final frame = jsonDecode(source.readAsStringSync()) as Map<String, dynamic>;
  final body = frame['body'] as Map<String, dynamic>;
  final reply = RoomJoinReply.fromJson(body['join'] as Map<String, dynamic>);
  assert(reply.selfParticipantId == 'p_demo');
  assert(reply.room.roomId == 'r_demo');
}
```
