# Media trên Android

## Trợ lý và nghe bù trong phiên

[AssistantController](../lib/controller/assistant_controller.dart) thuộc màn hình họp. CameraFrames dùng chung FrameFilter và isolate MediaPipe. Khi chỉ quan sát, bộ lọc chuyển tiếp khung gốc và chỉ chuyển đổi ảnh khi bộ nhận diện sẵn sàng. Khi bật hiệu ứng, bộ nhận diện lấy mẫu trước bước vẽ. Không tạo thêm track.

[AssistantAudio](../lib/services/assistant_audio.dart) chuyển định danh track sang Kotlin qua `mmr/assistant`. PCM không đi qua Dart. Kotlin dùng AudioTrackSink độc lập với bộ ghi MP4. Nghe bù nhận âm thanh từ xa sau giải mã, Vosk nhận giọng nói riêng từng nguồn. [Đường đi dữ liệu và giới hạn](assistant-android.md).

[README](../README.md) · [Giao thức](api/media_webrtc.md) · [Khám phá](EXPLORE.md) · [Kiểm thử](MEDIA_TESTING.md)

[Bàn giao AI và media](mobile-ai-media/README.md) · [Đọc getStats](mobile-ai-media/02-thong-ke-mang.md) · [Video AUTO](mobile-ai-media/03-video-thich-ung.md) · [Dữ liệu kiểm thử](mobile-ai-media/04-kiem-thu.md)

Android là nền tảng triển khai trước. Ứng dụng dùng Dart và `flutter_webrtc` 1.8.0. `MainActivity` đăng ký kênh điều khiển ghi hình, đọc thông tin MP4 và tạo ảnh xem trước. Chưa có bộ ghi hình cho iOS.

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

## Ghi hình cuộc họp

- [LiveRecordingController](../lib/controller/live_recording_controller.dart) đồng bộ quyền và trạng thái qua [RecordingApi](../lib/api/recording_api.dart). Máy chủ xác nhận `RECORDING_START` trước khi thiết bị thu và phát `RECORDING_CHANGED` để các thành viên thấy chỉ báo. Cấp quyền chỉ mở nút ghi. Người được cấp quyền tự quyết định thời điểm bắt đầu.
- [AndroidRoomCapture](../lib/services/recording_capture.dart) gửi mã định danh các track WebRTC đang hoạt động qua `mmr/room_recorder`. [MeetingRecorder](../android/app/src/main/kotlin/com/minimeeting/mnr_flutter/MeetingRecorder.kt) gắn bộ nhận khung hình và âm thanh vào chính các track này. Giữ phiên bản WebRTC Android trong Gradle khớp với phiên bản mà plugin sử dụng.
- [measureStage](../lib/ui/components/recording_stage.dart) đọc vị trí và kích thước ô từ VideoGrid khi bắt đầu, tiếp tục và mỗi 200 ms trong khi ghi. Chỉ gửi cập nhật khi dữ liệu thay đổi. Bộ ghi dùng bố cục đầy đủ gần nhất khi đang ở cửa sổ nổi. [RecordingStage](../android/app/src/main/kotlin/com/minimeeting/mnr_flutter/RecordingStage.kt) dựng nền, tên, avatar chữ cái, viền ô và trạng thái micro. [RoomVideo](../android/app/src/main/kotlin/com/minimeeting/mnr_flutter/RoomVideo.kt) ghép các track vào đúng ô. Camera lấp đầy ô và phản chiếu camera trước của mình. Khi có màn hình chia sẻ, [RecordingLayout](../lib/model/recording_layout.dart) chọn hàng dưới hoặc cột phải cho các thành viên sao cho vùng trình chiếu hiển thị trọn nội dung với kích thước lớn nhất trong hai phương án. Nếu tất cả các ô thành viên đều không có video, bộ ghi thu gọn chúng thành thẻ tên có chữ cái đại diện và trạng thái micro. Các ô bị khuất hoàn toàn không được đưa vào bản ghi.
- Bản ghi là vùng video cuộc họp. Không chụp toàn giao diện Flutter, bảng chat, menu, thông báo, bảng trắng hay lớp chú thích riêng. Nếu chính người trình bày chia sẻ toàn màn hình, các nội dung nhìn thấy trong luồng chia sẻ vẫn có thể xuất hiện. Âm thanh gồm các track tiếng đang nhận và micro cục bộ khi bật. Bộ ghi không tự mở camera hay micro.
- `RoomMp4` dùng MediaCodec và MediaMuxer để ghi H.264 720×1280 hoặc 1280×720 theo hướng màn hình đang được chia sẻ từ xa nếu đã có kích thước khi bắt đầu ghi. Nếu chưa có, bộ ghi dùng hướng của vùng video trong phòng. Xoay máy sẽ cập nhật bố cục bên trong khung hình cố định. Tốc độ tối đa khoảng 15 khung hình/giây và AAC mono 48 kHz. Khi tạm dừng, bộ ghi ngắt các nguồn và loại thời gian nghỉ khỏi video. Sau khi mất kết nối, ứng dụng không tự ghi lại.
- [RecordingService](../lib/services/recording_service.dart) tạo tệp ẩn trong vùng lưu trữ riêng theo máy chủ và tài khoản. Sau khi đóng MP4, dịch vụ kiểm tra kích thước hình và thời lượng trước khi chuyển tệp vào thư viện. Video ở trên thiết bị ghi, máy chủ chỉ quản lý quyền và trạng thái.

