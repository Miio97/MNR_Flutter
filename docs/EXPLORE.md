# Khám phá và camera Android

## Dùng ứng dụng

1. Cấu hình [kết nối Java](api/bridge.md) và mở ứng dụng bằng `flutter run`. Đăng nhập, vào **Khám phá** và chờ WSS xác thực.
2. Chọn **Xem trước bằng camera** để cấp quyền. Chọn **Bộ lọc**, **Hình nền** hoặc **Nhãn dán**. Tìm theo tên, dùng **Xem thêm** để tải trang tiếp. Với bộ lọc, kéo thanh cường độ. Với nhãn dán có cử chỉ, bật công tắc để thử kích hoạt tự động.
3. **Không dùng** bỏ một loại. **Đặt lại** bỏ cả ba. **Hoàn tác** lấy lại cấu hình đã lưu. **Áp dụng** lưu theo máy chủ và tài khoản. Đóng tab để giải phóng camera.
4. Chọn **Tham gia phòng video**. Nhập mã phòng đang mở trên máy chủ và PIN nếu có. Có thể tạo phòng từ Web hoặc Desktop. Nút này cũng có ở **Trang chủ → Tham gia**. Phòng mẫu tạo cục bộ không có mã hợp lệ trên máy chủ.
5. Chọn **Xem trước camera**, **Bật camera** rồi **Tham gia**. Video chỉ được gửi sau khi máy chủ xác nhận thành viên. Khi cần duyệt, đợi quyết định của chủ phòng. Có thể vào với camera tắt.
6. Trong phòng, mở **Thêm → Hiệu ứng**. Chạm một mẫu để áp dụng ngay lên video đang phát. Đóng bảng sẽ giữ lựa chọn cuối cùng. **Không dùng** gỡ loại đang chọn, **Gỡ tất cả hiệu ứng** bỏ cả ba loại. Chọn hiệu ứng khi camera đang tắt sẽ giữ camera tắt. Khi mất kết nối hoặc ứng dụng bị ẩn hoàn toàn, ứng dụng dừng camera. Sau khi kết nối lại, chủ động bật camera nếu muốn tiếp tục phát.

## Phạm vi

Trang Khám phá chỉ xem trước trên thiết bị. Trong phòng thật, camera và micro có thể phát độc lập. Màn hình chia sẻ dùng một track riêng, không qua hiệu ứng camera. Xem [kiến trúc media](MEDIA_ARCHITECTURE.md).

### Khi đã áp dụng nhưng chưa thấy nhãn dán

1. Vào **Khám phá → Xem trước bằng camera → Nhãn dán**. Hướng mặt về camera sao cho thấy rõ hai mắt, chọn một nhãn và tắt **Kích hoạt bằng cử chỉ** để thử chế độ thủ công. Camera mô phỏng không có khuôn mặt sẽ không hiện nhãn. Nhãn trên đầu tự co theo khoảng trống phía trên mắt khi mặt gần camera.
2. Nếu dùng cử chỉ, giữ mặt trong khung và thực hiện đúng cử chỉ trong hai lần nhận diện liên tiếp. Nhãn sẽ ẩn khi cử chỉ kết thúc. Nếu mẫu đã bỏ cử chỉ sau khi cập nhật danh mục, ứng dụng khôi phục nhãn ở chế độ thủ công.
3. Nếu xem trước được nhưng vào phòng lại mất nhãn, nhờ chủ phòng mở danh sách thành viên và chọn **⋮ → Cho phép dùng nhãn dán** cạnh tên của bạn. Chọn lại mẫu trong **Thêm → Hiệu ứng → Nhãn dán** để cập nhật hình đang phát.

## Dữ liệu và xử lý

- Khi `EFFECT_PAGE` trả danh mục rỗng với `revision = 0`, ứng dụng dùng các mẫu công khai trong `SERVER_WELCOME.body.effectCatalog` của kết nối hiện tại. Sau lần phát hành đầu tiên, ứng dụng tôn trọng danh mục máy chủ kể cả khi danh mục trống.
- `EffectController` dùng `EffectApi` qua `session.signal` để tải [danh mục công bố](api/effect.md). `EffectService` ghép ảnh theo byte, kiểm tra SHA-256 và dùng bộ nhớ đệm. Chỉ ID, cường độ và chế độ kích hoạt được lưu qua `StorageService`.
- `CameraService` mở một track bằng `flutter_webrtc`. `RTCVideoView` hiển thị cùng track mà `MediaPublisher` gửi. Chỉ lật ngang phần xem trước của camera trước. Ảnh hiệu ứng được truyền bằng byte trong ứng dụng.
- [Bộ xử lý Dart](../lib/services/effects/) kết xuất ảnh nền, phụ kiện và nhãn dán khi cấu hình thay đổi. Khi cần, một isolate chạy nhận diện MediaPipe trên ảnh thu nhỏ. Bộ lọc dùng kết quả mới nhất để xử lý khung I420. Nếu chưa có mặt nạ hợp lệ, nền đã chọn che toàn bộ hình.
- `MediaController` theo dõi người tham gia, quyền, trạng thái phòng và vòng đời thiết bị. `MeetingApi`, `MediaApi` và `WebRtcService` dùng [hợp đồng tham gia](api/meeting.md) và [tín hiệu WebRTC](api/media_webrtc.md). Phòng PERSONAL dùng kết nối trực tiếp, các loại còn lại dùng SFU.
- Ứng dụng dùng MediaPipe Tasks Vision Android 0.10.35 và ba mô hình đóng gói sẵn gồm Face Landmarker, Gesture Recognizer, Pose Landmarker Lite. Xem [giấy phép](../assets/effects/models/LICENSE). Ba tệp `.task` chiếm khoảng 17,9 MB. Không tải thêm mô hình khi mở camera.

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

Chạy `flutter run -t tool/video_loopback.dart` trên Android. Cấp quyền camera và micro khi được hỏi. Công cụ tự tạo hai kết nối trên máy, đọc màu ở đầu nhận sau khi thay đổi bộ lọc và nền, thử đổi camera và kiểm tra gói âm thanh. Xem [cách đọc kết quả](MEDIA_TESTING.md).

### Nghiệm thu với Java

- Dùng hai tài khoản thử và hai thiết bị. Kiểm tra lần lượt phòng MEETING và PERSONAL. Đảm bảo HTTPS, WSS và đường truyền ICE/SFU đều truy cập được.
- Thiết bị A bật từng loại hiệu ứng. B phải thấy video đã xử lý, kể cả sau khi A thay đổi cường độ, đổi camera, xoay máy hoặc bỏ hiệu ứng. Kiểm tra hình nền với người thật và thử cử chỉ khớp preset.
- B làm chủ phòng, thu hồi quyền nhãn dán của A và quan sát trên cả hai thiết bị. Tắt camera từ phía chủ phòng, thử ngắt mạng, khôi phục, rời phòng và đổi tài khoản. Kiểm tra biểu tượng camera của hệ điều hành đã tắt.
- Đo độ trễ, pin và nhiệt khi dùng cùng lúc nền ảo và nhãn dán. Ảnh có thể khác Web và Desktop do mô hình, kích thước ảnh và không gian màu.

Xem [kết quả và các mục còn cần nghiệm thu](MEDIA_TESTING.md).
