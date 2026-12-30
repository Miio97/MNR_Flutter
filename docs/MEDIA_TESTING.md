# Kiểm thử media Android

## Trợ lý và nghe bù

Chạy [các bài thử tự động](assistant-android.md) rồi kiểm tra bằng hai tài khoản thử nghiệm. Xin sự đồng ý của người tham gia trước khi thử âm thanh. Không thu log PCM, nội dung chat hoặc lời nói. Ghi phiên bản Android, máy, loại tai nghe và kết quả thực tế vào biên bản.

| Tình huống trên thiết bị | Tiêu chí đạt |
| --- | --- |
| Mở phòng mới, lần đầu bật Vosk | Mic và camera không tự mở. Có trạng thái nạp khi có nguồn âm thanh. Không cần dịch vụ nhận dạng bên ngoài. |
| Đọc câu mẫu bằng hai giọng Việt, cùng lúc có người thứ ba nói | Đối chiếu nguồn, đếm bỏ sót và báo nhầm, đo độ trễ tới thông báo. Thử cả lúc tắt mic và không phát mic. |
| Thử chat, kéo đến tin cũ, ẩn 5 phút, quay ngang, mở bàn phím và đổi sáng tối | Đúng ID tin, không báo lại lịch sử, không che nút, có thể hiện lại trước hạn. |
| Camera trước và sau, xoay máy, thay phông, sticker, giơ tay và mất khung | Không nhân đôi track, không tắt do lỗi model. Hạ tay từ host khi vẫn xòe tay, sau đó hạ tay thật rồi giơ lại. |
| Nhắc chia sẻ, hủy hộp thoại hệ thống, chia sẻ thật và đưa app về nền | Không tự bắt đầu. Trở lại khi đang chia sẻ có tùy chọn dừng. |
| Host bật nghe bù, bên kia bật lưu tạm, phát đồng thời AUDIO và SCREEN_AUDIO | Nghe được cả hai nguồn, không lẫn mic cục bộ. Vẫn lưu phần mới trong lúc phát lại, không nghe hai đường chồng nhau. |
| Loa, tai nghe dây và Bluetooth trong lúc phát, tua, dừng và về trực tiếp | Kiểm tra thiết bị đầu ra, tiếng vọng, độ rõ, tốc độ, cao độ và trạng thái micro. Không tự mở hoặc ngắt micro. |
| Vừa bật MP4, micro, camera, hiệu ứng, chia sẻ vừa nghe bù | MP4 vẫn đúng tiếng và hình. Thu hồi nghe bù xóa ngay âm thanh tạm, không dừng ghi hình đã được phép. |
| Mất mạng ngắn, thu hồi rồi cấp lại trong lúc mất mạng, quá 2 phút, bị mời ra, đăng xuất | Khóa phát đến khi nhận quyền mới. Đổi epoch hoặc kết thúc phiên thì không còn dữ liệu cũ. |
| Lặp vào và thoát 20 lần, chạy hơn 10 phút và thử trên máy yếu | So sánh CPU, RAM native, heap Dart, pin, nhiệt, FPS, số luồng và track. Không tăng liên tục hoặc còn luồng trợ lý sau khi thoát. |

[Kiến trúc](MEDIA_ARCHITECTURE.md) · [Kết nối máy chủ](api/bridge.md) · [Giao thức](api/media_webrtc.md)

## Chia sẻ và tương tác giữa hai thiết bị