## Đường đi của hình ảnh

```text
Camera → LocalVideoTrack → bộ xử lý I420 → RTCVideoView xem trước
                                          ↘ WebRTC → SFU hoặc người bên kia
Danh mục Java → EffectController → ảnh, tùy chọn → bộ xử lý
```

- [MainActivity](../android/app/src/main/kotlin/com/minimeeting/mnr_flutter/MainActivity.kt) đăng ký plugin WebRTC theo mã Flutter engine của giao diện và xóa đăng ký khi Flutter tách engine. Isolate xử lý hình ảnh dùng mã này cùng mã track để lấy đúng camera. Tác vụ thông báo của WorkManager có engine riêng, có thể thay thế `sharedSingleton` của WebRTC dù giao diện vẫn đang họp.
- [Android frames](../lib/services/effects/android_frames.dart) dùng JNI nối Dart với `LocalVideoTrack.ExternalVideoFrameProcessing`. Callback trả về trước khi chuyển texture sang I420 để tránh chờ chính luồng EGL đang gọi callback. Bộ xử lý giữ tối đa một khung đang làm và một khung sẵn sàng. Khi chưa cần hiệu ứng, khung đi thẳng qua.
- [Artwork](../lib/services/effects/artwork.dart) dùng Canvas của Flutter khi đổi lựa chọn. Ảnh server đi qua bộ nhớ sau khi kiểm tra SHA-256. Không cần máy chủ HTTP trên thiết bị. Chỉ lật gương phần xem trước camera trước.
- [FrameFilter](../lib/services/effects/frame_filter.dart) trộn nền và chỉnh màu trong YUV. [Face filter](../lib/services/effects/face_filter.dart) tính vùng biến dạng và phụ kiện theo hai mắt. [Gestures](../lib/services/effects/gestures.dart) xử lý nhãn tay, nét mặt và mẫu tùy chỉnh. Nhãn tự động cần hai kết quả liên tiếp.
- [VisionTasks](../lib/services/effects/vision.dart) gọi MediaPipe Tasks Vision Android 0.10.35 qua JNI. Chỉ yêu cầu các mô hình cần dùng trên ảnh thu nhỏ tối đa 256 px ở cạnh dài. Mỗi lần chỉ có một yêu cầu nhận diện, giãn thời gian lấy mẫu khi máy chậm. Bỏ kết quả quá 350 ms hoặc sai kích thước. Khi bật nền ảo mà chưa có mặt nạ, hiển thị nền thay thế hoặc khung tối. Tách nền bằng AI vẫn có thể nhận diện sai viền người.
- Mục tiêu capture ban đầu là 640 × 480, 20 khung/giây. Tốc độ thực phụ thuộc camera, bộ mã hóa và thiết bị. Với hai ống kính, đổi bằng `Helper.switchCamera`, đợi khung mới tối đa 4 giây và thử khôi phục nếu ống kính mới không trả hình.

