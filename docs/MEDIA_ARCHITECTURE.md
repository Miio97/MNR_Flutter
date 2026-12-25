# Media trên Android

[README](../README.md) · [Giao thức](api/media_webrtc.md) · [Khám phá](EXPLORE.md) · [Kiểm thử](MEDIA_TESTING.md)

Android là nền tảng triển khai trước. Ứng dụng dùng Dart và một thư viện WebRTC là `flutter_webrtc` 1.8.0. Camera, bộ mã hóa, âm thanh và nhận diện vẫn cần các thư viện Android. `MainActivity` chỉ còn lớp Flutter mặc định. Chưa có bộ xử lý khung hình cho iOS.

## Ai quản lý tài nguyên

| Thành phần | Trách nhiệm |
|---|---|
| [MediaController](../lib/controller/media_controller.dart) | Quản lý ý định bật thiết bị, trạng thái xem trước, quyền nhãn dán, chuyển phòng, lệnh của chủ phòng và vòng đời ứng dụng. |
| [RoomSessionService](../lib/services/room_session_service.dart) | Quản lý phiên phòng và đồng bộ `SET_MEDIA_STATE`. Dùng lại WSS đã xác thực. |
| [CameraService](../lib/services/camera_service.dart) | Mở một track camera, gắn bộ xử lý và dùng chung track cho xem trước và phát. |
| [AudioService](../lib/services/audio_service.dart) | Chọn micro, mở hoặc đóng luồng thu, điều khiển loa. |
| [ScreenService](../lib/services/screen_share_service.dart) | Xin quyền MediaProjection, chạy dịch vụ foreground, dừng track màn hình và dịch vụ. |
| [WebRtcService](../lib/services/webrtc_service.dart) | Nạp ICE, theo dõi nguồn, quản lý kết nối nhận và lớp video. |
| [MediaPublisher](../lib/services/media_publisher.dart) | Mỗi loại luồng có một kết nối phát. Ghép answer theo publication và loại bỏ phản hồi đến sau khi dừng. |

## Từ phòng chờ đến cuộc họp

1. Chỉ xin quyền khi có thao tác cần dùng thiết bị. Phòng chờ giữ cấu hình camera, micro và loa. Khi chờ duyệt, ứng dụng chưa phát track.
2. Sau khi trở thành thành viên và kích hoạt giao diện họp, ứng dụng dùng cấu hình hiệu ứng đã áp dụng, lấy `ICE_CONFIG` và gọi `MEDIA_WATCH`. Sự kiện `MEDIA_SOURCES` mới hơn được ưu tiên nếu đến trong lúc chờ phản hồi.
3. Tạo PeerConnection cho từng nguồn. Gom đủ ICE trước khi gửi SDP qua WSS. Với SFU, bên gửi và bên nhận đều tạo offer. Với PERSONAL, bên phát gửi offer trực tiếp, bên nhận trả `DIRECT_ANSWER`. TURN dùng cấu hình máy chủ. SDP và thông tin đăng nhập TURN không được ghi vào log của ứng dụng.
4. Lưới hiển thị đăng ký tối đa 12 camera từ xa, chọn lớp theo ô được ưu tiên và hủy theo lô tối đa 6 transport. Âm thanh và màn hình có danh sách đăng ký riêng. Android phát một lớp camera. Không yêu cầu simulcast khi chưa có nhiều lớp.
5. Chủ phòng dừng loại nào thì ứng dụng dừng loại đó. Khi mất phiên, rời phòng hoặc đăng xuất, vô hiệu hóa kết quả đang chờ và đóng tài nguyên. Sau khi nối lại, người dùng chủ động bật thiết bị. Khi ứng dụng vào nền, camera dừng. Phiên chia sẻ màn hình đã được người dùng đồng ý có thể tiếp tục bằng dịch vụ Android.

## Đường đi của hình ảnh

```text
Camera → LocalVideoTrack → bộ xử lý I420 → RTCVideoView xem trước
                                          ↘ WebRTC → SFU hoặc người bên kia
Danh mục Java → EffectController → ảnh, tùy chọn → bộ xử lý
```

