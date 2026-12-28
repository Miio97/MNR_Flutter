# MiniMeeting · Hướng dẫn lập trình AI, thống kê mạng và video tự thích ứng

Bộ tài liệu dành cho nhóm Flutter Mobile, ưu tiên Android. Có thể viết và kiểm thử logic Dart bằng các mẫu kèm theo ngay trong repo Mobile. Để kiểm tra truyền thông thật cần phòng họp, backend và đường WebRTC đang hoạt động.

| Thứ tự đọc | Sau khi đọc, lập trình viên có thể |
| --- | --- |
| [01 · Trợ lý và nhận diện cục bộ](01-tro-ly-ai.md) | Nối chat, giọng nói, khung hình, giơ tay và nhắc chia sẻ vào đúng phiên phòng. Phân biệt chức năng có sẵn với model cần tích hợp. |
| [02 · Thống kê chất lượng mạng](02-thong-ke-mang.md) | Đọc báo cáo từ từng PeerConnection, tính tốc độ, phân loại tín hiệu và hiển thị trạng thái thật. |
| [03 · Tự động thích ứng video](03-video-thich-ung.md) | Chuyển mức gửi theo thời gian, ưu tiên thoại và điều khiển lớp video nhận từ SFU. |
| [04 · Kiểm thử và nghiệm thu](04-kiem-thu.md) | Dùng dữ liệu mẫu, kiểm tra các mốc thời gian, lỗi thiết bị, kết nối lại và thu bằng chứng trước khi phát hành. |

**Mốc đối chiếu** — dự án chính `88a1dc0`, Flutter `d972032`, `flutter_webrtc 1.8.0` và `webrtc_interface 1.6.0`. Các đường dẫn bắt đầu bằng `lib/`, `android/`, `test/` trong tài liệu tính từ gốc Flutter. Bộ `docs/mobile-ai-media/` có cùng nội dung trong hai repo. Khi thay đổi quy tắc, cập nhật cả ví dụ và bản bàn giao cho repo kia.

## 1. Hiện trạng và ranh giới triển khai

| Hạng mục | Đã có trên Flutter tại mốc đối chiếu | Cần thực hiện |
| --- | --- | --- |
| Phiên họp | `RoomSessionService`, `SignalingClient`, `ChatController`, `MediaController` và `WebRtcService` có luồng thật. Màn hình còn dùng `MockMeetingController` cho một số trạng thái UI. | Lấy danh tính, quyền, sự kiện và trạng thái phát từ phiên thật. Giữ chế độ xem trước tách biệt. |
| AI | Có xử lý khung hình Android, MediaPipe, hiệu ứng, mic WebRTC và ghi hình. | Nối bộ quy tắc trợ lý, xử lý giọng nói tùy chọn, bảo vệ camera, tay đồng bộ và quét nội dung. Không mặc định SDK nhận giọng đã được cài. |
| Thống kê | `lib/model/network_stats.dart` có kiểu dữ liệu. `meeting_header.dart` đang gắn cố định “Tốt”. `network_stats_overlay.dart` trống. | Thu thập báo cáo thật, tính theo từng chiều, thay nhãn cố định và thêm bảng chi tiết. |
| AUTO | `MediaPublisher` phát từng nguồn, `WebRtcService` đã quản lý viewport và yêu cầu lớp. `adaptive_video_service.dart` chỉ có chú thích. | Bổ sung phân tích, chính sách chuyển mức, điều khiển sender, phối hợp viewport và xác minh kết quả. |

**Quy ước đọc** — “hiện có” mô tả mã đã đối chiếu. “Mốc Desktop” là hành vi Java được chọn làm chuẩn đề xuất cho Mobile vì đã tách thoại, camera và chia sẻ. “Đề xuất Mobile” là thiết kế cần lập trình. Tên lớp mới, đoạn mã giả và JSON trong bộ này là giao diện nội bộ hoặc dữ liệu kiểm thử. Các lệnh viết hoa gửi qua WSS chỉ dùng những lệnh giao thức đã có. Web có chính sách riêng được so sánh ở mục 03.

## 2. Đường đi dữ liệu trong phiên thật

```text
SessionScope → HomeScope.roomSession → RoomSessionService
  ├─ SignalingClient → ChatController → tin trực tiếp → trợ lý → UI cục bộ
  ├─ SignalingClient ↔ tương tác tay ↔ trạng thái của phòng
  └─ MediaController → WebRtcService
       ├─ MediaPublisher → PC phát VIDEO / AUDIO / SCREEN
       ├─ _Channel → PC nhận VIDEO / AUDIO / SCREEN / SCREEN_AUDIO
       ├─ ảnh trước hiệu ứng + PCM có quyền → phân tích cục bộ → trợ lý
       └─ getStats từng PC → mẫu RAM → nhãn mạng và bảng chi tiết
                                  └─ phân tích → AUTO → sender / lớp nhận
```

