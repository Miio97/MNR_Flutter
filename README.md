# Mini Meeting Room · Bàn giao Flutter Mobile

**Android · [Trợ lý cuộc họp và Nghe bù](docs/assistant-android.md)** — Trong phòng thật, mở **Thêm → Trợ lý cuộc họp** hoặc **Thêm → Nghe bù**. Nhận diện giọng nói, cử chỉ, bảo vệ camera và lưu âm thanh mặc định tắt. Build Android cần có `android/app/src/main/assets/vosk-vn.zip` trong repo. Xem [cách kiểm tra trên thiết bị](docs/MEDIA_TESTING.md).

**Tích hợp backend** · [Hướng dẫn API và lộ trình thử](docs/api/README.md) · [OpenAPI cho HTTPS](docs/api/openapi.yaml) · [Bản tin WSS](docs/api/signaling.md) · [Dữ liệu mẫu](docs/api/examples/README.md)

Ứng dụng **MNR_Flutter** tập trung vào Android. Giao diện và logic ứng dụng viết bằng Dart, dùng chung backend Java với Web và Desktop. iOS được hoãn đến sau khi Android ổn định.

**Đã có [lớp kết nối Mobile – Java](docs/api/bridge.md)**, các model nghiệp vụ và khung Android/iOS. Ứng dụng hỗ trợ [đăng ký, đăng nhập, quên mật khẩu và dùng tài khoản đã lưu](docs/api/authentication.md). Mỗi nhóm dùng chung `SessionScope.of(context)`.

Đăng nhập bằng **tên đăng nhập** đúng chữ hoa, chữ thường. Email dùng để nhận OTP. Khi chọn **Lưu tài khoản**, ứng dụng lưu phiên trong kho bảo mật của thiết bị và xác minh lại với Java khi mở ứng dụng. **Đổi tài khoản** giữ phiên để chọn lại. **Đăng xuất** bỏ lưu tài khoản đang dùng và yêu cầu máy chủ thu hồi phiên. Sau khi đăng nhập, ứng dụng mở sảnh 5 tab (Trang chủ, Bản ghi, Khám phá, Lịch họp, Cài đặt Sáng/Tối) và kết nối sang giao diện trong cuộc họp. Trên [thanh điều hướng đáy](lib/ui/components/home_nav_bar.dart), tab đang chọn mở rộng để hiện tên bên cạnh biểu tượng.

