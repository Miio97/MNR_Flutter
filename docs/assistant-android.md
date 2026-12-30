# Trợ lý cuộc họp và Nghe bù trên Android

## Hướng dẫn sử dụng

Vào một phòng họp đã kết nối. Hai công cụ nằm trong **Thêm**. Bản xem trước giao diện không kết nối phòng nên không cung cấp hai công cụ này.

- **Trợ lý cuộc họp** cho phép chọn riêng từng tính năng. Mặc định bật nhận thông báo gọi tên trong chat, âm báo, tổng hợp câu hỏi và nhắc chia sẻ. Có thể nhập nhiều bí danh cách nhau bằng dấu phẩy hoặc chấm phẩy. Tùy chọn gắn với máy chủ và tài khoản.
- **Nhận diện giọng nói** mặc định tắt. Sau khi bật, mở bảng trợ lý để xem trạng thái chờ nguồn, nạp mô hình, khởi tạo, hoạt động hoặc lỗi. Lời nói của chính mình chỉ dùng để nhắc chia sẻ khi đang phát mic. Gọi tên chỉ xét người khác. Nếu máy quá nóng, nhận diện giọng nói tạm dừng.
- Khi có câu hỏi, chạm **?** và số câu hỏi để mở hộp riêng. Chạm nội dung để đến tin gốc nếu tin còn trong danh sách chat. **Bỏ qua** và **Đã trả lời** chỉ gỡ câu trong hộp riêng. Tùy chọn ẩn 5, 15, 30 phút hoặc đến khi rời phòng vẫn nhận câu mới. Có thể hiện lại từ bảng trợ lý.
- **Chia sẻ ngay** mở bộ chọn hiện có. Người dùng vẫn phải xác nhận phạm vi và quyền hệ thống. Khi trở về từ nền, nếu còn chia sẻ thì có thể dừng ngay qua lời nhắc.
- **Giơ tay bằng cử chỉ** và **Bảo vệ camera** mặc định tắt, chỉ chạy với camera đã bật. Mở lòng bàn tay đủ 1 giây để giơ. Nếu trợ lý giơ, mất cử chỉ liên tục 5 giây sẽ hạ. Sau thao tác tay hoặc host hạ, cần bỏ cử chỉ ít nhất 0,5 giây. Camera tắt thì vẫn có nút giơ tay thủ công.
- Bảo vệ camera mặc định chờ 10 giây, chỉnh từ 6 đến 120 giây. Trong 5 giây cuối, chọn **Giữ camera** để bắt đầu đếm lại. Khi hết hạn, ứng dụng dùng lệnh tắt camera của cuộc họp. Người dùng tự bật lại khi sẵn sàng.

## Nghe bù

1. Chủ phòng vào **Thêm → Nghe bù → Cho phép cả phòng nghe bù**. Người tham gia thấy thông báo thay đổi quyền. Có quyền chưa đồng nghĩa đã bắt đầu lưu.
2. Trên từng máy muốn sử dụng, bật **Lưu tạm trên máy này**. Chỉ có nội dung kể từ thời điểm bật và khi có track âm thanh từ người khác. Chỉ báo trên màn hình mở lại trình phát.
3. Chọn **Phát**. Nếu mic đang bật, ứng dụng nhắc dùng tai nghe và chờ xác nhận. Micro tiếp tục hoạt động. Có thể tua 10 giây, kéo thanh thời gian, chỉnh âm lượng, rút ngắn im lặng, chọn từ 1× đến 3× hoặc nhảy về trước mốc 10 giây. Khi tạm dừng nghe bù, âm trực tiếp vẫn bị chặn. Chọn **Về trực tiếp** để nghe lại cuộc họp. Khi muốn mở mic trong lúc nghe bù, ứng dụng hỏi trước khi rời chế độ nghe lại.
4. Tắt lưu tạm để ngừng thu. Các đoạn cũ tiếp tục hết hạn theo thời gian. **Xóa ngay** dừng thu, trở về trực tiếp, hủy bộ giải mã, xóa mốc và dữ liệu trong bộ đệm.
5. Khi mất mạng, trình phát dừng và phần đã lưu bị khóa. Sau khi kết nối lại và xác nhận đúng phiên, cùng quyền và cùng epoch, có thể tiếp tục. Mất kết nối quá 2 phút, đổi epoch, thu hồi quyền, rời phòng, bị mời ra, đóng phòng hoặc đổi tài khoản đều hủy dữ liệu. Vào nền tạm ngừng xử lý. Không có nhiều phòng chạy ngầm.
6. Ghi hình MP4 là tính năng độc lập với quyền riêng. Nếu người dùng chủ động ghi hình, tệp MP4 vẫn được lưu theo quy tắc hiện có. Xóa nghe bù không xóa MP4.

