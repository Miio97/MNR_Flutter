# Tham gia cuộc họp trên Android

[5 màn trong Figma](https://www.figma.com/design/P85VGLg5L8Oii7AgwVzYWN/MMR_Flutter?node-id=2-86) dùng giao diện sáng, kể cả màn xem trước. Ảnh mẫu và biểu tượng nằm trong `assets/images/join_preview.png` và `assets/icons/join_*.png`.

## Phòng thật và phòng mẫu

Từ **Trang chủ → Tham gia**, dùng mã phòng đang mở hoặc liên kết hợp lệ. Mở phòng từ sảnh, thẻ lịch hoặc **Khám phá → Tham gia phòng video** cũng dẫn đến luồng kiểm tra phòng và phòng chờ khi có phiên máy chủ. Xem [kết nối Java](api/bridge.md) và [Khám phá](EXPLORE.md). Các mã bên dưới dành cho bản mẫu.

`RoomWaitingScreen` cho phép cấp quyền riêng cho từng thiết bị. Xem trước không gửi video, âm thanh hay yêu cầu đăng ký nguồn. Sau khi được duyệt, `MeetingScreen` dùng lại `MediaController` và kích hoạt phát, nhận. Khi mất phiên, ứng dụng ngừng thu. Khi quay lại, người dùng chủ động bật thiết bị. Xem [kiểm thử](MEDIA_TESTING.md).

## Chạy trên Android

Muốn thử ngay giao diện trong phòng mà không đăng nhập, chạy `flutter run -t lib/meeting_preview.dart` rồi chọn loại phòng.

Chạy `flutter run` để mở ứng dụng chính (`lib/main.dart`) và đăng nhập theo [hướng dẫn dự án](../README.md). Các tình huống mô phỏng bên dưới áp dụng cho dữ liệu mẫu.

## Trước khi vào phòng

Tạo nhanh, tạo và mời, mở thẻ phòng, chọn lịch trên Trang chủ hoặc nhập mã đều đến **Xem trước camera** trước khi mở cuộc họp. Tại đây có thể đổi camera, bật/tắt micro và camera hoặc quay lại. Theo [mẫu JOIN_ROOM](api/examples/requests/ws-join.json), mặc định micro tắt, camera bật. Chỉ khi nhấn nút xác nhận mới dùng hai lựa chọn này trong phòng.

**Chờ phê duyệt** là bước riêng sau khi gửi yêu cầu. Phòng thật đợi [quyết định của máy chủ](api/meeting.md). Bản mẫu mô phỏng phản hồi sau 5 giây và hủy bộ đếm khi người dùng rời màn hình chờ.

## Dữ liệu thử

Dùng mã MMR từ sảnh, lịch đã tải hoặc các mã mẫu bên dưới. Có thể dán liên kết dạng `https://minimeeting.app/j/MMR-ABCDEFGHJKLMNPQR` vào ô mã phòng. Liên kết chỉ được phân tích cục bộ.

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

Mã từ sảnh hoặc lịch được ưu tiên nếu trùng mẫu. Giữ nguyên mã do máy chủ cung cấp. Lịch có `hasPin` dùng PIN giả lập `012345`, vì [model lịch](../lib/model/schedule.dart) không chứa PIN thật. Nếu chưa có vai trò từ sảnh, luồng mở lịch giả định người tạo lịch là chủ phòng.

Chọn **Tạo phòng → Tạo phòng và mời thành viên → Mời thành viên** để sao chép mã hoặc liên kết. Mã tạo cục bộ có tiền tố MMR- và 16 ký tự như ví dụ trong tài liệu, chỉ dùng trong phiên Trang chủ hiện tại. Đây là định dạng mẫu, không áp đặt độ dài này cho mã máy chủ.

## Phạm vi

Bản mẫu không thu âm, mở camera, gửi email hay gọi API vào phòng. Tra cứu cục bộ không thay thế kiểm tra quyền, thời gian mở lịch, PIN hoặc duyệt thành viên của máy chủ. Xem [quy tắc phòng](api/room.md) và [lịch](api/schedule.md).

Chạy `flutter test test/join_meeting_test.dart` để kiểm tra. Các bài kiểm tra từ Trang chủ dùng MainApp và giả lập phản hồi HTTP cho đăng nhập và danh sách phòng.
