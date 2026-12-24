# Khám phá và phòng video

## Dùng ứng dụng

1. Cấu hình [kết nối Java](api/bridge.md) và mở ứng dụng bằng `flutter run`. Đăng nhập, vào **Khám phá** và chờ WSS xác thực.
2. Chọn **Xem trước bằng camera** để cấp quyền. Chọn **Bộ lọc**, **Hình nền** hoặc **Nhãn dán**. Tìm theo tên, dùng **Xem thêm** để tải trang tiếp. Với bộ lọc, kéo thanh cường độ. Với nhãn dán có cử chỉ, bật công tắc để thử kích hoạt tự động.
3. **Không dùng** bỏ một loại. **Đặt lại** bỏ cả ba. **Hoàn tác** lấy lại cấu hình đã lưu. **Áp dụng** lưu theo máy chủ và tài khoản. Đóng tab để giải phóng camera.
4. Chọn **Tham gia phòng video**. Nhập mã phòng đang mở trên máy chủ và PIN nếu có. Có thể tạo phòng từ Web hoặc Desktop. Nút này cũng có ở **Trang chủ → Tham gia**. Phòng mẫu tạo cục bộ không có mã hợp lệ trên máy chủ.
5. Chọn **Xem trước camera**, **Bật camera** rồi **Tham gia**. Video chỉ được gửi sau khi máy chủ xác nhận thành viên. Khi cần duyệt, đợi quyết định của chủ phòng. Có thể vào với camera tắt.
6. Trong phòng, dùng **Hiệu ứng camera** để thay đổi rồi **Áp dụng**. Chủ phòng có thể bật hoặc tắt quyền nhãn dán của thành viên. Khi mất kết nối hoặc về nền, ứng dụng dừng camera. Sau khi kết nối lại, chủ động bật camera nếu muốn tiếp tục phát.

## Phạm vi

Phòng video là luồng tích hợp camera tối thiểu. Flutter hiển thị camera của mình và tối đa một nguồn video khác. Luồng này chưa có micro, chat, chia sẻ màn hình hoặc giao diện duyệt người chờ. Dùng Web hoặc Desktop để duyệt thành viên khi thử. Màn hình `lib/meeting_preview.dart` và phòng mẫu trong luồng tham gia cũ vẫn dùng dữ liệu mô phỏng.

## Dữ liệu và xử lý

- Khi `EFFECT_PAGE` trả danh mục rỗng với `revision = 0`, ứng dụng dùng các mẫu công khai trong `SERVER_WELCOME.body.effectCatalog` của kết nối hiện tại. Sau lần phát hành đầu tiên, ứng dụng tôn trọng danh mục máy chủ kể cả khi danh mục trống.
- `EffectController` dùng `EffectApi` qua `session.signal` để tải [danh mục công bố](api/effect.md). `EffectService` ghép ảnh theo byte, kiểm tra SHA-256 và dùng bộ nhớ đệm. Chỉ ID, cường độ và chế độ kích hoạt được lưu qua `StorageService`.
- `CameraService` mở WebView cục bộ với đường dẫn ngẫu nhiên trên 127.0.0.1. Máy chủ HTTP nội bộ chỉ phục vụ tài nguyên đóng gói và ảnh hiệu ứng đã kiểm tra. Token đăng nhập nằm trong Flutter. Không ghi hình hoặc lưu khung camera.
- `assets/effects/camera.js` và `filters.mjs` kết hợp hình nền, bộ lọc và nhãn dán. `vision-worker.js` chạy nhận diện ngoài luồng giao diện. `session.js` dùng track từ canvas đã xử lý cho cả xem trước và phát WebRTC. Chỉ khung xem trước camera trước được lật ngang.
- `MediaController` theo dõi người tham gia, quyền, trạng thái phòng và vòng đời thiết bị. `MeetingApi`, `MediaApi` và `WebRtcService` dùng [hợp đồng tham gia](api/meeting.md) và [tín hiệu WebRTC](api/media_webrtc.md). Phòng PERSONAL dùng kết nối trực tiếp, các loại còn lại dùng SFU.
- Các tệp xử lý ảnh được điều chỉnh từ `web_client/web/effects` cùng dự án. Bộ chạy MediaPipe Tasks Vision 0.10.35, Face Landmarker, Gesture Recognizer và Pose Landmarker Lite được lấy từ bộ tài nguyên đã chuẩn bị bởi `scripts/PrepareEffects.java`. Xem [giấy phép MediaPipe](../assets/effects/models/LICENSE). Các tài nguyên chiếm khoảng 52 MB trước khi đóng gói. Không cần tải mô hình lúc mở camera.

## Kiểm tra

Chạy từ thư mục chứa pubspec.yaml.

```shell
flutter pub get
flutter analyze
flutter test test/effects_test.dart test/effects_camera_test.dart
flutter test
flutter build apk --debug
```

### Thử video cục bộ

Chạy `flutter run -t tool/video_loopback.dart`, bấm **Thử camera và WebRTC cục bộ** rồi cấp quyền. Hai PeerConnection trao đổi video ngay trên thiết bị. Dòng `pixels` hiển thị trung bình kênh xanh lá ở đầu nhận sau khi tăng và giảm độ sáng, tiếp theo là chiều rộng và chiều cao. Giá trị đầu phải lớn hơn giá trị thứ hai khi khung hình ổn định. Dòng `vision` lấy mẫu sau khi đặt nền đỏ. Dòng `closed [true, true]` báo đã tách video cục bộ và đóng đầu phát. Có thể dừng sớm bằng **Dừng camera**. Sau đó chạy lại `flutter run -t lib/main.dart` để mở ứng dụng chính.

### Nghiệm thu với Java

- Dùng hai tài khoản thử và hai thiết bị. Kiểm tra lần lượt phòng MEETING và PERSONAL. Đảm bảo HTTPS, WSS và đường truyền ICE/SFU đều truy cập được.
- Thiết bị A bật từng loại hiệu ứng. B phải thấy video đã xử lý, kể cả sau khi A thay đổi cường độ, đổi camera, xoay máy hoặc bỏ hiệu ứng. Kiểm tra hình nền với người thật và thử cử chỉ khớp preset.
- B làm chủ phòng, thu hồi quyền nhãn dán của A và quan sát trên cả hai thiết bị. Tắt camera từ phía chủ phòng, thử ngắt mạng, khôi phục, rời phòng và đổi tài khoản. Kiểm tra biểu tượng camera của hệ điều hành đã tắt.
- Kiểm tra thêm trên thiết bị cấu hình thấp. Thời gian nạp mô hình và tốc độ xử lý phụ thuộc WebView, WebGL, WebAssembly và camera của thiết bị.

Đã thử trên máy ảo Android API 36 bằng camera giả lập và hai PeerConnection cục bộ. Chưa nghiệm thu trên iOS, thiết bị vật lý hoặc qua Java với hai tài khoản.
