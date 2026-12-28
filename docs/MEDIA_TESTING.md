# Kiểm thử media Android

[Kiến trúc](MEDIA_ARCHITECTURE.md) · [Kết nối máy chủ](api/bridge.md) · [Giao thức](api/media_webrtc.md)

## Chia sẻ và tương tác giữa hai thiết bị

1. Đăng nhập bằng hai tài khoản thử nghiệm. Trên máy thành viên, chọn **Thêm → Chia sẻ**, hủy một lần rồi thử lại. Chỉ dùng nội dung thử nghiệm. Kiểm tra máy chủ phòng thấy đúng hình, kể cả khi để yên một trang trong 30 giây.
2. Trên Android 10 trở lên, tắt micro, bật chia sẻ âm thanh và phát một đoạn thoại thử trong ứng dụng cho phép thu. Xác nhận đầu kia nghe rõ, không có tiếng phòng phát lại. Tắt riêng âm thanh chia sẻ, kiểm tra hình ảnh vẫn chạy và micro hoạt động độc lập.
3. Dừng từ thanh hệ thống, từ ứng dụng và từ máy chủ phòng trong ba lần chia sẻ riêng. Kiểm tra cả hai luồng đều dừng, thông báo nền biến mất và lần sau cần cấp lại quyền. Lặp lại với phòng cá nhân và phòng nhóm.
4. Chọn **Thêm → Biểu cảm** để gửi từng biểu cảm và **Thêm → Giơ tay** để giơ tay. Kiểm tra tên người gửi, số tay, danh sách khi vào muộn và sau khi kết nối lại. Chủ phòng mở **Thành viên → ⋮** để hạ tay, tắt camera hoặc dừng chia sẻ của đúng người. Kiểm tra quyền sau khi chuyển chủ phòng.

## Bảng trắng, chú thích và chất lượng cuộc gọi

1. Mở **Thêm → Bảng trắng** bằng hai tài khoản. Chọn **Vừa bảng**, vẽ ở bốn góc, phóng to bằng hai ngón rồi kéo bảng. Kiểm tra không có nét thừa. Thử vẽ hình tô màu, sửa chữ, chèn ảnh, tẩy một phần, hoàn tác rồi làm lại. Xuất PNG khi đang phóng to và kiểm tra đủ bốn góc. Mở lại trên máy thứ hai, bật toàn màn hình, xoay ngang máy và kiểm tra vị trí nét. Chủ phòng tắt quyền chung, cấp lại cho một người, rồi thử chuyển chủ phòng.
2. Chia sẻ một ứng dụng thử, mở **Chú thích màn hình** ở bên nhận và đánh dấu bốn góc. Phóng to khung nhận để kiểm tra nét bám theo hình. Xóa chú thích, kiểm tra bảng trắng còn nguyên. Dừng rồi chia sẻ phiên mới, kiểm tra nét cũ đã hết.
3. Luân phiên nói, im lặng và tắt mic. Ghim một thành viên rồi bỏ ghim để theo dõi người nói tự động. Chạm **biểu tượng sóng ở đầu phòng** để xem chất lượng mạng. So sánh độ trễ, dao động và mất gói với giá trị cao nhất của từng chỉ số trên các luồng WebRTC. Kiểm tra ẩn chỉ số chưa đo được, không liệt kê từng luồng và vẫn có biểu tượng khi chủ phòng nhận yêu cầu vào phòng.
4. Thử giảm băng thông trong môi trường kiểm thử rồi khôi phục. Quan sát các mức camera, kiểm tra micro và trình chiếu vẫn hoạt động. Rời phòng và kiểm tra không còn gửi mức tiếng nói. Thử lại với phòng cá nhân và phòng dùng SFU.

## Ghi hình trong phòng trên Android

1. Dùng hai tài khoản thử nghiệm vào cùng phòng. Thành viên chọn **Thêm → Ghi hình → Xin quyền ghi hình**. Kiểm tra từ chối, xin lại và cấp quyền trên máy chủ phòng.
2. Bắt đầu ghi trên máy thành viên. Kiểm tra cả hai thiết bị thấy chỉ báo. Lần lượt nói từ mỗi máy, tắt mic, bật camera, chia sẻ rồi dừng chia sẻ màn hình.
3. Chạm chỉ báo để tạm dừng vài giây, tiếp tục rồi **Dừng và lưu bản ghi**. Mở **Bản ghi** trên máy vừa ghi, kiểm tra hình, tiếng, đoạn tắt mic, thời lượng trừ lúc tạm dừng, tua và phát lại sau khi mở lại ứng dụng.
4. Thử từng trường hợp thu hồi quyền, rời phòng, mất kết nối và đưa ứng dụng vào nền khi đang ghi. Kiểm tra video kết thúc và không tự bắt đầu lại. Đổi tài khoản để kiểm tra thư viện riêng.

