# Mini Meeting Room · Tài liệu tích hợp Mobile

[Bàn giao Flutter](../../README.md) · [OpenAPI 3.0.3](openapi.yaml) · [Mẫu request và response](examples/README.md) · [Tra lỗi](error_codes.md)

**Phạm vi** — giao thức v1 trên backend MiniMeetingRoom `5d0396f`. Tài liệu dùng được khi chỉ clone repo Flutter. Đường dẫn Java tính từ `src/main/java/` của repo chính. Các ví dụ dùng dữ liệu giả. Mobile đã có [HTTPS, WSS và quản lý phiên dùng chung](bridge.md). Các API nghiệp vụ sẽ dùng lớp này.

[Kiến trúc media Android](../MEDIA_ARCHITECTURE.md) · [Kiểm thử media](../MEDIA_TESTING.md). Ưu tiên nghiệm thu Android trước. iOS chưa triển khai bộ xử lý camera.

## Bắt đầu trong một buổi tích hợp

1. Xin nhóm backend địa chỉ HTTPS thử nghiệm, Origin được phép, tài khoản thử và dấu mốc phiên bản đang chạy. Kiểm tra máy chạy Flutter truy cập được HTTPS và WSS, chứng chỉ khớp tên máy. Điện thoại thật hiểu `localhost` là chính điện thoại. Không đưa tài khoản MySQL, khóa TLS hay token thật vào repo.
2. Khi chưa có server, mở [dữ liệu mẫu](examples/README.md). Chạy `flutter test` từ thư mục chứa pubspec.yaml để kiểm tra model hiện có với [fixture gốc](../../test/fixtures/server.json). Các file mẫu mới là dữ liệu minh họa độc lập, không tự chạy khi gọi flutter test.
3. Khi có server, gọi health và config. Đăng nhập, lấy token và kết nối tới signalingUrl do config trả về. Không nhầm cổng WSS với socket TCP của Desktop.
4. Thử mốc đầu tiên với hai tài khoản thử. Một bên tạo phòng, vào bằng JOIN_ROOM. Bên còn lại tra cứu, tham gia, gửi tin, xem ACK và push. Kiểm tra rời phòng. Chỉ thử lệnh đóng, xóa hay đổi mật khẩu trên dữ liệu thử được phép.
5. [config.dart](../../lib/config.dart) đọc `API_BASE_URL` khi build. Xem [cách chạy với server local và thiết bị thật](bridge.md).

## Dùng openapi.yaml

Đây là mô tả có cấu trúc cho công cụ và lập trình viên. File khai báo máy chủ, phương thức, đường dẫn, trường bắt buộc, kiểu dữ liệu, xác thực, ví dụ và lỗi. Nó không mở server hay tự thay đổi ứng dụng. Trong bối cảnh này có **10 đường dẫn và 11 thao tác HTTPS** vì `/rooms` dùng cả GET và POST. Các action trong JSON dùng chung một đường dẫn.

| Đường dẫn | Method | Điểm cần nhớ |
|---|---|---|
| `/api/v1/health` | GET | Trạng thái tiến trình HTTPS |
| `/api/v1/config` | GET | URL signaling và khả năng tệp |
| `/api/v1/auth` | POST | 14 action tài khoản, quyền theo action |
| `/api/v1/avatar/get` | POST | Header tùy chọn người dùng và phiên bản |
| `/api/v1/avatar/upload` | POST | Byte ảnh, Bearer phiên hoặc vé ảnh |
| `/api/v1/avatar/delete` | POST | Xóa ảnh của mình |
| `/api/v1/rooms` | GET, POST | Danh sách, CREATE_ROOM, LOOKUP_ROOM |
| `/api/v1/room-control` | POST | 10 action thành viên và quản lý phòng |
| `/api/v1/ice` | GET | STUN/TURN cho WebRTC |
| `/api/v1/transfers` | POST | Byte MMRF, cần bộ đọc và ghi riêng |

### Thử bằng Postman hoặc Swagger

1. Trong Postman chọn **Import** và chọn [openapi.yaml](openapi.yaml). Tạo collection từ đặc tả nếu công cụ hỏi. Với Swagger Editor hoặc Swagger UI cục bộ, mở cùng file để xem các schema và ví dụ. Không cần tải nội dung riêng tư lên dịch vụ bên ngoài.
2. Đặt host và port tương ứng với máy thử nghiệm, kiểm tra URL đã ghép trước khi gửi. Giá trị `meet.example.invalid` chủ đích không trỏ tới máy thật. Nếu dùng trình duyệt, Origin của trang thử phải nằm trong danh sách cho phép. Có thể xem tài liệu mà không gọi server.
3. Gửi `GET /api/v1/health` không kèm Authorization, mong đợi `{"status":"ok","protocolVersion":1}`. Tiếp tục với [config](examples/responses/http-config.json). Health không xác nhận MySQL, SMTP hoặc SFU.
4. Gửi `POST /api/v1/auth` với [body LOGIN](examples/requests/http-login.json) đã thay bằng tài khoản thử. Bỏ Bearer cũ. Chỉ khi `success=true` và có token mới dùng nó trong trường Bearer của công cụ. Không lưu giá trị thật vào file hay collection chia sẻ.
5. Gọi `GET /api/v1/rooms` bằng Bearer. Đối chiếu [mẫu danh sách](examples/responses/http-list.json). Nếu công cụ chỉ tạo một ví dụ cho `oneOf`, chọn đúng body trong [thư mục mẫu](examples/README.md). Phải tự đặt `Idempotency-Key` khi cần tạo phòng có thể đối chiếu lại.