- [Android frames](../lib/services/effects/android_frames.dart) dùng JNI nối Dart với `LocalVideoTrack.ExternalVideoFrameProcessing`. Callback trả về trước khi chuyển texture sang I420 để tránh chờ chính luồng EGL đang gọi callback. Bộ xử lý giữ tối đa một khung đang làm và một khung sẵn sàng. Khi chưa cần hiệu ứng, khung đi thẳng qua.
- [Artwork](../lib/services/effects/artwork.dart) dùng Canvas của Flutter khi đổi lựa chọn. Ảnh server đi qua bộ nhớ sau khi kiểm tra SHA-256. Không cần máy chủ HTTP trên thiết bị. Chỉ lật gương phần xem trước camera trước.
- [FrameFilter](../lib/services/effects/frame_filter.dart) trộn nền và chỉnh màu trong YUV. [Face filter](../lib/services/effects/face_filter.dart) tính vùng biến dạng và phụ kiện theo hai mắt. [Gestures](../lib/services/effects/gestures.dart) xử lý nhãn tay, nét mặt và mẫu tùy chỉnh. Nhãn tự động cần hai kết quả liên tiếp.
- [VisionTasks](../lib/services/effects/vision.dart) gọi MediaPipe Tasks Vision Android 0.10.35 qua JNI. Chỉ yêu cầu các mô hình cần dùng trên ảnh thu nhỏ tối đa 256 px ở cạnh dài. Mỗi lần chỉ có một yêu cầu nhận diện, giãn thời gian lấy mẫu khi máy chậm. Bỏ kết quả quá 350 ms hoặc sai kích thước. Khi bật nền ảo mà chưa có mặt nạ, hiển thị nền thay thế hoặc khung tối. Tách nền bằng AI vẫn có thể nhận diện sai viền người.
- Mục tiêu capture ban đầu là 640 × 480, 20 khung/giây. Tốc độ thực phụ thuộc camera, bộ mã hóa và thiết bị. Với hai ống kính, đổi bằng `Helper.switchCamera`, đợi khung mới tối đa 4 giây và thử khôi phục nếu ống kính mới không trả hình.

## Màn hình và âm thanh

Android hỏi lại quyền cho từng lần chia sẻ. Sau khi đồng ý, ứng dụng khởi động `flutter_foreground_task` với loại `mediaProjection`, sau đó gọi `getDisplayMedia`. Khi chỉ muốn chia sẻ một ứng dụng, hãy kiểm tra lựa chọn mà hộp thoại hệ thống thực sự cung cấp. Hủy nếu phạm vi rộng hơn mong muốn.

Đường phát màn hình hiện chỉ có video. Micro phát riêng qua `AUDIO`. Android có thể nhận `SCREEN_AUDIO` do client khác phát. Chưa có thu âm hệ thống, bộ đệm PCM nghe bù, trợ lý hoặc OCR. Không dùng camera thứ hai để quét màn hình.

## Khi nâng thư viện

- Giữ tương thích giữa `flutter_webrtc`, `jni`, `jni_flutter` và phiên bản MediaPipe trong [Gradle](../android/app/build.gradle.kts). Tên lớp, chữ ký JNI và proxy dùng API nội bộ của `jni` phụ thuộc phiên bản. Flogger cần giữ thông tin ngăn xếp để khởi tạo đồ thị MediaPipe trong bản release. Protobuf đọc tên trường của các thông điệp khi tuần tự hóa cấu hình. Khi nâng cấp, rà soát [quy tắc R8](../android/app/proguard-rules.pro) và chạy thử cả debug lẫn release.
- Ba tệp `.task` cần được giữ nguyên tên và đường dẫn [models](../assets/effects/models/). Kiểm tra bản phát hành trên ARM64. Không gỡ mô hình chỉ vì không thấy đường dẫn trực tiếp trong widget.
- Chỉ triển khai iOS sau khi đánh giá bộ xử lý tương đương, phát màn hình và quyền hệ thống. Mã Android dùng JNI không thể dùng nguyên trạng trên iOS.