## Bản đồ mã nguồn

| Thành phần | Phạm vi |
| --- | --- |
| [MeetingScreen](../lib/ui/screens/meeting_screen.dart), [AssistantSheet](../lib/ui/sheets/assistant_sheet.dart), [AssistantOverlay](../lib/ui/overlays/assistant_overlay.dart) | Vòng đời phiên, bảng thiết lập, danh sách câu hỏi, trình phát, cảnh báo nhỏ. |
| [AssistantController](../lib/controller/assistant_controller.dart), [AssistantSettings](../lib/model/assistant_settings.dart) | Theo dõi ID phòng, tài khoản, thành viên, ứng dụng và quyền. Chỉ lưu tùy chọn. |
| [AssistantRules](../lib/services/assistant_rules.dart), [ChatController](../lib/controller/chat_controller.dart) | Chỉ xét tin đẩy mới. Bỏ URL, chuẩn hóa tiếng Việt, so khớp biên từ. Tối đa 50 câu và 1.024 ID. Giãn thông báo tên 15 giây và nhắc chia sẻ 30 giây. |
| [CollaborationController](../lib/controller/collaboration_controller.dart), [FrameFilter](../lib/services/effects/frame_filter.dart) | Nút giơ tay và cử chỉ dùng chung trạng thái HAND_CHANGED và lệnh HAND_SET. Cử chỉ chờ đồng bộ danh sách tay sau khi vào phòng hoặc kết nối lại. MediaPipe lấy mẫu trước hiệu ứng, Open_Palm ≥ 0,65. Bỏ kết quả chậm trên 350 ms và khung lặp. Khoảng trống trên 1 giây bắt đầu lại bộ đếm. |
| [RecordingApi](../lib/api/recording_api.dart), [LiveRecordingController](../lib/controller/live_recording_controller.dart) | Dùng chung một đăng ký RECORDING_CHANGED. Kiểm tra revision, catchUp và catchUpEpoch. Máy chủ cũ hoặc dữ liệu thiếu thì khóa nghe bù. |
| [AssistantAudio](../lib/services/assistant_audio.dart), [AssistantAudioBridge](../android/app/src/main/kotlin/com/minimeeting/mnr_flutter/AssistantAudioBridge.kt) | Dart gửi ID, peer và loại track. Kotlin kiểm tra nguồn và phiên, dùng sink trên track sẵn có. Không yêu cầu thêm micro hoặc PeerConnection. Các sự kiện muộn bị chặn bởi ID và thế hệ cấu hình. |
| [VietnameseSpeech](../android/app/src/main/kotlin/com/minimeeting/mnr_flutter/VietnameseSpeech.kt) | Vosk ngoại tuyến, mono PCM16 16 kHz. Tối đa 2 người nói từ xa và 1 mic cục bộ. Hàng đợi 36 khối, bỏ trễ trên 720 ms. Chỉ chuyển kết quả cuối câu sang Dart để xét quy tắc. |
| [CatchUpBuffer](../android/app/src/main/kotlin/com/minimeeting/mnr_flutter/CatchUpBuffer.kt), [MeetingReplay](../android/app/src/main/kotlin/com/minimeeting/mnr_flutter/MeetingReplay.kt) | Trộn AUDIO và SCREEN_AUDIO từ xa về mono PCM16 48 kHz, 20 ms. MediaCodec Opus 32 kbps, AudioTrack chế độ thoại, PlaybackParams giữ cao độ. Chặn âm trực tiếp qua âm lượng track khi phát lại. |

Bộ đệm dừng ở giới hạn đầu tiên trong 600 giây, 600 trang hoặc 3.000.000 byte gói nén. Dữ liệu có thể ngắn hơn 10 phút. Mức danh định là 32.000 × 600 ÷ 8 = 2.400.000 byte. Tổng RAM thực tế còn gồm đối tượng, PCM, codec, MediaPipe và Vosk. Mốc chỉ giữ nhãn và thời điểm, tối đa 256. Không ghi âm thanh nghe bù, transcript, câu hỏi hay khung hình trợ lý ra đĩa hoặc gửi đến dịch vụ AI.

## Build và kiểm tra