1. Đăng nhập bằng hai tài khoản thử nghiệm. Trên máy thành viên, chọn **Chia sẻ** ở thanh điều khiển, hủy một lần rồi thử lại. Chỉ dùng nội dung thử nghiệm. Kiểm tra máy chủ phòng thấy đúng hình, kể cả khi để yên một trang trong 30 giây. Chọn **Dừng** trên thanh điều khiển rồi kiểm tra cả hai máy đã ngừng trình chiếu.
2. Trên Android 10 trở lên, tắt micro, bật chia sẻ âm thanh và phát một đoạn thoại thử trong ứng dụng cho phép thu. Xác nhận đầu kia nghe rõ, không có tiếng phòng phát lại. Tắt riêng âm thanh chia sẻ, kiểm tra hình ảnh vẫn chạy và micro hoạt động độc lập.
3. Dừng từ thanh hệ thống, từ ứng dụng và từ máy chủ phòng trong ba lần chia sẻ riêng. Kiểm tra cả hai luồng đều dừng, thông báo nền biến mất và lần sau cần cấp lại quyền. Lặp lại với phòng cá nhân và phòng nhóm.
4. Chọn **Thêm → Biểu cảm** để gửi từng biểu cảm và **Thêm → Giơ tay** để giơ tay. Kiểm tra tên người gửi, số tay, danh sách khi vào muộn và sau khi kết nối lại. Chủ phòng chạm số người ở đầu phòng rồi chọn **⋮** trên thẻ thành viên để hạ tay, tắt micro hoặc camera, dừng chia sẻ hoặc đổi quyền nhãn dán và ghi hình. Kiểm tra menu vẫn hiện khi cả micro và camera đều tắt. Thử chuyển chủ phòng và mời ra khỏi phòng, kiểm tra tên ở bước xác nhận và quyền của chủ phòng cũ sau khi chuyển.

## Bảng trắng, chú thích và chất lượng cuộc gọi

1. Mở **Thêm → Bảng trắng** bằng hai tài khoản. Chọn **Vừa bảng**, vẽ ở bốn góc, phóng to bằng hai ngón rồi kéo bảng. Kiểm tra không có nét thừa. Thử vẽ hình tô màu, sửa chữ, chèn ảnh, tẩy một phần, hoàn tác rồi làm lại. Xuất PNG khi đang phóng to và kiểm tra đủ bốn góc. Mở lại trên máy thứ hai, bật toàn màn hình, xoay ngang máy và kiểm tra vị trí nét. Chủ phòng tắt quyền chung, cấp lại cho một người, rồi thử chuyển chủ phòng.
2. Chia sẻ một ứng dụng thử, mở **Chú thích màn hình** ở bên nhận và đánh dấu bốn góc. Phóng to khung nhận để kiểm tra nét bám theo hình. Xóa chú thích, kiểm tra bảng trắng còn nguyên. Dừng rồi chia sẻ phiên mới, kiểm tra nét cũ đã hết.
3. Luân phiên nói, im lặng và tắt mic. Ghim một thành viên rồi bỏ ghim để theo dõi người nói tự động. Chạm **biểu tượng sóng ở đầu phòng** để xem chất lượng mạng. So sánh độ trễ, dao động và mất gói với giá trị cao nhất của từng chỉ số trên các luồng WebRTC. Kiểm tra ẩn chỉ số chưa đo được, không liệt kê từng luồng và vẫn có biểu tượng khi chủ phòng nhận yêu cầu vào phòng.
4. Thử giảm băng thông trong môi trường kiểm thử rồi khôi phục. Quan sát các mức camera, kiểm tra micro và trình chiếu vẫn hoạt động. Rời phòng và kiểm tra không còn gửi mức tiếng nói. Thử lại với phòng cá nhân và phòng dùng SFU.

## Ghi hình trong phòng trên Android