1. Để lớp phiên xử lý cấu hình `GET /api/v1/config`, WSS `/signaling`, `SERVER_WELCOME`, `AUTHENTICATE`, `JOIN_ROOM` hoặc `RESUME_ROOM`. Không mở socket thứ hai cho trợ lý hay thống kê.
2. `MediaController._ensureRtcJoined` dẫn đến `WebRtcService.join`. Dùng lại `ICE_CONFIG` và `MEDIA_WATCH`. Phản hồi `MEDIA_REPLY` và các snapshot `MEDIA_SOURCES` đi qua cùng cơ chế kiểm tra revision hiện có. Một snapshot mới có thể tới sớm hơn phản hồi khởi tạo.
3. Đăng ký nguồn đo cùng lúc tạo PC. Ngừng nhận kết quả trước khi đóng PC. Đọc PCM đã giải mã và ảnh đã được phép lấy tại thiết bị. Dữ liệu WSS dùng cho điều khiển và chat, không chứa luồng PCM để trợ lý đọc.
4. Cả ba tính năng chạy cục bộ. Không cần thêm bảng, REST API, lệnh tải transcript hay gửi báo cáo mạng định kỳ. `NETWORK_STATS` là luồng cũ đã ngừng xử lý. ACK tương thích với cờ `dropped`, `retired` không xác nhận lưu thống kê.

## 3. Danh tính, quyền điều khiển và vòng đời

| Khóa hoặc sự kiện | Cách sử dụng |
| --- | --- |
| Máy chủ + `userId` số | Phạm vi lưu tùy chọn cá nhân trên thiết bị. Không đưa token vào khóa. |
| Tài khoản + `roomId` nội bộ + thế hệ phiên | Khóa trợ lý. Mã mời, tiêu đề phòng và tên hiển thị có thể lặp. Một lần vào mới phải có thế hệ mới. |
| `participantId` chuỗi | Định danh thành viên trong các sự kiện tay, media và danh sách nguồn. Không ép kiểu sang ID tài khoản. |
| `publication` / `transport` / đối tượng PC | Phân biệt lần phát, lượt đăng ký nhận và kết nối vật lý. Thay một trong các khóa liên quan thì bỏ mốc thống kê cũ tương ứng. |
| `_deviceEpoch`, `_epoch`, `_revision` | Tận dụng bộ đếm của từng chủ sở hữu. Revision snapshot không thay thế thế hệ thiết bị hoặc danh tính PC. Không truy cập thành viên private Dart từ thư viện khác. |
| Mất socket, `reconnecting` | Ngắt đầu vào khó xác minh, đánh dấu số đo cũ, bỏ tác vụ muộn. Nếu resume đúng phiên, giữ hộp câu hỏi và chống trùng, đồng bộ tay và nguồn. Khởi tạo lại mốc đo với PC mới. |
| Tắt thiết bị, host dừng phát, `PUBLISH_STOPPED`, thu hồi quyền, ứng dụng xuống nền | Ý định người dùng, quy tắc phòng và hệ điều hành luôn cao hơn AUTO. Android có thể dừng camera trong khi MediaProjection vẫn được duy trì theo lựa chọn. Tôn trọng `_resetDevices()` khi mất kết nối. |
| Thoát phòng, phòng đóng, đăng xuất hoặc đổi phiên | Vô hiệu hóa thế hệ trước khi await, tháo listener và sink, dừng timer, hủy việc chờ, giải phóng model và bộ đệm, xóa dữ liệu tạm. Chỉ chủ sở hữu thiết bị đóng track. |

Sau mỗi `await`, đối chiếu phiên, nguồn, thế hệ và ý định hiện tại trước khi phát UI hoặc điều khiển thiết bị. Không để kết quả từ phòng A thay đổi phòng B. Nếu màn hình chỉ có một phòng, trạng thái “phòng nền” chỉ áp dụng khi thật sự có một phiên khác vẫn hoạt động hoặc ứng dụng thay đổi vòng đời. Tài liệu không yêu cầu bổ sung đa phòng để làm ba chức năng này.

## 4. Phân công và trình tự ghép mã

| Nhánh triển khai | Có thể làm riêng | Điểm ghép cần thống nhất |
| --- | --- | --- |
| Trợ lý | Quy tắc Dart, tùy chọn, giao diện, sự kiện giả lập theo thời gian. | Nhận tin sau chống trùng từ chat. Đưa lệnh thiết bị qua `MediaController`. Dùng chung pipeline hiệu ứng. |
| Dữ liệu mạng | Parser, bộ đếm, gộp mẫu, nhãn và bảng số liệu. | Cung cấp mẫu bất biến theo thời gian cho AUTO, không chuyển PC sang UI. |
| Video AUTO | Hàm quyết định thuần Dart, kiểm thử bằng JSON, điều khiển gửi và nhận. | Cùng người quản lý media sửa `media_publisher.dart` và `webrtc_service.dart` để tránh hai timer hoặc hai nơi cùng ghi thông số. |

Ưu tiên ghép đồng hồ và định danh phiên, sau đó ghép trợ lý chat và bảng mạng ở chế độ chỉ đọc. Đối chiếu số đo trước khi bật điều khiển bitrate. Cuối cùng kiểm thử đồng thời AI, chia sẻ, thay camera, mạng yếu và reconnect. Android cần xác minh trên thiết bị thật. iOS cần kiểm tra riêng lớp native, quyền, vòng đời, mô hình và khả năng đọc stats.

Các tài liệu có sẵn trong repo Flutter để tra giao thức gồm `docs/api/bridge.md`, `docs/api/signaling.md`, `docs/api/chat.md`, `docs/api/collaboration.md`, `docs/api/media_webrtc.md`. Chi tiết nền tảng nằm ở `docs/MEDIA_ARCHITECTURE.md`, `docs/MEDIA_TESTING.md`, `docs/EXPLORE.md`, `docs/meeting-assistant.md` và `docs/screen-scanner.md`.