Dùng Flutter và Android SDK của dự án. Gradle lấy Vosk Android 0.3.47 và JNA 5.13.0 từ Maven. Gói [Vosk tiếng Việt 0.4](https://alphacephei.com/vosk/models) đi kèm APK, ZIP 33.656.337 byte. Gradle kiểm tra SHA-256 khi build. Lần dùng đầu có tín hiệu giải nén 53.290.365 byte dữ liệu mô hình vào thư mục nội bộ không sao lưu. Chỉ mô hình được giữ lại cho lần dùng sau. [Thông tin giấy phép](../android/app/src/main/assets/VOICE-NOTICE.txt).

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --concurrency=2 --reporter expanded
flutter build apk --debug --no-pub
pwsh -NoProfile -File tool/run_assistant_probe.ps1 -Serial emulator-5554
```

Lệnh cuối cần giả lập Android, Android SDK Platform 37.0, Build Tools 37.0.0, JDK, Python 3 và khóa debug mặc định. Lệnh tạo ứng dụng kiểm thử tạm bằng lớp đã build, cài dưới ID riêng, chạy [AssistantProbe](../tool/AssistantProbe.java) rồi gỡ ứng dụng thử. Dùng PCM tổng hợp, không mở camera, micro hoặc tài khoản cá nhân. Các giá trị thời gian phụ thuộc thiết bị và lần khởi tạo. Bài này không kiểm tra được độ chính xác giọng thật, bản tin WSS trên máy chủ triển khai hay đường âm thanh vật lý.

- [Quy tắc và mẫu câu](../test/assistant_rules_test.dart) dùng 83 trường hợp văn bản tiếng Việt. Đây là kiểm tra bộ so khớp sau khi nhận dạng.
- [Phiên và giao diện](../test/live_recording_controller_test.dart) dùng SignalGateway, MethodChannel và bộ ghi mô phỏng để kiểm tra quyền, mất mạng, đổi epoch, thao tác tay, camera, giọng nói, ẩn câu hỏi và ghi hình.
- [Danh sách kiểm tra thiết bị thật](MEDIA_TESTING.md) bao gồm tai nghe, Bluetooth, tiếng vọng, độ trễ, pin và giới hạn RAM. Cần Android có bộ mã hóa và giải mã Opus. Nếu thiết bị thiếu hỗ trợ, giao diện báo lỗi và trả về âm trực tiếp.

## Kết quả đợt kiểm thử triển khai

| Phạm vi | Kết quả | Giới hạn |
| --- | --- | --- |
| Định dạng và phân tích | 26 tệp Dart đã kiểm tra định dạng, Flutter analyze không phát hiện vấn đề | Không thay thế chạy trên điện thoại |
| Flutter test | 230 đạt, 0 lỗi, 1 bỏ qua. Gồm các mẫu câu, UI, 20 lượt vào và rời, reconnect, thu hồi quyền, sự kiện cũ và kết hợp với trạng thái ghi hình | Bài bridge_live_test cần tài khoản QA và chứng chỉ local. Các bài vòng đời dùng đối tượng mô phỏng, chưa đo rò rỉ heap native dài hạn |
| APK debug | 385.993.256 byte. ZIP mô hình khớp SHA-256. Có Vosk và JNA cho arm64-v8a, armeabi-v7a và x86_64 | Chưa build release. Flutter cảnh báo về khả năng tương thích Kotlin Gradle Plugin của flutter_webrtc ở các bản Flutter tương lai |
| Giả lập Android 13, API 33, x86_64 | Đạt chuyển PCM, trộn chống tràn, 7.200 trang mô phỏng, giới hạn byte, hết hạn, tua, tạm dừng, 6 tốc độ, kết thúc khi đang nhận thêm dữ liệu và nạp Vosk | Ứng dụng thử dùng các lớp của APK với nguồn tổng hợp, âm lượng đầu phát bằng 0. Chưa xác minh chất lượng tiếng, khả năng chặn âm trực tiếp trên track thật hay độ chính xác nhận dạng |

Lần chạy cuối trên giả lập ghi nhận 3.138 ms tới gói Opus đầu tiên và 3.812 ms cho lần giải nén, nạp Vosk rồi xử lý một giây mẫu im lặng. Máy cũng đang chạy bộ kiểm thử Flutter. Đây là thời gian khởi tạo trong môi trường thử, không đại diện cho độ trễ ổn định của cuộc họp. Có thể mất phần đầu câu khi vừa bật tính năng. Chờ trạng thái nhận diện hoạt động trước khi thử giọng nói.