1. Dùng hai tài khoản thử nghiệm vào cùng phòng. Thành viên chọn **Thêm → Ghi hình → Xin quyền ghi hình**. Kiểm tra từ chối, xin lại và cấp quyền trên máy chủ phòng.
2. Bắt đầu ghi trên máy thành viên. Kiểm tra cả hai thiết bị thấy chỉ báo. Lần lượt nói từ mỗi máy, tắt mic, bật camera, ghim người khác, chia sẻ rồi dừng chia sẻ màn hình. Lặp lại với máy dọc và ngang. So sánh vị trí ô chính, ô nổi, nhãn tên, avatar người tắt camera và toàn bộ vùng trình chiếu trong MP4. Với bản ghi ngang, chia sẻ nội dung 16:9 và tắt cả hai camera. Kiểm tra bốn góc nội dung hiển thị đầy đủ và hai thẻ tên cùng kích thước nằm bên dưới. Đổi nguồn sang 4:3 để kiểm tra cột bên phải, bật lại camera và dừng chia sẻ để kiểm tra bố cục phòng được khôi phục. Thử xoay giữa bản ghi và kiểm tra video không méo. Chat và hộp thoại riêng không được tự ghép vào bản ghi.
3. Chạm chỉ báo để tạm dừng vài giây, tiếp tục rồi **Dừng và lưu bản ghi**. Mở **Bản ghi** trên máy vừa ghi, kiểm tra hình, tiếng, đoạn tắt mic, thời lượng trừ lúc tạm dừng, tua và phát lại sau khi mở lại ứng dụng.
4. Thử từng trường hợp thu hồi quyền, rời phòng, mất kết nối và ẩn hoàn toàn ứng dụng khi đang ghi. Nếu đang dùng Hình trong hình, kiểm tra chỉ báo ghi vẫn hiện rồi đóng cửa sổ nổi. Kiểm tra video kết thúc và không tự bắt đầu lại. Đổi tài khoản để kiểm tra thư viện riêng.

Các bài [live_recording_controller_test.dart](../test/live_recording_controller_test.dart) và [recording_feature_test.dart](../test/recording_feature_test.dart) kiểm tra trạng thái ghi, quyền và vòng đời tệp.