## Người nói và chất lượng mạng

[AdaptiveVideoService](../lib/services/adaptive_video_service.dart) lấy mức âm thanh WebRTC mỗi 700 ms và thống kê video mỗi ba chu kỳ. Chỉ mức mic chuẩn hóa từ 0 đến 1 được gửi qua `SPEECH_STATE`. Không gửi nội dung âm thanh hoặc bảng thống kê trong lệnh này. `STAGE_WATCH` và `MEETING_STAGE` cung cấp người được máy chủ ưu tiên. Ghim thủ công được ưu tiên trước chế độ tự động.

Hai mẫu xấu liên tiếp hạ một mức camera. Năm mẫu tốt liên tiếp nâng một mức. Ba mức giới hạn lần lượt là 1.200, 480 và 180 kb/s ở 20, 15 và 10 FPS. Máy nhận có thể yêu cầu lớp video thấp qua SFU khi mất gói hoặc độ trễ cao. Mức thực tế phụ thuộc thiết bị và số lớp nguồn hỗ trợ. Chính sách không thay đổi luồng micro hoặc màn hình.

## Màn hình và âm thanh

Android hỏi lại quyền cho từng lần chia sẻ. Sau khi đồng ý, ứng dụng khởi động `flutter_foreground_task` với loại `mediaProjection`, sau đó gọi `getDisplayMedia`. Khi chỉ muốn chia sẻ một ứng dụng, hãy kiểm tra lựa chọn mà hộp thoại hệ thống thực sự cung cấp. Hủy nếu phạm vi rộng hơn mong muốn.

Khi người dùng bật chia sẻ tiếng, Android 10 trở lên dùng [AudioPlaybackCapture](https://developer.android.com/media/platform/av-capture) với cùng phiên MediaProjection. Chỉ thu nội dung mà ứng dụng nguồn cho phép trong cùng hồ sơ người dùng. Âm thanh có thể đến từ nhiều ứng dụng ngay cả khi chỉ chia sẻ hình ảnh của một ứng dụng. Luồng thu loại trừ UID của Mini Meeting Room để tránh phát lại tiếng phòng.

Sau khi có mã publication của `SCREEN`, [ScreenPlayback](../lib/services/screen_playback.dart) tạo kết nối `SCREEN_AUDIO` bằng WebRTC Android với đầu vào PCM riêng. Micro vẫn đi qua `AUDIO`. Nếu không mở được luồng tiếng thì giữ hình ảnh và thông báo cho người dùng. Nguồn chặn thu có thể trả về im lặng dù kết nối vẫn hoạt động.

`flutter_webrtc` 1.8.0 không cung cấp API lấy MediaProjection đang chạy. Khi nâng phiên bản, kiểm tra lại ba trường trong `ScreenPlayback.kt` và quy tắc R8 tương ứng ở `android/app/proguard-rules.pro`. Kiểm thử cả bản release và thao tác dừng từ thanh hệ thống.

## Khi nâng thư viện

- Giữ tương thích giữa `flutter_webrtc`, `jni`, `jni_flutter` và phiên bản MediaPipe trong [Gradle](../android/app/build.gradle.kts). Tên lớp, chữ ký JNI và proxy dùng API nội bộ của `jni` phụ thuộc phiên bản. Flogger cần giữ thông tin ngăn xếp để khởi tạo đồ thị MediaPipe trong bản release. Protobuf đọc tên trường của các thông điệp khi tuần tự hóa cấu hình. Khi nâng cấp, rà soát [quy tắc R8](../android/app/proguard-rules.pro) và chạy thử cả debug lẫn release.
- Ba tệp `.task` cần được giữ nguyên tên và đường dẫn [models](../assets/effects/models/). Kiểm tra bản phát hành trên ARM64. Không gỡ mô hình chỉ vì không thấy đường dẫn trực tiếp trong widget.
- Chỉ triển khai iOS sau khi đánh giá bộ xử lý tương đương, phát màn hình và quyền hệ thống. Mã Android dùng JNI không thể dùng nguyên trạng trên iOS.