**[Ghi hình cuộc họp trên Android](docs/MEDIA_ARCHITECTURE.md#ghi-hình-cuộc-họp)** · Trong phòng, chọn **Thêm → Ghi hình → Bắt đầu ghi hình**. Thành viên cần xin quyền chủ phòng. Chạm chỉ báo ghi hình để tạm dừng, tiếp tục hoặc **Dừng và lưu bản ghi**. File MP4 xuất hiện trong tab **Bản ghi** của tài khoản trên thiết bị đã ghi. Bản ghi giữ bố cục các ô video trong phòng. Khi có người chia sẻ màn hình, bản ghi ưu tiên hiển thị trọn nội dung và xếp các ô thành viên bên dưới hoặc bên phải. Ứng dụng dừng ghi khi bị ẩn hoàn toàn, rời phòng, mất kết nối hoặc bị thu hồi quyền.

**[Hồ sơ và bảo mật](docs/api/account.md)** mở từ ảnh đại diện trên Trang chủ hoặc thẻ tên trong Cài đặt. Khi thay đổi tên hiển thị, tên đăng nhập hoặc email, nhấn **Lưu thay đổi**. Xác minh email mới bằng OTP. Ảnh chụp hoặc ảnh từ thư viện được xem trước và lưu riêng. Vào **Cài đặt → Đổi mật khẩu** để dùng mật khẩu hiện tại hoặc chọn **Quên mật khẩu?** để nhận mã qua email. Sau khi đổi, các thiết bị khác cần đăng nhập lại.

**Cài đặt → Thiết bị cuộc họp** cho phép chọn camera trước/sau, mic và loa ưu tiên cho lần vào phòng tiếp theo. Có ba lựa chọn mic gồm **Mic trên máy** (mặc định), **Mic tai nghe có dây** và **Mic Bluetooth**. Chạm **Làm mới danh sách** để kiểm tra thiết bị sau khi kết nối. Khi chọn Bluetooth, hãy cấp quyền **Thiết bị ở gần** nếu Android yêu cầu. Nếu thiếu thiết bị đã chọn, ứng dụng dùng thiết bị khả dụng và giữ lựa chọn cho lần sau. Android có thể ghép mic và loa của cùng tai nghe Bluetooth. Các lựa chọn này, giao diện và chấm thông báo được lưu riêng theo tài khoản và máy chủ trên thiết bị.

**Cài đặt → Trợ giúp và phản hồi** mở màn hình **Gửi và xem phản hồi**. Android cho phép chọn, xem trước và gỡ một ảnh trước khi gửi. Xem trạng thái và câu trả lời trong **Phản hồi đã gửi**. Xem [hợp đồng phản hồi qua WebSocket](docs/api/notification.md).

Xem [cách thử công cụ cuộc họp trên Android](docs/MEETING_TOOLS.md) để kiểm tra con trỏ, chọn đối tượng, quét màn hình, tìm kiếm, cửa sổ nổi và mốc bản ghi.

Chạy `flutter run` để kết nối [máy chủ AWS](https://minimeetingroom.duckdns.org) qua HTTPS và WSS trên cổng 443. Không cần cùng Wi-Fi với Backend. Nếu trước đây chạy bằng `--dart-define-from-file`, hãy bỏ cấu hình LAN cũ và khởi chạy lại. Xem [cách đổi môi trường](docs/api/bridge.md).

**[Khám phá](docs/EXPLORE.md)** dùng danh mục do Java công bố. Thử bộ lọc, nhãn dán và hình nền bằng camera, chọn **Áp dụng** rồi vào phòng bằng mã của máy chủ. Ứng dụng xử lý hình ảnh trên máy trước khi gửi tới người khác.

Trên Trang chủ, **Vào phòng** mở lịch qua máy chủ. Trong **Phòng gần đây**, chỉ chủ phòng thấy mũi tên **Mở lại phòng** sau khi máy chủ dọn xong phiên cũ. Chạm mũi tên hoặc thẻ phòng để mở lại. Nếu mất WSS, ứng dụng báo lỗi kết nối. Android và iOS đã có cấu hình nhận [liên kết mời](docs/JOIN_MEETING.md#lien-ket-moi). Cần xác minh tên miền cho từng bản ký phát hành.

**[Tham gia cuộc họp](docs/JOIN_MEETING.md)** hướng dẫn phân biệt phòng thật với bản mẫu. Phòng thật dùng `flutter_webrtc` cho camera, micro, loa, hình ảnh và chia sẻ màn hình. Xem [kiến trúc Android](docs/MEDIA_ARCHITECTURE.md) và [quy trình nghiệm thu](docs/MEDIA_TESTING.md).

Thanh điều khiển tự ẩn sau 5 giây không thao tác. Chạm vào vùng video để hiện lại, chạm lần nữa để ghim người nói. Khi đang giữ tay trên màn hình hoặc bật điều hướng hỗ trợ tiếp cận, thanh luôn hiện.

Trên thanh điều khiển, chọn **Chia sẻ** để mở tùy chọn trình chiếu và âm thanh. Khi đang chia sẻ màn hình, chọn **Dừng** để kết thúc ngay. Dùng **Chat** để trò chuyện, chạm tên phòng để xem thông tin và chạm số người ở đầu phòng để xem danh sách thành viên.

**Thêm** tập hợp các ô Giơ tay, Biểu cảm, Hiệu ứng, Bảng trắng, Mini Game và Ghi hình tùy quyền. Mở **Chat → Tệp chia sẻ** để gửi và nhận tệp. Nút Chat đếm cả tin nhắn và tệp chưa xem. Mở **Thêm → Hiệu ứng** rồi chạm vào bộ lọc, hình nền hoặc nhãn dán để đổi ngay trên video đang phát. Đóng bảng sẽ giữ lựa chọn cuối cùng.

**Cửa sổ nổi** tự mở khi về màn hình chính trong phòng họp trên thiết bị Android hỗ trợ và cho phép Hình trong hình. Cửa sổ ưu tiên màn hình người khác đang chia sẻ, sau đó đến người được ghim hoặc đang nói. Chạm để mở rộng, hoặc mở lại ứng dụng để tiếp tục thao tác. Rời phòng sẽ tắt chế độ này.

**Bảng trắng** mở từ **Thêm → Bảng trắng**. Thanh công cụ nổi ở cạnh dưới khi cầm dọc và chuyển sang trái khi xoay ngang. Chạm vào tỷ lệ ở góc trên bên phải để chọn **Vừa bảng** (xem đủ bảng 16∶9), **Lấp đầy** (mặc định 100%) hoặc **Toàn màn hình** (ẩn các thanh công cụ). Dùng hai ngón tay để thu phóng và di chuyển hoặc chọn **Kéo** để di chuyển bằng một ngón. Thao tác xem chỉ ảnh hưởng đến thiết bị của bạn.

Chạm lại **Bút** để ẩn hoặc hiện bảng màu nhanh khi cầm dọc, hoặc mở phần chỉnh nét khi cầm ngang. Menu **⋮** có các tùy chọn theo công cụ như màu, độ dày, tô hình và độ rộng tẩy. **Hình học** gồm đường thẳng, mũi tên, chữ nhật và elip. Chọn **Tẩy → Xóa nét** hoặc **Tẩy một phần**. Hoàn tác và Làm lại ở đầu bảng. Đưa ảnh JPEG hoặc PNG tối đa 512 KB vào Tệp của phòng trước khi chèn. Chủ phòng mở **⋮ → Quyền vẽ** để cấp quyền cho mọi người hoặc từng người. **⋮ → Xuất ảnh PNG** chia sẻ toàn bộ bảng, không kèm lưới chấm và công cụ nổi.

**Văn bản trên bảng trắng**. Chọn **T** rồi chạm vào bảng để mở khung nhập. Kéo biểu tượng bốn mũi tên để đổi vị trí, bấm **✓** để lưu hoặc **×** để hủy. Khi vẫn chọn **T**, chạm chữ đã lưu để sửa hoặc kéo trực tiếp chữ để di chuyển. Chủ phòng và người viết có thể sửa khi có quyền vẽ.

**Chú thích màn hình** mở từ nút bút ở khung trình chiếu hoặc **Thêm → Chú thích màn hình**. Nét vẽ trên màn hình và trên bảng trắng được lưu ở hai lớp riêng. Trên máy phát toàn màn hình, trình chỉnh sửa chỉ hiện lớp nét để tránh lặp hình. Thiết bị nhận hiển thị nét trên video.

**Chất lượng mạng** hiển thị bằng ba vạch sóng ở đầu phòng. Chạm vào biểu tượng để xem độ trễ, dao động và tỷ lệ mất gói. Chỉ số nào chưa đo được sẽ được ẩn. Khi cả ba vạch màu xám, ứng dụng đang chờ số liệu. Ứng dụng tự giảm chất lượng camera khi mạng yếu.

Trong danh sách thành viên, chủ phòng bấm **⋮** bên phải từng người để tắt micro, tắt camera, hạ tay, dừng chia sẻ, cấp hoặc thu hồi quyền dùng nhãn dán và ghi hình. Các mục hiển thị theo trạng thái của người đó. **Chuyển chủ phòng** và **Mời ra khỏi phòng** cần xác nhận đúng người đã chọn. **Tắt micro tất cả** áp dụng cho mọi người trừ chủ phòng. Thành viên có thể tự bật lại micro.

Mở **Thêm → Cài đặt** để bật hoặc tắt chế độ duyệt, khóa phòng hoặc kết thúc cuộc họp. Để duyệt yêu cầu vào phòng, chạm biểu tượng đồng hồ ở đầu phòng khi có người chờ hoặc mở **Thêm → Quản lý phòng chờ**. Chạm tên phòng để sao chép mã hoặc chọn **Mời thành viên** để gửi thông báo trong ứng dụng theo địa chỉ email.

Mở **Thêm → Mini Game** để xem [trò chơi trong phòng](docs/api/game.md). Chủ phòng chọn Vòng quay, Đua vịt hoặc Roulette, thời lượng từ 1 đến 60 giây và ít nhất hai người chơi. Máy chủ quyết định kết quả. Khi vào muộn hoặc kết nối lại, ứng dụng phát tiếp theo thời gian máy chủ.

Android dùng MediaPipe cho hình ảnh và [Vosk tiếng Việt](docs/assistant-android.md) cho giọng nói. Mô hình khuôn mặt, bàn tay và tư thế có sẵn trong APK. Khi gặp cảnh báo bộ lọc, hãy [kiểm tra luồng camera sau khi tác vụ nền chạy](docs/MEDIA_TESTING.md#camera-và-tác-vụ-nền).

Khi chủ phòng kết thúc cuộc họp, Android tự dừng media và trở về sảnh. Xem [cách kiểm tra khi đóng phòng và kết nối lại](docs/JOIN_MEETING.md#khi-cuộc-họp-kết-thúc). Chạy `flutter test test/room_flow_test.dart test/join_meeting_test.dart` để kiểm tra luồng này bằng dữ liệu mô phỏng.

### Xem phòng họp khi chưa có máy chủ

Từ thư mục chứa `pubspec.yaml`, mở máy ảo Android hoặc kết nối điện thoại rồi chạy

```shell
flutter pub get
flutter run -t lib/meeting_preview.dart
```

Chọn **Họp nhóm** để vào thẳng phòng mẫu. Không cần đăng nhập, chứng chỉ hoặc cấu hình API. Nếu trước đó đang chạy `lib/main.dart`, dừng ứng dụng rồi chạy lại bằng lệnh trên. Hot reload không đổi điểm khởi chạy.

Lệnh `flutter run` mở ứng dụng chính và cần đăng nhập với [máy chủ đã cấu hình](docs/api/bridge.md). Chọn **Trang chủ → Tham gia** và nhập mã hoặc liên kết do chủ phòng cung cấp.

- [Khởi chạy và kiểm tra](#khoi-chay)
- [Phân công và tiêu chí nghiệm thu](#phan-cong)
- [Các thư mục và file nền tảng](#nen-tang)
- [Cách dùng model hiện có](#model)
- [Nhiệm vụ của từng file API, Controller và Service](#nhiem-vu)
- [Luồng tích hợp và quy tắc dữ liệu](#tich-hop)

<a id="khoi-chay"></a>
## 1. Khởi chạy và kiểm tra

Môi trường đã dùng trên Windows gồm Flutter 3.50.2 và Dart 3.14.2. Tên package Dart là `mnr_flutter`. Thư mục dự án có `pubspec.yaml` ở ngay cạnh `README.md`.

Mở terminal tại gốc **repo Mobile**. Nếu đặt cạnh dự án chính thì đường dẫn là `MiniMeetingRoom/mobile_client/MNR_Flutter/`. Kiểm tra kết quả lệnh đầu trỏ đúng vào repo này trước khi thao tác Git.

```shell
git rev-parse --show-toplevel
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run
```

- Android cần SDK 37 để biên dịch. Mức tối thiểu lấy từ Flutter (API 24 với bộ công cụ đang dùng). Lệnh `flutter build apk --debug` tạo `build/app/outputs/flutter-apk/app-debug.apk`.
- iOS chỉ còn khung nền tảng. Bộ xử lý camera Android dùng JNI. Chưa có bộ xử lý tương ứng cho iOS.
- Android dùng `com.minimeeting.mnr_flutter`, iOS dùng `com.minimeeting.mnrFlutter`. Đây là mã định danh khởi tạo để phát triển. Cần thống nhất trước khi ký phát hành hoặc đăng ký dịch vụ thông báo.
- Repo cha bỏ qua `/mobile_client/`. Khi lấy dự án ở máy mới, clone repo Mobile riêng. Các lệnh kiểm thử trong repo Mobile không cần repo cha. Không đưa vào Git tệp cấu hình máy, khóa ký, token hoặc thư mục build.

**Kiểm tra** — Xem [kết nối Java](docs/api/bridge.md#kiem-thu) và [kiểm thử media](docs/MEDIA_TESTING.md). Bài thử trên máy ảo sử dụng hai kết nối cục bộ. Việc nghiệm thu liên thiết bị cần hai tài khoản thử.

<a id="phan-cong"></a>
## 2. Phân công đề xuất và điều kiện bàn giao giữa các nhóm

Các chữ A–G là nhóm việc, có thể gộp tùy nhân lực. Trưởng nhóm điền người phụ trách trước khi bắt đầu. Các tiêu chí dưới đây dành cho phần sẽ triển khai.

| Nhóm | Người nhận | Phạm vi | Phụ thuộc và kết quả cần kiểm chứng |
|---|---|---|---|
| A | … | Nền tảng, HTTPS, WSS, lưu trữ, quyền, cấu hình và giao diện dùng chung | Làm trước. Đọc được cấu hình, xử lý lỗi mạng, ghép đúng phản hồi theo requestId. Phối hợp B xác thực WSS. |
| B | … | Đăng ký, OTP, đăng nhập, tài khoản, cài đặt | Dùng A. Đăng nhập bằng tài khoản thử, mở lại ứng dụng vẫn xác minh được phiên, đăng xuất dọn dữ liệu của tài khoản đó. |
| C | … | Sảnh, lịch sử, tạo và tham gia phòng, thành viên, chuyển host | Dùng A và B. Hai thiết bị vào cùng phòng, kiểm tra duyệt, khóa, mất kết nối, chuyển host và đóng phòng. |
| D | … | Chat và tệp | Dùng phiên của C. Không trùng tin khi nhận cả ACK và push. Truyền hai chiều với Desktop, hủy và tải tiếp đúng tệp. |
| E | … | Camera, thoại, chia sẻ màn hình và chất lượng mạng | Dùng quyền từ A và phiên từ C. Kiểm thử trên thiết bị thật, kiểm tra hình và tiếng hai chiều, giải phóng thiết bị sau khi rời. |
| F | … | Lịch hẹn, hộp thư và lời mời | Dùng A và B. Kiểm tra ngày Việt Nam, khung giờ mở và số chưa đọc. Phối hợp C để mở cuộc họp. |
| G | … | Hiệu ứng, ghi hình, cộng tác và trò chơi | Dùng C và E theo chức năng. Kiểm tra quyền trước khi xử lý, cô lập dữ liệu giữa các phòng. |

**Mốc đầu tiên nên hoàn thành** là đăng nhập → sảnh → tạo phòng → tham gia từ Web hoặc Desktop → gửi một tin → rời phòng. Dùng [dữ liệu mẫu](test/fixtures/server.json) để phát triển giao diện và model trong lúc nhóm A hoàn thiện kết nối.

Mỗi nhóm phụ trách màn hình và các thành phần giao diện thuộc nghiệp vụ của mình. Trạng thái dùng `ChangeNotifier`. Media dùng phiên WSS chung của ứng dụng và các kết nối WebRTC riêng theo loại luồng.

<a id="nen-tang"></a>
## 3. Thư mục và file nền tảng

| Vị trí | Trách nhiệm |
|---|---|
| [`lib/main.dart`](lib/main.dart) | Tạo một SessionService, cung cấp SessionScope, quản lý vòng đời ứng dụng và màn hình đầu tiên. |
| [`lib/config.dart`](lib/config.dart) | HTTPS mặc định `https://minimeetingroom.duckdns.org`, WSS từ server, Origin, chứng chỉ công khai và tạo ID yêu cầu. |
| [`android/`](android/) | Vỏ Flutter Android, Gradle, MediaPipe Tasks và [quyền hệ thống](android/app/src/main/AndroidManifest.xml). |
| [`ios/`](ios/) | Vỏ ứng dụng iOS, Xcode, Swift và [Info.plist](ios/Runner/Info.plist). |
| [`assets/images/`](assets/images/), [`icons/`](assets/icons/), [`fonts/`](assets/fonts/) | Tài nguyên ứng dụng đã khai báo theo thư mục. Khi có font, thêm tên họ và biến thể vào pubspec. |
| [`pubspec.yaml`](pubspec.yaml), [`pubspec.lock`](pubspec.lock) | Khai báo package, SDK, tài nguyên và cố định phiên bản thư viện của ứng dụng. |
| [`analysis_options.yaml`](analysis_options.yaml) | Quy tắc phân tích Dart. |
| [`.gitignore`](.gitignore), [`.metadata`](.metadata) | Loại dữ liệu sinh ra khi build và lưu thông tin dự án để Flutter quản lý nâng cấp. |
| [`test/model_contract_test.dart`](test/model_contract_test.dart) | Đọc dữ liệu mẫu, kiểm tra kiểu ID, trạng thái, tin nhắn, tệp, lịch và đơn vị đo. |
| [`test/fixtures/server.json`](test/fixtures/server.json) | Dữ liệu giả tạo bằng Gson, các record Java, RoomChatStore và FileCatalog. Token, mã phòng và thông tin người dùng đều là mẫu. |
| [`test/widget_test.dart`](test/widget_test.dart) | Kiểm tra các màn hình xác thực với phản hồi giả lập. [Kiểm thử API](test/auth_api_test.dart) và [kiểm thử phiên](test/saved_sessions_test.dart) chạy ngoại tuyến. |

### Giao diện trong `lib/ui/`

| Thư mục | Khi sử dụng | Ví dụ sắp triển khai |
|---|---|---|
| [`screens/`](lib/ui/screens/) | Màn hình có điều hướng riêng | Đăng nhập, trang chủ, phòng họp |
| [`components/`](lib/ui/components/) | Thành phần ghép vào màn hình | Ô video, thanh công cụ, thẻ phòng |
| [`dialogs/`](lib/ui/dialogs/) | Quyết định cần xác nhận | Rời phòng, chuyển host, đóng phòng |
| [`sheets/`](lib/ui/sheets/) | Bảng trượt từ dưới lên | Chat, thành viên, duyệt, tệp |
| [`overlays/`](lib/ui/overlays/) | Nội dung nổi trên màn hình | Thống kê mạng, biểu cảm, trạng thái kết nối lại |
| [`theme/`](lib/ui/theme/) | Quy chuẩn hiển thị dùng chung | Màu, kích thước chữ, giao diện sáng và tối |

Các tệp `.gitkeep` chỉ giữ thư mục trống trong Git. Đóng một sheet hoặc dialog không kết thúc phiên họp.

<a id="model"></a>
## 4. Model đã triển khai

Mỗi model đọc **đúng đối tượng JSON bên trong phản hồi**. Với WSS, tầng signaling kiểm tra phong bì trước khi chuyển `body` cho nhóm nghiệp vụ. Các file này không mở kết nối, không ghi cache và không truy vấn MySQL.

| File | Kiểu dữ liệu và cách sử dụng |
|---|---|
| [`game.dart`](lib/model/game.dart) | `GameState` giữ phiên, thứ tự người chơi, thời điểm bắt đầu và chỉ số người thắng. Phiên bản trò chơi độc lập với phiên bản phòng. |
| [`user.dart`](lib/model/user.dart) | `AuthResponse` nhận kết quả auth hoặc danh sách phòng. `User` nhận thông tin công khai trong `user`. Có thể thiếu email hoặc người dùng khi xác thực thất bại. Token và mã xác nhận nằm ngoài User. |
| [`room.dart`](lib/model/room.dart) | `CreateRoomRequest` tạo body gửi đi. `RoomPreview` đọc `preview`. `Room` đọc snapshot trong `room`. `RoomJoinReply` đọc `body.join`. `RoomType.fromCode` nhận cả mã loại phòng cũ. |
| [`room.dart`](lib/model/room.dart) | `RoomInfo` cho sảnh và `collaborationRoom`. `RoomCatalog` cho danh sách hoặc thay đổi. `RoomDelta` đọc `body.delta`. `AdmissionState` đọc `body.admission` gồm `RoomResponse` và `RoomView` phục vụ quản lý phòng. |
| [`participant.dart`](lib/model/participant.dart) | `Participant` là thành viên phiên họp. `MediaState` tách trạng thái yêu cầu và phát thật. `RoomParticipant` là danh tính tài khoản. `AdmissionMember` dùng trong danh sách thành viên và chờ duyệt. |
| [`message.dart`](lib/model/message.dart) | `ChatSend` tạo nội dung gửi. `ChatAck` đọc xác nhận và trạng thái. `Message` đọc tin đẩy và lịch sử. Tin lịch sử có thể thiếu `clientMessageId`. |
| [`meeting_file.dart`](lib/model/meeting_file.dart) | `MeetingFile` chứa metadata công khai. `FilePage` cho trang danh sách. `FileDelta` cho thay đổi theo phiên bản. Không lưu nội dung nhị phân trong model. |
| [`schedule.dart`](lib/model/schedule.dart) | `ScheduleBoard` đọc `SCHEDULE_VIEW`. `Schedule` đọc từng lịch và `body.meeting`. Ngày lịch là chuỗi theo giờ Việt Nam. Thời điểm lưu UTC. Không có giờ kết thúc. |
| [`network_stats.dart`](lib/model/network_stats.dart) | `NetworkStats` chứa một chiều của một luồng trên máy. RTT và jitter tính bằng ms, mất gói theo %, bitrate theo bit/s. Trường `bitrateKbps` phục vụ hiển thị. Dữ liệu thiếu hoặc ngoài miền là null. |
| [`effect.dart`](lib/model/effect.dart) | `EffectItem`, `EffectPage` và `EffectChoice` cho danh mục đã công bố và lựa chọn theo tài khoản. |

### Ví dụ sử dụng trong API hoặc Controller

```dart
import 'package:mnr_flutter/model/room.dart';

RoomJoinReply readJoin(Map<String, dynamic> body) {
  return RoomJoinReply.fromJson(body['join'] as Map<String, dynamic>);
}
```

| Trường | Kiểu | Dùng ở đâu |
|---|---|---|
| `RoomInfo.id` hoặc `Room.databaseRoomId` | int | Điều khiển phòng qua HTTPS, metadata tệp |
| `Room.roomId` | String | Phiên WSS, đăng ký media và khôi phục kết nối |
| `Room.joinCode` hoặc `RoomInfo.code` | String | Mã mời hiển thị cho người dùng |
| `Participant.participantId` | String | Thành viên trong đúng phiên họp, chuyển host |
| `RoomParticipant.userId` | int | Danh tính tài khoản, danh sách duyệt |
| `Message.id` và `clientMessageId` | int và String | ID tin do server cấp và mã đối chiếu do client tạo |

Khi giải mã, API cần kiểm tra mã lỗi trước khi tạo model thành công. Trường bắt buộc sai kiểu có thể phát sinh `TypeError`, lỗi định dạng có thể phát sinh `FormatException`. Chặn chúng ở biên nhận dữ liệu và thông báo lỗi phù hợp. Không dùng giá trị mặc định để biến yêu cầu thất bại thành thành công.

<a id="nhiem-vu"></a>
## 5. Trách nhiệm từng file

**UI → Controller → API hoặc Service.** UI hiển thị và nhận thao tác. Controller điều phối trạng thái. API đóng gói yêu cầu mạng. Service thao tác với thiết bị hoặc xử lý kỹ thuật. Model trao đổi dữ liệu giữa các phần. Tùy chọn giao diện cục bộ có thể chỉ cần Controller và Storage.

### `lib/api/` · 4 file dùng chung và 12 API nghiệp vụ

| File | Nhóm | Nhiệm vụ cần triển khai |
|---|---|---|
| [`api_client.dart`](lib/api/api_client.dart) | A | Đã có HTTPS /api/v1, Bearer, Idempotency-Key, JSON và truyền byte. |
| [`signaling_client.dart`](lib/api/signaling_client.dart) | A | Đã có WSS /signaling, xác thực, heartbeat, requestId, sự kiện và kết nối lại. |
| [`api_exception.dart`](lib/api/api_exception.dart) | A | Lỗi chung cho HTTPS, WSS và phiên. |
| [`connection_state.dart`](lib/api/connection_state.dart) | A | Trạng thái kết nối signaling. |
| [`auth_api.dart`](lib/api/auth_api.dart) | B | Gửi yêu cầu đăng ký, gửi lại và xác minh OTP, đăng nhập và khôi phục mật khẩu. SessionService quản lý việc khôi phục và kết thúc phiên. |
| [`account_api.dart`](lib/api/account_api.dart) | B | Trao đổi thông tin tài khoản và ảnh đại diện với Backend. |
| [`room_api.dart`](lib/api/room_api.dart) | C | Tra cứu mã phòng, tạo, mở lại phòng và đăng ký nhận danh sách phòng. |
| [`meeting_api.dart`](lib/api/meeting_api.dart) | C | Tham gia, khôi phục, rời phòng và gửi lệnh quản lý thành viên, chờ duyệt. |
| [`chat_api.dart`](lib/api/chat_api.dart) | D | Gửi CHAT_SEND, nhận CHAT_MESSAGE, truy vấn CHAT_HISTORY và CHAT_STATUS. |
| [`file_api.dart`](lib/api/file_api.dart) | D | Đóng gói khung MMRF qua HTTPS và đồng bộ danh sách tệp qua WSS. |
| [`media_api.dart`](lib/api/media_api.dart) | E | Lấy cấu hình ICE và trao đổi tín hiệu phát, nhận hoặc dừng media qua WSS. |
| [`schedule_api.dart`](lib/api/schedule_api.dart) | F | Gửi yêu cầu xem, đặt, sửa, hủy và mở lịch hẹn qua WSS. |
| [`notification_api.dart`](lib/api/notification_api.dart) | F | Đồng bộ hộp thư, lời mời, trạng thái đã đọc và yêu cầu xóa thông báo. |
| [`effect_api.dart`](lib/api/effect_api.dart) | G | Trao đổi danh mục hiệu ứng và nhận thay đổi từ máy chủ. |
| [`collaboration_api.dart`](lib/api/collaboration_api.dart) | G | Giơ tay, biểu cảm, bảng trắng, chú thích và tín hiệu người nói qua WSS. |
| [`game_api.dart`](lib/api/game_api.dart) | G | Gửi lệnh trò chơi và nhận trạng thái do máy chủ xác nhận. |

### `lib/controller/` · 16 file

| File | Nhóm | Nhiệm vụ cần triển khai |
|---|---|---|
| [`auth_controller.dart`](lib/controller/auth_controller.dart) | B | Điều phối đăng nhập, OTP, khôi phục phiên và dọn phiên khi đăng xuất. |
| [`account_controller.dart`](lib/controller/account_controller.dart) | B | Quản lý trạng thái hồ sơ, đổi mật khẩu và ảnh đại diện. |
| [`home_controller.dart`](lib/controller/home_controller.dart) | C | Đồng bộ sảnh, lịch sử và danh sách phòng theo watchId và revision. |
| [`room_controller.dart`](lib/controller/room_controller.dart) | C | Điều phối tạo phòng, nhập mã, xem trước và chờ chủ phòng duyệt. |
| [`meeting_controller.dart`](lib/controller/meeting_controller.dart) | C | Điều phối vòng đời từng phiên họp, sự kiện phòng, kết nối lại và rời phòng. |
| [`participant_controller.dart`](lib/controller/participant_controller.dart) | C | Quản lý danh sách thành viên, chờ duyệt, quyền và chuyển chủ phòng. |
| [`chat_controller.dart`](lib/controller/chat_controller.dart) | D | Quản lý tin tạm, xác nhận gửi, chống trùng và tải lịch sử theo trang. |
| [`file_controller.dart`](lib/controller/file_controller.dart) | D | Theo dõi danh sách tệp, tiến độ, hủy và tiếp tục truyền tệp. |
| [`media_controller.dart`](lib/controller/media_controller.dart) | E | Điều phối trạng thái camera, micro, chia sẻ và video cần nhận theo phòng. |
| [`schedule_controller.dart`](lib/controller/schedule_controller.dart) | F | Quản lý ngày được chọn, khung giờ và trạng thái đặt hoặc mở lịch hẹn. |
| [`notification_controller.dart`](lib/controller/notification_controller.dart) | F | Cập nhật hộp thư, lời mời và số thông báo chưa đọc. |
| [`live_recording_controller.dart`](lib/controller/live_recording_controller.dart) | G | Đồng bộ quyền và trạng thái ghi trong phòng, điều khiển bộ ghi Android. |
| [`recording_controller.dart`](lib/controller/recording_controller.dart) | G | Quản lý thư viện bản ghi theo tài khoản. |
| [`effect_controller.dart`](lib/controller/effect_controller.dart) | G | Quản lý lựa chọn sticker, bộ lọc và nền theo quyền của thành viên. |
| [`collaboration_controller.dart`](lib/controller/collaboration_controller.dart) | G | Theo dõi tay đang giơ và biểu cảm theo phiên phòng, tải lại sau khi nối lại. |
| [`board_controller.dart`](lib/controller/board_controller.dart) | G | Phân trang, đồng bộ từng lớp, xếp hàng nét vẽ, xử lý quyền và nối lại. |
| [`game_controller.dart`](lib/controller/game_controller.dart) | G | Quản lý lượt chơi, đồng hồ và kết quả đã được máy chủ đồng bộ. |
| [`settings_controller.dart`](lib/controller/settings_controller.dart) | B | Quản lý giao diện, thiết bị ưu tiên và các tùy chọn trên máy. |

### `lib/services/` · 11 file

| File | Nhóm | Nhiệm vụ cần triển khai |
|---|---|---|
| [`camera_service.dart`](lib/services/camera_service.dart) | E | Mở, chuyển và giải phóng camera dùng cho xem trước và phát video. |
| [`audio_service.dart`](lib/services/audio_service.dart) | E | Quản lý micro, đường phát âm thanh, loa, tai nghe và gián đoạn âm thanh. |
| [`webrtc_service.dart`](lib/services/webrtc_service.dart) | E | Điều phối ICE, kết nối nhận và đăng ký theo bố cục. [MediaPublisher](lib/services/media_publisher.dart) quản lý kết nối phát. |
| [`screen_share_service.dart`](lib/services/screen_share_service.dart) | E | Xin phép MediaProjection và quản lý dịch vụ chạy trước của Android khi chia sẻ màn hình. |
| [`screen_playback.dart`](lib/services/screen_playback.dart) | E | Theo dõi khi Android dừng chia sẻ và nối luồng âm thanh hệ thống với WebRTC. |
| [`adaptive_video_service.dart`](lib/services/adaptive_video_service.dart) | E | Đánh giá mẫu mạng, điều chỉnh video tự động và ưu tiên thoại. |
| [`effect_service.dart`](lib/services/effect_service.dart) | G | Tải và kiểm tra tài nguyên. [Bộ xử lý ảnh](lib/services/effects/) áp dụng hiệu ứng vào video. |
| [`recording_capture.dart`](lib/services/recording_capture.dart) | G | Cập nhật các nguồn WebRTC cho bộ ghi Android. |
| [`recording_service.dart`](lib/services/recording_service.dart) | G | Tạo tệp tạm, kiểm tra MP4 và cập nhật thư viện trên thiết bị. |
| [`file_service.dart`](lib/services/file_service.dart) | D | Đọc, ghi tệp theo khối, kiểm tra checksum và quản lý tệp tạm. |
| [`storage_service.dart`](lib/services/storage_service.dart) | A | Đã có kho bảo mật theo server và tùy chọn theo tài khoản. |
| [`session_service.dart`](lib/services/session_service.dart) | A | Nhận phiên đăng nhập, khôi phục, kết nối WSS, hết hạn và đăng xuất. |
| [`permission_service.dart`](lib/services/permission_service.dart) | A | Kiểm tra và xin quyền hệ điều hành khi người dùng yêu cầu tính năng. |

<a id="tich-hop"></a>
## 6. Luồng tích hợp với Java Backend

| Giai đoạn | Trao đổi | Điểm cần kiểm tra |
|---|---|---|
| Khởi động | `GET /api/v1/health` và `GET /api/v1/config` | Đọc `signalingUrl`, phiên bản giao thức và khả năng truyền tệp. |
| Tài khoản | `POST /api/v1/auth`, `POST /api/v1/avatar/{get,upload,delete}` | Truyền token trong Authorization khi cần. Ảnh có cơ chế vé riêng. |
| Kết nối thời gian thực | WSS `/signaling`, `SERVER_WELCOME`, `AUTHENTICATE`, `HEARTBEAT` | Kiểm tra Origin khi bắt tay. Ghép ACK theo requestId, loại sự kiện cũ theo serverEpoch, connectionId và generation. |
| Sảnh | `GET /api/v1/rooms`, `ROOM_CATALOG_WATCH` và `ROOM_CATALOG_CHANGED` | Tách dữ liệu theo watchId. Nếu thiếu revision thì lấy lại snapshot. Phân biệt cleaning, removed và evicted. |
| Vào phòng | `POST /api/v1/rooms` với CREATE_ROOM hoặc LOOKUP_ROOM, sau đó WSS JOIN_ROOM | Giữ Idempotency-Key cho cùng yêu cầu tạo. APPROVAL_PENDING chuyển sang chờ duyệt. Kiểm tra ADMISSION_STATUS. |
| Trong phòng | `POST /api/v1/room-control`, WSS GET_ADMISSION_VIEW, SET_LOCKED, KICK | Dùng quyền từ server. Revision phòng và version của danh sách chờ là độc lập. Chỉ áp dụng delta khi đúng phòng và liên tiếp. |
| Chat | CHAT_SEND, CHAT_SENT, CHAT_MESSAGE, CHAT_HISTORY, CHAT_STATUS | Đối chiếu tin tạm theo clientMessageId và ID server trong đúng phòng. Khi timeout kiểm tra trạng thái trước khi quyết định thử lại. |
| Tệp | `POST /api/v1/transfers`, WSS FILES_WATCH | HTTPS dùng khung MMRF, không gửi tệp dạng JSON. Theo dõi `transport:id`. Tải lại trang nếu thiếu phiên bản. |
| Media | `GET /api/v1/ice`, MEDIA_WATCH, MEDIA_SOURCES và các lệnh PUBLISH/SUBSCRIBE | Media WebRTC đi qua Go/Pion SFU hoặc đường kết nối cá nhân do server chọn. Không đẩy frame qua WSS. |
| Kết nối lại và rời phòng | RESUME_ROOM, LEAVE_ROOM | Giữ phiên độc lập theo phòng. Xác thực lại trước khi khôi phục. Phân biệt rời phòng, đóng phòng và đăng xuất. |

**Máy chủ thử nghiệm** — Xem [cấu hình Android, LAN, Radmin và VPS](docs/api/bridge.md). Kết nối WebRTC sẽ cần cấu hình ICE và địa chỉ SFU truy cập được từ điện thoại.

[Bộ tài liệu API](docs/api/README.md) mô tả giao thức v1. Kiểm tra lại `/api/v1/config` khi đổi máy chủ hoặc cập nhật Backend.

- `src/main/java/common/{auth,meeting,room,filetransfer}` định nghĩa dữ liệu chung. `server/api/ApiRouter.java` định tuyến HTTPS. `server/api/websocket/WebSignalServer.java` nhận WSS.
- `src/main/java/server/signalingapi/{MeetingHandler,RoomChatStore,FileCatalog}.java` định nghĩa tên lệnh, phản hồi chat và danh sách tệp. `src/main/java/server/meeting/RoomCatalog.java` quản lý sự kiện sảnh.
- `web_client/lib/core/api_client.dart` và `web_client/lib/signaling/signaling_client.dart` là ví dụ giao tiếp hiện có. Tách phần phụ thuộc trình duyệt khi triển khai Mobile.

## 7. Kiểm tra trước khi bàn giao một chức năng

- [ ] Có người phụ trách, mô tả rõ điều kiện thành công và tình huống lỗi.
- [ ] Có kiểm thử cho dữ liệu hợp lệ, thiếu trường, mất kết nối hoặc bị từ chối quyền nếu liên quan.
- [ ] Gỡ listener, timer, track và kết nối theo đúng vòng đời. Đổi trang hoặc đóng sheet không tạo kết nối thừa.
- [ ] Không ghi token, PIN, OTP, SDP hay dữ liệu riêng tư vào log hoặc fixture. Dùng dữ liệu giả.
- [ ] Chạy `dart format lib test`, `flutter analyze` và `flutter test`. Với tính năng phần cứng, ghi rõ hệ điều hành và thiết bị đã thử.
- [ ] Kiểm tra Git ở gốc repo Mobile và cập nhật trạng thái trong README khi chức năng hoàn tất.