Các bài [live_recording_controller_test.dart](../test/live_recording_controller_test.dart) và [recording_feature_test.dart](../test/recording_feature_test.dart) kiểm tra trạng thái ghi, quyền và vòng đời tệp.

## Kiểm tra trong repo Flutter

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --concurrency=2
flutter build apk --debug --no-pub
flutter build apk --release --no-pub
```

Bài [android_media_test.dart](../test/android_media_test.dart) kiểm tra SDP sau khi gom ICE, lệnh phát ba loại, hủy yêu cầu, ghép DIRECT_ANSWER và phép xử lý ảnh. [effects_camera_test.dart](../test/effects_camera_test.dart) kiểm tra quyền, phòng chờ, lệnh chủ phòng và chọn nguồn theo bố cục. Bài tích hợp [bridge_live_test.dart](../test/bridge_live_test.dart) cần cấu hình thử nghiệm riêng. Không đưa mật khẩu hoặc chứng chỉ cá nhân vào Git.

## Thử hai kết nối trên một thiết bị

Chạy từ thư mục gốc bằng thiết bị Android dành cho kiểm thử. Công cụ dùng cùng mã ứng dụng với bản chính. Chỉ chia sẻ màn hình thử không chứa thông tin riêng.

```powershell
flutter devices
flutter run -d emulator-5554 -t tool/video_loopback.dart
```

1. Cấp quyền camera cho lần thử. [Công cụ](../tool/video_loopback.dart) dùng `CameraService` và `MediaPublisher` thật, thay kênh WSS bằng bên trả lời SDP tại chỗ. Hình ảnh và âm thanh đi qua WebRTC giữa hai peer trên thiết bị.
2. Quan sát `MMR_PROBE` trong log. Độ sáng ở đầu nhận cần giảm ít nhất 60 đơn vị sau khi đổi bộ lọc. Nền xanh phải cho kênh xanh trung bình ít nhất 180. Ba mô hình nhận ảnh `assets/images/meeting/person0.png` có sẵn trong repo. Dòng `model detections` lần lượt ghi số điểm tư thế, số điểm mặt được đọc, số bàn tay, số phần tử mặt nạ và số hệ số biểu cảm. Nếu có `ERROR VISION`, phải kiểm tra lại dù nền xanh đã hiển thị.
3. Kiểm tra riêng `switched` và `camera responsive`. Nếu `switched=false`, cần xác minh lại camera sau. Dòng `PASS` của công cụ chỉ đánh giá luồng video, mô hình chạy được và gói âm thanh. Cấp quyền micro khi Android hỏi, kiểm tra `audio packets` lớn hơn 0 và `closed` sau khi giải phóng.
4. Nhấn **Screen test** để thử quyền MediaProjection. Từ chối trước, sau đó thử lại và đồng ý. Kiểm tra `screen captured`. Nhấn lần nữa để dừng và kiểm tra thông báo chia sẻ biến mất.
5. Dừng công cụ và chạy lại `flutter run -d emulator-5554 -t lib/main.dart`. Thay mã thiết bị nếu dùng máy thật. Khi thay đổi phần JNI, dừng hẳn phiên thử trước khi chạy lại.

## Kết quả cục bộ trên Pixel 6 giả lập

Với Flutter 3.50.2, `flutter analyze` không báo lỗi. Bộ kiểm thử có 114 bài đạt, một bài kết nối Java cần tài khoản và chứng chỉ thử. APK chính debug và release đều build thành công. Đã cài APK release và kiểm tra ứng dụng mở đến màn hình đăng nhập. Các số đo dưới đây chỉ mô tả lần chạy cục bộ.

| Hạng mục | Quan sát |
|---|---|
| Camera trước, bộ lọc và nền | Trong lần thử release, đầu nhận có độ sáng 241 và 84, kênh xanh khi bật nền 237. |
| Nhận diện | Bản thử release trả `[9, 7, 0, 102400, 52]` trên ảnh mẫu. Ứng dụng đọc được 9 điểm tư thế, 7 điểm mặt, mặt nạ 320 × 320 và 52 hệ số biểu cảm. Mẫu này không cho kết quả bàn tay. Cần kiểm tra cử chỉ và viền người trên thiết bị thật. |
| Camera sau | Camera Virtual Scene không trả khung. Ứng dụng phục hồi camera trước và đọc lại được ảnh. Chưa xác nhận đổi thành công trên máy thật. |
| Âm thanh | Nhận 156 gói RTP trong một lần thử. Cần nghe thử loa, tai nghe và chống vọng trên hai máy. |
| Chia sẻ màn hình | Android đã hiện hộp thoại quyền, thu được một khung và dừng qua nút thử. Chưa xác nhận đầu nhận ngoài thiết bị. |

### Kiểm tra lỗi chỉ xuất hiện khi tối ưu mã

Trên máy ảo x86_64, có thể tạo riêng APK thử bằng `flutter build apk --release --target-platform android-x64 --split-per-abi -t tool/video_loopback.dart`. Cài APK thử bằng `adb install -r build/app/outputs/flutter-apk/app-x86_64-release.apk` rồi mở ứng dụng. Đọc log bằng `adb logcat -s flutter`. Sau khi thử, cài lại bản chính từ `lib/main.dart`. APK tách theo kiến trúc có thể tăng mã phiên bản từ 1 lên 4001. Nếu máy ảo thử nghiệm báo `INSTALL_FAILED_VERSION_DOWNGRADE`, dùng `adb install -r -d build/app/outputs/flutter-apk/app-release.apk` với APK chính đã build cùng khóa ký. Không gỡ ứng dụng để xử lý lỗi này vì có thể mất dữ liệu.

Kiểm tra riêng khởi tạo MediaPipe khi R8 bật. Nếu log báo `no caller found on the stack` khi nạp `Graph`, kiểm tra quy tắc bảo toàn Flogger trong [proguard-rules.pro](../android/app/proguard-rules.pro). Lỗi `Field typeUrl_ for com.google.protobuf.Any not found` xuất hiện khi R8 đổi tên hoặc bỏ trường mà Protobuf đọc lúc chạy. Kiểm tra quy tắc `GeneratedMessageLite`. Có thể thấy nền thay thế ngay cả khi nhận diện lỗi, vì bộ xử lý che ảnh camera lúc không có mặt nạ.

## Nghiệm thu trước khi phát hành

Dùng hai tài khoản thử, một điện thoại Android ARM64 và Web hoặc Desktop hoạt động với cùng máy chủ. Lặp lại trong MEETING qua SFU và PERSONAL trực tiếp. Ghi phiên bản Android, loại thiết bị, bản build, loại mạng và kết quả từng hàng. Không lưu SDP, thông tin TURN hoặc ảnh họp thật vào biên bản.

| Tình huống | Kết quả cần quan sát ở cả hai phía |
|---|---|
| Từ chối hoặc chặn quyền | Vẫn vào phòng được. Không tự thu. Có thể mở Cài đặt để cấp lại. |
| Chờ duyệt, từ chối, rời lúc đang xin quyền | Không có publication trước khi vào phòng. Không tự mở lại sau khi rời. |
| Micro, loa, tai nghe, Bluetooth | Chọn đúng đầu vào và đầu ra. Tắt micro dừng truyền. Đổi thiết bị không nhân đôi tiếng. |
| Camera trước, sau, xoay dọc/ngang, đổi liên tục | Không kẹt hình, đúng chiều, không có hai camera cùng hoạt động. |
| Khám phá | Kiểm tra bộ lọc, nền có chữ, ảnh server, sticker thủ công, tay, nét mặt và mẫu cá nhân. Đổi danh mục, đăng nhập lại và thu hồi quyền sticker. Đầu nhận thấy hiệu ứng đã áp dụng. |
| Nhiều người và đổi bố cục | Chỉ nhận video cần xem, nguồn đổi publication được thay, âm thanh liên tục. |
| Màn hình | Kiểm tra hủy, bắt đầu, dừng trong ứng dụng, dừng từ hệ thống, đổi ứng dụng, slide tĩnh và chủ phòng thu hồi quyền. Không còn thông báo sau khi dừng. |
| Mạng yếu, đổi Wi-Fi, TURN, khôi phục WSS | Kiểm tra cặp ICE được chọn, reset, tín hiệu muộn và tốc độ phục hồi. Không tự bật lại nguồn đã thu hồi. |
| Nền, khóa máy, đăng xuất, rời phòng | Camera dừng khi về nền. Rời phòng phải đóng peer, track và dịch vụ foreground. |
| Bản release | Thử R8, quyền, hiệu ứng và hiệu năng trên thiết bị thật. Đo FPS, độ trễ, bộ nhớ và nhiệt trong cuộc gọi dài. |

Bản release của cấu hình phát triển hiện ký bằng khóa debug. Không phát hành bản này lên cửa hàng.
