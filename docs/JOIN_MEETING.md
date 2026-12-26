# Tham gia cuộc họp trên Android

[5 màn trong Figma](https://www.figma.com/design/P85VGLg5L8Oii7AgwVzYWN/MMR_Flutter?node-id=2-86) dùng giao diện sáng, kể cả màn xem trước. Ảnh mẫu và biểu tượng nằm trong `assets/images/join_preview.png` và `assets/icons/join_*.png`.

## Phòng thật và phòng mẫu

Từ **Trang chủ → Tham gia**, dùng mã phòng đang mở hoặc liên kết hợp lệ. Mở phòng từ sảnh, thẻ lịch hoặc **Khám phá → Tham gia phòng video** cũng dẫn đến luồng kiểm tra phòng và phòng chờ khi có phiên máy chủ. Xem [kết nối Java](api/bridge.md) và [Khám phá](EXPLORE.md). Các mã bên dưới dành cho bản mẫu.

`RoomWaitingScreen` cho phép cấp quyền riêng cho từng thiết bị. Xem trước không gửi video, âm thanh hay yêu cầu đăng ký nguồn. Sau khi được duyệt, `MeetingScreen` dùng lại `MediaController` và kích hoạt phát, nhận. Khi mất phiên, ứng dụng ngừng thu. Khi quay lại, người dùng chủ động bật thiết bị. Xem [kiểm thử](MEDIA_TESTING.md).

## Mở phòng từ Trang chủ

- Nút **Vào phòng** trên banner, chi tiết lịch và nút camera trong tab Lịch cùng gọi `SCHEDULE_OPEN`. Nếu lịch có PIN, ứng dụng dùng `VIEW_ROOM_PIN` hoặc PIN đã tải trong thẻ chi tiết. Máy chủ quyết định quyền và thời điểm mở.
- Thẻ phòng đang hoạt động gọi `LOOKUP_ROOM`. Trong **Phòng gần đây**, chỉ chủ phòng được gọi `REOPEN_ROOM`. Phòng đang dọn tạm khóa thao tác. Khi mở lại, ứng dụng dùng `roomId` mới cho bước `JOIN_ROOM` sau khi xác nhận ở màn xem trước.
- Nếu WSS gián đoạn, chờ kết nối phục hồi rồi chạm lại. Không tự phát lại thao tác mở phòng.

<a id="lien-ket-moi"></a>
## Liên kết mời

Khi hệ điều hành chuyển liên kết như `https://minimeetingroom.duckdns.org/?room=MMR-ABCDEFGHJKLMNPQR` cho app, hộp thoại **Tham gia phòng họp** tự điền mã. Nếu cần đăng nhập, ứng dụng giữ mã trong bộ nhớ đến khi đăng nhập thành công. Link không tự bật thiết bị hoặc gửi yêu cầu vào phòng. Flutter chỉ nhận URL HTTPS có đúng máy chủ đã cấu hình, đường dẫn gốc và một tham số `room` hợp lệ.

Để hệ điều hành xác minh tên miền, phục vụ hai tệp JSON công khai trên HTTPS, trả HTTP 200 với `Content-Type: application/json`, không chuyển hướng. Các tệp mẫu phải được thay thông tin ký trước khi triển khai.

| Đường dẫn trên minimeetingroom.duckdns.org | Cấu hình bản phát hành |
| --- | --- |
| [/.well-known/assetlinks.json](https://minimeetingroom.duckdns.org/.well-known/assetlinks.json) | Trong [mẫu Android](app-links/assetlinks.json.example), thay `APP_SIGNING_SHA256` bằng vân tay SHA-256 của chứng chỉ ký APK được phân phối. Nếu dùng Play App Signing, lấy chứng chỉ ký ứng dụng trong Play Console. Không dùng chứng chỉ debug cho tên miền phát hành. |
| [/.well-known/apple-app-site-association](https://minimeetingroom.duckdns.org/.well-known/apple-app-site-association) | Trong [mẫu iOS](app-links/apple-app-site-association.example), thay `APP_ID_PREFIX` bằng tiền tố trong `application-identifier` của bản đã ký. Bật Associated Domains cho App ID và hồ sơ cấp phép của Runner. Tệp trên máy chủ không có đuôi mở rộng. |

Kiểm tra Android sau khi cài bản ký tương ứng bằng `adb shell pm get-app-links com.minimeeting.mnr_flutter`. Tên miền phải có trạng thái `verified`. Trên cả Android và iOS, chạm link từ ứng dụng nhắn tin khi app đã tắt, đang chạy và chưa đăng nhập. Phải hiện đúng một hộp thoại có mã, không nhận URL sai tên miền. Thử tiếp bằng phòng thật có PIN. Nếu thay tên miền, đồng bộ AndroidManifest.xml, Runner.entitlements, cấu hình máy chủ và hai tệp xác minh.

Tham khảo [Android App Links](https://developer.android.com/training/app-links/configure-assetlinks) và [Apple Associated Domains](https://developer.apple.com/documentation/xcode/supporting-associated-domains).

## Kiểm tra điều phối và Mini Game trên hai thiết bị

Dùng hai tài khoản thử A và B trên cùng máy chủ. A tạo phòng họp nhóm và bật **Thêm → Cài đặt → Phòng chờ**.

1. A sao chép mã từ **Thông tin phòng** và **Mời thành viên**. Hai mã phải trùng nhau. A gửi lời mời tới email của B và kiểm tra số lời mời đã gửi, số bị bỏ qua. B xem thông báo trong ứng dụng.
2. B xin vào phòng. A chạm số người chờ trên thanh tiêu đề và từ chối. B xin lại bằng mã. A thử khóa phòng, kiểm tra nút **Cho vào** bị vô hiệu hóa, rồi mở khóa và duyệt. B chỉ xuất hiện trong danh sách thành viên khi đã vào phòng.
3. B bật mic. A tắt mic B, kiểm tra B nhận thông báo và có thể bật lại. Lặp lại với **Tắt tiếng tất cả** và kiểm tra mic của A vẫn giữ nguyên. A thay đổi quyền nhãn dán của B trong **Phân quyền** và kiểm tra trên máy B.
4. A chọn **Thêm → Mini Game → Mở trò chơi**. Thử từng trò với cả hai người, so sánh thứ tự người chơi và người thắng. Trong một vòng dài, cho B ngắt mạng rồi kết nối lại trước khi kết thúc. B phải thấy đúng tiến độ và không có quyền điều khiển.
5. A chuyển quyền chủ phòng cho B. Kiểm tra các nút điều phối chuyển sang máy B. B chọn A trong **Mời ra khỏi phòng** và xác nhận. A phải thoát cuộc họp và thấy lý do.

Có thể kiểm tra các hợp đồng và giao diện bằng `flutter test test/room_host_commands_test.dart test/game_controller_test.dart test/game_ui_test.dart`. Các ca này dùng phản hồi mô phỏng, không gửi lời mời thật.

## Khi cuộc họp kết thúc

Ứng dụng chỉ mở một phòng chờ dù người dùng chạm thẻ phòng nhiều lần trong lúc tra cứu. Khi nhận `ROOM_CLOSED` hoặc `ROOM_LEFT` đúng phiên, ứng dụng dừng camera, micro, chia sẻ màn hình và WebRTC, đóng các hộp thoại của cuộc họp rồi quay lại màn hình đã mở phòng. Với `reason = PHONG_DONG`, người tham gia thấy thông báo **Chủ phòng đã kết thúc cuộc họp.** Sự kiện lặp và phản hồi cũ không được mở lại phiên hay đóng màn hình gốc.

Nếu mất kết nối trong cuộc họp, ứng dụng dừng thu và thử khôi phục phiên khi có mạng. Nếu `RESUME_ROOM` trả về `ROOM_NOT_ACTIVE` hoặc `NOT_A_MEMBER`, ứng dụng thoát khỏi cuộc họp. Người còn chờ duyệt chỉ nhận được thông báo đóng ngay khi máy chủ gửi sự kiện cho họ.

Để kiểm tra trên Android, dùng hai tài khoản thử. Cho thành viên chạm liên tiếp vào một thẻ phòng, vào họp, bật camera và micro rồi mở bảng **Rời phòng**. Cho chủ phòng kết thúc cuộc họp. Kiểm tra thành viên về sảnh đúng một lần, không còn thu hình hay âm thanh và có thể vào phòng khác. Lặp lại khi thành viên mất mạng, sau đó kết nối lại.

## Chạy trên Android

Khi chạy kiểm thử tích hợp bằng `flutter test` trên Android, dùng máy ảo riêng cho kiểm thử. Flutter có thể gỡ ứng dụng sau khi chạy. Dùng `--no-uninstall` để giữ bản cài và kiểm tra `namespace` cùng `applicationId` đều trỏ tới ứng dụng thử. Ứng dụng chính tắt sao lưu Android nên gỡ ứng dụng sẽ xóa dữ liệu cục bộ.

Muốn thử ngay giao diện trong phòng mà không đăng nhập, chạy `flutter run -t lib/meeting_preview.dart` rồi chọn loại phòng.

Chạy `flutter run` để mở ứng dụng chính (`lib/main.dart`) và đăng nhập theo [hướng dẫn dự án](../README.md). Các tình huống mô phỏng bên dưới áp dụng cho dữ liệu mẫu.

## Trước khi vào phòng

Tạo nhanh, tạo và mời, mở thẻ phòng, chọn lịch trên Trang chủ hoặc nhập mã đều đến **Xem trước camera** trước khi mở cuộc họp. Tại đây có thể đổi camera, bật/tắt micro và camera hoặc quay lại. Theo [mẫu JOIN_ROOM](api/examples/requests/ws-join.json), mặc định micro tắt, camera bật. Chỉ khi nhấn nút xác nhận mới dùng hai lựa chọn này trong phòng.

**Chờ phê duyệt** là bước riêng sau khi gửi yêu cầu. Phòng thật đợi [quyết định của máy chủ](api/meeting.md). Bản mẫu mô phỏng phản hồi sau 5 giây và hủy bộ đếm khi người dùng rời màn hình chờ.

## Dữ liệu thử

Dùng mã MMR từ sảnh, lịch đã tải hoặc các mã mẫu bên dưới. Trong ứng dụng chính, có thể dán liên kết dạng `https://minimeetingroom.duckdns.org/?room=MMR-ABCDEFGHJKLMNPQR` vào ô mã phòng. Bản mẫu riêng vẫn dùng `minimeeting.app/j/<mã>`. Liên kết chỉ được phân tích cục bộ.

| Mã phòng | Tình huống |
| --- | --- |
| MMR-ABCDEFGHJKLMNPQR | Họp thử theo [LOOKUP_ROOM](api/examples/requests/http-lookup.json), không PIN |
| MMR-BCDEFGHJKLMNPQRS | PIN 1234, cần duyệt |
| MMR-CDEFGHJKLMNPQRST | Lớp học cần duyệt |
| MMR-DEFGHJKLMNPQRSTU | Từ chối yêu cầu |
| MMR-EFGHJKLMNPQRSTUV | Hết hạn yêu cầu |
| MMR-FGHJKLMNPQRSTUVW | Phòng khóa |
| MMR-GHJKLMNPQRSTUVWX | Phòng đầy |
| MMR-HJKLMNPQRSTUVWXY | Hội thảo có PIN 012345 |

Các mã trong bảng chỉ dùng cho kiểm thử luồng mẫu. Khi mở phòng thật, ứng dụng dùng mã do máy chủ cấp.

## Phạm vi

Bản mẫu không thu âm, mở camera, gửi email hay gọi API vào phòng. Tra cứu cục bộ không thay thế kiểm tra quyền, thời gian mở lịch, PIN hoặc duyệt thành viên của máy chủ. Xem [quy tắc phòng](api/room.md) và [lịch](api/schedule.md).

Chạy `flutter test test/join_meeting_test.dart` để kiểm tra. Các bài kiểm tra từ Trang chủ dùng MainApp và giả lập phản hồi HTTP cho đăng nhập và danh sách phòng.