Các lệnh HTTPS v1 không gắn query string. Body JSON là object UTF-8, tối đa 16384 byte, không quá 32 cấp. Với API cần phiên dùng `Authorization: Bearer <token>`, token dạng `[A-Za-z0-9_-]{43}`. Ảnh và tệp có quy tắc nhị phân khác. HTTP 200 có thể đi kèm lỗi nghiệp vụ. Xem [error_codes.md](error_codes.md) trước khi viết xử lý lỗi dùng chung.

## Tìm đúng tài liệu cho từng file Dart

| Tệp trong Mobile | Tài liệu | Mốc nghiệm thu |
|---|---|---|
| [api_client.dart](../../lib/api/api_client.dart) | [HTTPS](openapi.yaml) và [lỗi](error_codes.md) | Đọc health, config, header Bearer, lỗi 4xx và lỗi trong 200 |
| [signaling_client.dart](../../lib/api/signaling_client.dart) | [WSS](signaling.md) | WELCOME, xác thực, heartbeat, ghép requestId, đóng listener |
| [auth_api.dart](../../lib/api/auth_api.dart) | [Xác thực](authentication.md) | Đăng ký OTP, đăng nhập, khôi phục và đăng xuất |
| [account_api.dart](../../lib/api/account_api.dart) | [Tài khoản](account.md) | Hồ sơ, mật khẩu và ảnh |
| [room_api.dart](../../lib/api/room_api.dart) | [Sảnh](room.md) | Danh sách, thiếu revision, tạo và mở lại |
| [meeting_api.dart](../../lib/api/meeting_api.dart) | [Cuộc họp](meeting.md) | Duyệt, chuyển host, mất mạng và rời |
| [chat_api.dart](../../lib/api/chat_api.dart) | [Chat](chat.md) | Push trước ACK và phân trang không trùng |
| [file_api.dart](../../lib/api/file_api.dart) | [Tệp](file_transfer.md) | Đọc khung, truyền tiếp, kiểm tra checksum |
| [media_api.dart](../../lib/api/media_api.dart) | [WebRTC](media_webrtc.md) | ICE, publish/subscribe, dừng theo loại, PERSONAL và SFU. Nghiệm thu với hai tài khoản riêng. |
| [schedule_api.dart](../../lib/api/schedule_api.dart) | [Lịch hẹn](schedule.md) | Thời gian Việt Nam, đặt và mở đúng hạn |
| [notification_api.dart](../../lib/api/notification_api.dart) | [Hộp thư](notification.md) | Sự kiện, lời mời và phản hồi |
| [effect_api.dart](../../lib/api/effect_api.dart) | [Hiệu ứng](effect.md) | Danh mục, ảnh theo hash và quyền |
| [collaboration_api.dart](../../lib/api/collaboration_api.dart) | [Tương tác](collaboration.md) | Bảng, tài liệu, giơ tay và quyền ghi hình |
| [game_api.dart](../../lib/api/game_api.dart) | [Game](game.md) | Đồng bộ vòng chơi và quyền host |

## Phạm vi và bảo trì

- OpenAPI mô tả phần HTTPS. `/signaling` là WSS JSON. SDP điều khiển đàm phán, âm thanh và hình ảnh đi qua WebRTC. Các lệnh TCP desktop, SMTP, route nội bộ `/api/monitor/` và quyền quản trị không thuộc API Mobile.
- Khi backend thay đổi, cập nhật mốc commit, schema, trang nghiệp vụ và ví dụ cùng lúc. Đối chiếu `server/api/ApiRouter.java`, các controller, `server/MeetingServerMain.java`, `server/signalingapi/{SignalingServer,MeetingHandler}.java` và record `common/`. Đây là ảnh chụp theo phiên bản, hai repo không tự đồng bộ.
- Trước khi bàn giao bản mới, xác thực OpenAPI, so tên action và route với backend, thử parse lại JSON bằng Model Dart rồi chạy luồng thật trên máy thử. Việc import thành công không xác nhận quyền, chứng chỉ hay kết nối media thực tế.
