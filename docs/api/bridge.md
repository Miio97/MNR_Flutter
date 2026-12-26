# Kết nối Flutter Mobile với Backend Java

[Trang bàn giao](../../README.md) · [Danh mục API](README.md) · [Xác thực](authentication.md) · [Signaling](signaling.md) · [Tệp](file_transfer.md)

## Đã sẵn sàng để nhóm tính năng dùng

HTTPS phục vụ đăng nhập và dữ liệu sảnh. WSS chuyển yêu cầu phòng, danh mục hiệu ứng, SDP và sự kiện. Các track được truyền qua [WebRTC](media_webrtc.md). Trên Android, ứng dụng dùng `permission_handler` cho camera, micro và xin phép MediaProjection cho từng phiên chia sẻ [theo kiến trúc media](../MEDIA_ARCHITECTURE.md).

| Thành phần | Việc đã làm | Điểm tích hợp |
|---|---|---|
| Java | Đối chiếu `server/web/WebGateway.java`, `server/api/`, `server/signalingapi/SignalingServer.java` và `server/auth/AuthService.java` | Dùng lại gateway đang có, giao thức v1. Không cần endpoint hay schema mới cho lớp kết nối |
| Nền tảng | Android dùng INTERNET, camera, micro và dịch vụ MediaProjection. Vỏ iOS để dành cho giai đoạn sau. | [Manifest](../../android/app/src/main/AndroidManifest.xml) |
| Cấu hình | [AppConfig](../../lib/config.dart) | URL gốc, Origin, TLS và `newId()` cho từng thao tác |
| HTTPS | [ApiClient](../../lib/api/api_client.dart) | `session.api` dùng JSON, byte hoặc stream |
| WSS | [SignalingClient](../../lib/api/signaling_client.dart) | `session.signal` dùng request, events và states |
| Lỗi và trạng thái | [ApiException](../../lib/api/api_exception.dart), [ServerConnectionState](../../lib/api/connection_state.dart) | Xử lý theo mã lỗi và trạng thái, tránh suy ra đã đăng nhập từ kết quả health |
| Phiên | [SessionService](../../lib/services/session_service.dart) | `start`, `restore`, `connectSignal`, `logout` |
| Lưu trữ | [StorageService](../../lib/services/storage_service.dart) | Token và mã thiết bị trong [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage), tùy chọn theo tài khoản trong [shared_preferences](https://pub.dev/packages/shared_preferences) |
| Vòng đời | [main.dart](../../lib/main.dart) | Tạo một phiên ở gốc ứng dụng, xử lý nền và tiền cảnh, đóng khi dispose |

## Kết nối AWS trên Android

Từ thư mục chứa `pubspec.yaml`, chạy `flutter pub get` rồi `flutter run`. Khi đổi cấu hình, dừng ứng dụng và chạy lại hoặc build lại APK. Bản đã cài giữ cấu hình lúc build. Phiên và tùy chọn lưu theo máy chủ nên lần đầu chuyển từ LAN sang AWS cần đăng nhập lại.

1. Kiểm tra [health](https://minimeetingroom.duckdns.org/api/v1/health) trả về `status=ok`, `protocolVersion=1`. Mở [config](https://minimeetingroom.duckdns.org/api/v1/config) và kiểm tra `signalingUrl` là `wss://minimeetingroom.duckdns.org/signaling`.
2. `ApiClient` ghép đường dẫn tương đối vào `/api/v1/`. Ví dụ đăng nhập dùng `POST https://minimeetingroom.duckdns.org/api/v1/auth`. Sau đăng nhập, `SessionService` lấy cấu hình rồi mở WSS với Origin `https://minimeetingroom.duckdns.org`.
3. HTTPS và WSS đi qua Caddy trên cổng 443. Dùng kho chứng chỉ hệ thống, bỏ các tham số LAN gồm `TLS_CERT_BASE64`, `WEB_ORIGIN` và `SIGNALING_URL`. Nếu dùng file riêng, chỉ cần `{"API_BASE_URL":"https://minimeetingroom.duckdns.org"}`.
4. Thử dán liên kết mời dạng `https://minimeetingroom.duckdns.org/?room=MMR-ABCDEFGHJKLMNPQR`. Dùng mã phòng thật khi kiểm tra cuộc họp. [WebRTC](media_webrtc.md) nhận danh sách ICE từ Backend sau xác thực.

## Chạy local trên Android

Chỉ dùng các bước dưới đây khi cần kết nối Java trên máy phát triển. Ví dụ giả định Java lắng nghe trên loopback và chứng chỉ hợp lệ với `127.0.0.1`.

Mở PowerShell ở thư mục chứa `pubspec.yaml`. Nếu chỉ clone repo Flutter, sửa `$cerPath` trỏ tới chứng chỉ **công khai** được quản trị viên cung cấp và đối chiếu với chứng chỉ do gateway sử dụng. Lệnh dưới đây giả định bố cục repo lồng hiện tại. Kiểm tra mã thiết bị trong `flutter devices`.

```powershell
flutter pub get
flutter devices
$device = 'emulator-5554'
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$cerPath = (Resolve-Path '..\..\config\auth-radmin.cer').Path
$public = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($cerPath)
$cert = [Convert]::ToBase64String($public.RawData)
& $adb -s $device reverse --list
& $adb -s $device reverse tcp:9443 tcp:9443
& $adb -s $device reverse tcp:9444 tcp:9444
flutter run -d $device --dart-define=API_BASE_URL=https://127.0.0.1:9443 --dart-define=SIGNALING_URL=wss://127.0.0.1:9444/signaling "--dart-define=TLS_CERT_BASE64=$cert"
```

`adb reverse` chuyển đúng hai cổng thử nghiệm qua máy phát triển. Cách này cũng dùng được cho Android kết nối USB có bật gỡ lỗi. Với cấu hình hiện tại, không đổi sang `10.0.2.2` vì tên/IP phải khớp chứng chỉ, Origin và URL signaling. Khi thử xong, chỉ gỡ các ánh xạ vừa tạo.

```powershell
& $adb -s $device reverse --remove tcp:9443
& $adb -s $device reverse --remove tcp:9444
```

Mở ứng dụng lần đầu sẽ thấy màn hình đăng nhập. Nếu chưa có token, `restore()` kết thúc cục bộ. Để thử kết nối với Java, dùng tên đăng nhập và mật khẩu của tài khoản thử. Chọn **Lưu tài khoản** để thử mở lại ứng dụng hoặc dùng **Đổi tài khoản** rồi chọn một phiên đã lưu. Ứng dụng chỉ nhận phiên sau khi Java xác nhận `RESUME_SESSION`. Mật khẩu và OTP không được ghi vào kho phiên.

## Ghi đè cấu hình cho LAN và Radmin

Khi cần thử qua Wi-Fi, dùng `flutter run --dart-define-from-file=../../config/mobile-wifi.json` nếu đã tạo tệp cho LAN. Có thể dùng `--dart-define-from-file=local.env.json` với một bản cấu hình riêng. Kiểm tra địa chỉ và chứng chỉ trước khi chạy.

Giữ giá trị `TLS_CERT_BASE64` trên **một dòng**. Ký tự xuống dòng (kể cả `\n` trong chuỗi JSON) có thể làm trình biên dịch Dart dừng với lỗi `The Dart compiler exited unexpectedly` hoặc `Target kernel_snapshot_program failed`. Có thể tạo lại giá trị này bằng `[Convert]::ToBase64String($public.RawData)` như ví dụ PowerShell ở trên.

| Biến `--dart-define` | Giá trị |
|---|---|
| `API_BASE_URL` | Mặc định `https://minimeetingroom.duckdns.org`. Chỉ truyền địa chỉ gốc, bỏ `/api/v1` |
| `WEB_ORIGIN` | Mặc định theo API_BASE_URL. Phải có trong danh sách `web.origins` của Java |
| `SIGNALING_URL` | Thông thường lấy từ `GET /api/v1/config`. Nếu WSS ở host khác, khai báo tường minh địa chỉ tin cậy dạng `wss://host:9444/signaling` |
| `TLS_CERT_BASE64` | Chứng chỉ X.509 công khai ở dạng DER mã hóa Base64 cho môi trường nội bộ. Bỏ trống khi dùng chứng chỉ được hệ điều hành tin cậy |

1. Mạng LAN hoặc Radmin cần có đường đi thực tế từ điện thoại đến máy chủ. Chỉ việc máy chủ có IP Radmin chưa bảo đảm điện thoại truy cập được. Backend đang bind loopback nên bản local hiện tại chỉ dùng trực tiếp qua máy đó hoặc chuyển tiếp cổng.
2. Trước khi mở dịch vụ cho máy khác, quản trị viên kiểm tra `web.bind`, `web.port`, `web.ws.port`, `web.origins`, `web.signaling.url`, chứng chỉ có SAN đúng địa chỉ và tường lửa giới hạn trong mạng cần dùng. Biến môi trường tương ứng là `MMR_WEB_BIND`, `MMR_WEB_PORT`, `MMR_WEB_WS_PORT`, `MMR_WEB_ORIGINS`, `MMR_WEB_SIGNALING_URL`. Giữ các Origin mà Web đang dùng.
3. Với LAN, kiểm tra `signalingUrl` do máy chủ nội bộ trả về và dùng chứng chỉ công khai đúng với cả hai kết nối. Bỏ các tham số ghi đè để quay lại AWS.
4. Thử riêng quyền thiết bị và đường truyền WebRTC theo [ma trận kiểm thử Android](../MEDIA_TESTING.md). HTTPS và WSS thành công chỉ xác nhận kênh điều khiển. Chưa nghiệm thu iOS.

## Cách nối một chức năng vào ứng dụng

Lấy `final session = SessionScope.of(context);` từ widget bên dưới `MainApp` rồi truyền đối tượng cần thiết cho controller hoặc API. Mỗi màn hình dùng lại cùng phiên. Tránh gọi request hoặc tạo listener trong `build()`.

Ví dụ cho nhóm xác thực, dùng trong hàm bất đồng bộ nhận `session`, `username` và `password`. Định nghĩa `AuthResponse` nằm trong [user.dart](../../lib/model/user.dart).

```dart
final reply = await session.api.post(
  'auth',
  authenticated: false,
  data: {'action': 'LOGIN', 'username': username, 'password': password},
);
await session.start(AuthResponse.fromJson(reply));
if (session.signedIn) {
  final rooms = await session.api.get('rooms');
  final items = AuthResponse.fromJson(rooms).rooms;
  // Chuyển items cho controller sảnh.
}
```

- `start` nhận phản hồi đăng nhập có user, token và thời hạn. `ApiClient` tự gắn `clientInfo` cho LOGIN và RESUME_SESSION. ID ngẫu nhiên theo bản cài và server được giữ khi logout. Java dùng trường này để kiểm tra khi khôi phục và thu hồi phiên cũ của cùng thiết bị.
- Khi mở lại ứng dụng, đợi `restoring` kết thúc. Chỉ hiển thị dữ liệu của tài khoản khi `signedIn` đúng. Hết hạn hay bị thu hồi sẽ xóa token. Khi tạm mất mạng, có thể gọi lại `session.restore()`. `session.logout()` dọn cục bộ và yêu cầu Java thu hồi phiên. Nếu báo lỗi mạng, chưa có xác nhận thu hồi từ server.
- `session.signal.connected` chỉ đúng sau AUTHENTICATED. Nếu HTTPS thành công nhưng chưa mở được WSS, xem `session.lastError` và gọi `session.connectSignal()` sau khi xử lý nguyên nhân. Không đăng nhập lại chỉ vì WSS gián đoạn.

Ví dụ cho nhóm hộp thư sau khi WSS đã xác thực.

```dart
final changes = session.signal.onEvent('INBOX_CHANGED', (event) {
  // Chuyển event.body cho controller đang theo dõi hộp thư.
});
final page = await session.signal.request(
  'INBOX_SYNC',
  {},
  expected: 'INBOX_PAGE',
);
// Lưu changes cùng controller. Khi kết thúc theo dõi, gọi await changes.cancel().
```

Lệnh gắn với cuộc họp phải truyền `roomId:` là chuỗi ID phiên phòng. Có thể lọc `onEvent` theo cùng ID. `request` trả phần body. Sự kiện đẩy có type, roomId, revision và body. Khi nhận trạng thái `connected` trở lại ở `session.signal.states`, controller cần đăng ký lại WATCH hoặc RESUME_ROOM rồi tải snapshot nếu thiếu revision. Lớp kết nối không tự phát lại thao tác ghi hay tự bật camera, micro.

## Giới hạn và cách xử lý lỗi

- HTTPS giới hạn 16 yêu cầu đồng thời trên một client, JSON gửi 16 KiB, JSON nhận 8 MiB. Thời gian kết nối 12 giây, yêu cầu thông thường 18 giây, truyền MMRF 180 giây. Dùng `uploadBytes` cho avatar. `transferStream` và `downloadStream` vận chuyển khung MMRF. Nhóm tệp vẫn cần đọc khung 14, kiểm tra checksum và xác nhận hoàn tất.
- WSS giữ tối đa 12 yêu cầu chờ phản hồi, khung tối đa 131072 byte và tôn trọng mức thấp hơn từ WELCOME. Heartbeat mỗi 7 giây khi ở tiền cảnh. Mất kết nối tạm thời sẽ thử lại sau 1, 2, 4, 8 rồi tối đa 16 giây mỗi lần. Khi về nền, tạm dừng timer. Không đảm bảo hệ điều hành giữ kết nối nền.
- Bắt `ApiException` và xử lý `code`, `statusCode`, `requestId`. `success:false` trong HTTP 200 cũng báo lỗi. `SERVER_BUSY` cần giảm số lệnh đang chờ. `retryable` chỉ gợi ý cho đọc dữ liệu hoặc kết nối. Khi tạo phòng, giữ `requestId: newId()` của thao tác gốc để đối chiếu. Timeout có thể xảy ra sau khi server đã ghi. Không ghi mật khẩu, OTP, token, request body hoặc khung thô vào log.
- Tùy chọn được tách theo máy chủ và ID người dùng, ví dụ `await session.storage.saveSetting(user.id, UserSetting.theme, 'dark')`. Dùng `readSetting` để đọc, truyền `null` để xóa. Không lưu mật khẩu hay OTP.

<a id="kiem-thu"></a>
## Kiểm thử

Chạy `flutter analyze` và `flutter test` từ repo Mobile. Bộ mặc định có bài thử model, widget và [kết nối ngoại tuyến](../../test/bridge_test.dart). [Bài thử tích hợp](../../test/bridge_live_test.dart) tự bỏ qua nếu thiếu dữ liệu thử. Không cấu hình tài khoản người dùng thật.

Để chạy riêng, backend local cần HTTPS 9443 và WSS 9444, MySQL thử nghiệm và tài khoản QA dùng một lần do người quản lý môi trường cấp. Tên có định dạng `mnrqa_` theo sau bằng 32 ký tự hex thường. Bài thử thay đổi tên hiển thị và xóa email của chính tài khoản QA, tạo thông báo và thu hồi phiên. Trên máy phát triển, cấp tạm `MMR_TEST_USER` và `MMR_TEST_PASSWORD` qua môi trường riêng của tiến trình. Dùng `$cert` từ bước local.

```powershell
$env:MMR_TEST_CERT = $cert
flutter test --no-pub -r expanded test/bridge_live_test.dart
```

Bài thử đi qua Java thật. Một cầu chuyển tiếp TCP trên loopback chỉ đóng kết nối thử để kiểm tra phục hồi WSS. Kho bảo mật trong bài thử chạy trên máy phát triển dùng bộ nhớ tạm của plugin. Xác minh plugin thật cần Android hoặc iOS. Kiểm tra tệp ở đây dùng ID phòng âm để kiểm tra phản hồi lỗi MMRF, chưa kiểm tra upload và download hoàn chỉnh. Bài Dart không tự tạo hoặc xóa tài khoản trong cơ sở dữ liệu.