## Kiểm tra trong repo Flutter

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --concurrency=2
flutter build apk --debug --no-pub
flutter build apk --release --no-pub
```

Bài [recording_layout_test.dart](../test/recording_layout_test.dart) kiểm tra vùng trình chiếu, vị trí thẻ thành viên và bố cục khi dừng chia sẻ. Bài [android_media_test.dart](../test/android_media_test.dart) kiểm tra SDP sau khi gom ICE, lệnh phát ba loại, hủy yêu cầu, ghép DIRECT_ANSWER và phép xử lý ảnh. [effects_camera_test.dart](../test/effects_camera_test.dart) kiểm tra quyền, phòng chờ, lệnh chủ phòng và chọn nguồn theo bố cục. Bài tích hợp [bridge_live_test.dart](../test/bridge_live_test.dart) cần cấu hình thử nghiệm riêng. Không đưa mật khẩu hoặc chứng chỉ cá nhân vào Git.

## Camera và tác vụ nền

Dùng [vision_probe.dart](../tool/vision_probe.dart) trên máy ảo Android dành riêng cho kiểm thử, có camera trước giả lập. Nếu chạy trực tiếp từ dự án, Flutter sẽ cài bản thử cùng mã gói với ứng dụng chính. Tránh chạy trên điện thoại đang sử dụng. Cấp quyền camera cho bản thử trước khi chạy bài có camera.

```powershell
flutter run -d emulator-5554 -t tool/vision_probe.dart --dart-define=MMR_VIRTUAL_CAMERA=true
```

Kiểm tra log `MMR_VISION_PROBE`. Công cụ nạp mô hình mặt, tay và tư thế bằng ảnh tổng hợp, thử nhận kết quả trên luồng camera, chờ WorkManager hoàn tất rồi mở lại camera hai lần. Lần cuối bật nhận diện trước khi mở camera. Cần thấy `background task OK`, `after worker camera OK`, `reopened camera OK` và `END errors=0`. Bỏ cờ `MMR_VIRTUAL_CAMERA` để chỉ chạy ảnh tổng hợp. Bài này không đo độ chính xác của cử chỉ hoặc nhận diện khuôn mặt.

Kết quả trên máy ảo Android 13 (API 33, x86_64, debug) với gói kiểm thử riêng

| Tình huống | Trước sửa | Sau sửa |
|---|---|---|
| Nạp ba mô hình cục bộ, trước và sau tác vụ nền | Đạt | Đạt |
| Bật nhận diện sau khi mở camera lần đầu | Đạt | Đạt |
| Mở lại camera và bật nhận diện sau tác vụ nền | Lỗi `NullPointerException` khi lấy track WebRTC | Đạt |
| Bật sẵn nhận diện rồi mở lại camera sau tác vụ nền | Chưa đo | Đạt |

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

## Nhãn dán trên khung hình cận mặt

Chạy `flutter test --no-pub test/sticker_frame_test.dart` để thử trường hợp có điểm mắt nhưng thiếu điểm tư thế, nhãn trên đầu, kích hoạt bằng tay, thay đổi danh mục và thu hồi quyền. Trên Android, dùng ảnh mẫu trong ứng dụng để thử riêng bước xử lý ảnh. Khi thử với camera thật, chọn lần lượt kính và vương miện. Đưa mặt gần mép trên khung, nghiêng đầu, bật thêm bộ lọc, tắt rồi mở camera và kiểm tra cả hình ở máy nhận.

Trong lần thử bằng MediaPipe trên Android với ba ảnh cắt cận mặt, mỗi ảnh được đưa qua bộ lọc 18 lần, cách nhau khoảng 100 ms. Vương miện tác động đến 0/54 khung hình trước khi sửa và 50/54 khung hình sau khi sửa, tính cả lúc khởi động nhận diện. Đây là phép thử ảnh tĩnh trên máy ảo, chưa đo luồng video từ webcam vật lý.

## Ký bản Android và xác minh liên kết

Khi thiếu cấu hình ký, Gradle tạo APK release **chưa ký**. Dùng APK debug để cài thử. Muốn cài bản release, cung cấp đủ bốn biến môi trường `MMR_STORE_FILE`, `MMR_STORE_PASSWORD`, `MMR_KEY_ALIAS`, `MMR_KEY_PASSWORD` hoặc các khóa `storeFile`, `storePassword`, `keyAlias`, `keyPassword` trong `android/key.properties` cục bộ. Đường dẫn tệp khóa là đường dẫn tuyệt đối hoặc tương đối với thư mục `android`. Không đưa tệp khóa và mật khẩu vào Git. Kiểm tra chữ ký bằng `apksigner verify --print-certs` trước khi cài. Các bước cài release ở phần lịch sử chỉ áp dụng với APK đã ký cùng khóa.

Khi ứng dụng báo mã xác minh 1024, kiểm tra URL [assetlinks.json](https://minimeetingroom.duckdns.org/.well-known/assetlinks.json) trên đúng tên miền. Lần kiểm tra này nhận HTTP 404. Phía triển khai tên miền cần phục vụ trực tiếp JSON ở đường dẫn đó, gắn quyền `delegate_permission/common.handle_all_urls` cho `android_app` có package `com.minimeeting.mnr_flutter` và SHA-256 của chứng chỉ ký bản cài đặt. Sau khi triển khai, chạy `adb shell pm verify-app-links --re-verify com.minimeeting.mnr_flutter`, chờ và kiểm tra lại bằng `adb shell pm get-app-links com.minimeeting.mnr_flutter`. Mở liên kết mời thực tế để kiểm tra hành vi. Không ép trạng thái verified qua ADB.

Trong quá trình build, Flutter cảnh báo `flutter_webrtc` 1.8.0 còn áp dụng Kotlin Gradle Plugin. Kiểm tra [changelog của plugin](https://pub.dev/packages/flutter_webrtc/changelog) và kiểm thử lại JNI, R8, ghi hình, hiệu ứng, camera và chia sẻ trước khi nâng phiên bản.
