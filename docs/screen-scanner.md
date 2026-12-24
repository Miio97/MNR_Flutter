# Quét nội dung chia sẻ trên Flutter Mobile

## Mục tiêu và điểm tích hợp

Người đang xem và người đang trình bày có thể bấm **Quét nội dung** ở góc trên bên phải khung chia sẻ. Giữ một ảnh tại thời điểm bấm. Sau đó người dùng chọn **Quét mã QR** hoặc **Nhận diện văn bản**. Cuộc gọi tiếp tục trong lúc đọc ảnh. Không tự quét theo thời gian, không xin quyền camera, không mở liên kết tự động.

Có thể làm trọn bộ giao diện, bộ đọc và kiểm thử bằng một nguồn khung hình giả lập ngay trong repo Mobile. Tính năng dùng lại luồng chia sẻ đã được cấp cho thành viên. Khi ghép với phòng thật vẫn cần ứng dụng nhận hoặc phát được nguồn `SCREEN`. Không cần viết API Java, gửi ảnh lên SFU hay tải mã nguồn backend.

Ở thời điểm bàn giao, `lib/services/webrtc_service.dart` chuyển `sources['VIDEO']` qua cầu nối camera, còn `lib/services/screen_share_service.dart` mới có mô tả. Kiểm tra lại khi nhận nhánh mới. Phần quét phải lấy đúng hình chia sẻ. Nếu chưa có `SCREEN` thì ẩn nút, kể cả khi camera đã hoạt động. Đối chiếu sơ đồ publication trong [media_webrtc.md](api/media_webrtc.md).

## Phân công theo thư mục

| Vị trí đề xuất | Việc cần làm |
| --- | --- |
| `lib/services/screen_share_service.dart` | Cung cấp nguồn chia sẻ hiện hành, thông báo khi thay thế, tạm dừng hoặc kết thúc. Chụp đúng một khung theo yêu cầu. |
| `lib/model/screen_scan.dart` | Khóa nguồn, ảnh trong RAM, vùng ảnh, từ và khoảng ký tự tương ứng, mục kết quả, loại nội dung. |
| `lib/services/screen_scan_service.dart` | Đọc QR hoặc OCR cục bộ, nhận tọa độ crop, phân loại, trả kết quả có tọa độ trong ảnh gốc. Tách việc xử lý nặng khỏi luồng giao diện. |
| `lib/controller/screen_scan_controller.dart` | Điều khiển trạng thái hộp thoại, khóa tác vụ trùng, kiểm tra nguồn, bỏ kết quả trễ, giải phóng tài nguyên. Tạo theo phiên phòng. |
| `lib/ui/screens/meeting_screen.dart` và thành phần hiển thị chia sẻ | Đặt nút bên trên video bằng `Stack` và `PositionedDirectional`. Chừa vị trí cho thanh vẽ. |
| `lib/ui/sheets/screen_scan_sheet.dart` | Trình bày ảnh, hai chế độ, kết quả, sao chép, mở liên kết, chọn vùng và quét lại. Dọc dùng ảnh phía trên, ngang chia hai cột. |
| `lib/ui/components/scan_preview.dart` | Vẽ khung số, vùng đã chọn và vùng kéo bằng `CustomPainter`, chuyển tọa độ khi xoay máy. |

Tên file mới là gợi ý phân công. Phần bàn giao hiện tại chỉ bổ sung tài liệu Mobile.

## Giao diện giữa các phần

```dart
typedef SourceKey = ({
  String roomId, String participantId, String publication, int generation,
});
enum ScanMode { qr, text }

abstract interface class ShareFrameSource {
  SourceKey? get current;
  Stream<SourceKey?> get changes;
  Future<ScanFrame> freeze(SourceKey source);
}

abstract interface class ScreenReader {
  Future<ScanResult> read(ScanFrame frame, ScanMode mode, {Rect? crop});
  Future<void> dispose();
}
```

* `generation` là số cục bộ tăng khi thay track, đổi nguồn, ngắt rồi nối lại hoặc tạo phiên mới. Với P2P, dùng định danh track hoặc phiên kết nối nếu thiếu publication. Không dùng mỗi mã phòng hay tên người gửi.
* `ScanFrame` giữ khóa nguồn, chiều rộng, chiều cao và một ảnh đã xoay về đúng chiều. Dùng cùng một hệ tọa độ cho hiển thị và nhận diện. Nếu WebRTC chạy trong WebView, lấy ảnh từ phần tử video của track đã kiểm tra qua canvas trong chính WebView. Có thể chạy luôn bộ đọc trong Web Worker cục bộ và trả văn bản cùng tọa độ về Dart. Tránh đẩy cả video hoặc chuỗi Base64 mỗi khung qua cầu nối.
* Nếu dùng trình kết xuất WebRTC native, yêu cầu ảnh tĩnh từ track chia sẻ hoặc gắn bộ nhận một khung rồi tháo ngay. Không dùng ảnh chụp toàn màn hình, quyền ghi màn hình của thiết bị hay `RepaintBoundary` bao quanh texture để thay thế. Với nguồn phát cục bộ, lấy ảnh đang được chia sẻ, bỏ qua khung xem trước của camera.
* `ScanResult` chứa `text`, `words` và `hits`. Mỗi từ lưu `Rect` theo pixel và vị trí đầu/cuối trong chuỗi Dart theo UTF-16. Mỗi QR có vùng và số thứ tự. Mục OCR có loại, giá trị, khoảng ký tự. Không đưa ảnh và kết quả vào trạng thái được lưu bền.

## Vòng đời

1. Bấm nút, lấy khóa, tăng số yêu cầu, gọi `freeze` ngay trước khi mở các lựa chọn. Giới hạn một ảnh mỗi lần. Khi chờ xong phải kiểm tra lại khóa và số yêu cầu. Nếu chưa có frame, báo thử lại.
2. Giữ ảnh tĩnh trong sheet, video gốc và thoại vẫn chạy. Chỉ bấm chế độ mới bắt đầu đọc. Chặn bấm trùng khi đang xử lý. Cho phép đóng ngay cả khi máy đang đọc.
3. **Chọn vùng** dùng lại ảnh đã giữ. **Quét lại** chụp khung mới cùng nguồn, giữ nguyên chế độ. Không tìm thấy gì thì cho phép hai thao tác này.
4. Giữ tối đa một bộ OCR đã nạp khi rảnh. Bỏ ảnh khỏi bộ đọc sau mỗi lần. Sau 60 giây kể từ lần OCR cuối, giải phóng bộ OCR. QR dùng xong giải phóng ngay.
5. Khi đóng sheet, đổi tab phòng, rời ứng dụng, đổi tài khoản, bị mời ra, đổi nguồn, ngắt kết nối hay phòng kết thúc, tăng số yêu cầu trước khi hủy tác vụ. Xóa ảnh, văn bản, danh sách, trình điều khiển soạn thảo và các bản sao do ứng dụng giữ. Khi rời phiên, hủy luôn listener và engine. Kết quả đến muộn chỉ được bỏ qua, kể cả sau khi cùng mã phòng được mở lại.

## Bộ nhận diện và thao tác

Có thể đối chiếu hành vi với ZXing và Tesseract tiếng Việt + Anh của Desktop/Web. Với Mobile, trước khi chốt thư viện, thử trên cả Android và iOS khả năng đọc ảnh trong RAM, trả tọa độ từng từ, hỗ trợ dấu tiếng Việt và chạy khi chặn mạng. Nếu nhúng WebView, đóng gói script và dữ liệu cùng ứng dụng, kiểm tra khả năng dùng Worker và WASM với địa chỉ tài nguyên nội bộ. Nếu chọn native, chuyển sang hàng đợi nền ở plugin, dùng isolate cho xử lý văn bản dài. Không thêm dịch vụ OCR đám mây.

* QR nhiều mã đánh số trên ảnh và danh sách. Bấm một bên thì bên kia được đánh dấu. Email, số điện thoại, liên hệ, Wi-Fi, URL và nội dung bất kỳ đều có thể sao chép. Chỉ hiện mật khẩu Wi-Fi sau khi chọn đúng mã. Không tự kết nối, gọi điện, gửi thư hay thêm liên hệ.
* OCR lấy văn bản Việt và Anh cùng lúc. Nhận diện địa chỉ HTTP(S), `www.`, email, điện thoại, IP kèm cổng, mã lớp/phòng có nhãn và khối mã nguồn. Hiển thị toàn văn, cho sửa trước khi sao chép. Trình bày mã bằng font đơn cách, giữ dòng và ước lượng thụt đầu dòng từ vị trí từ. Không chạy nội dung được quét.
* Chỉ cho mở sau thao tác chủ động, hiển thị đầy đủ đích. Chuẩn hóa `www.` sang HTTPS, phân tích URI lại khi bấm, yêu cầu host hợp lệ, từ chối thông tin đăng nhập nhúng, khoảng trắng, ký tự điều khiển và scheme khác. Chỉ IP kèm cổng thì mặc định sao chép. Tắt gợi ý bàn phím, tự sửa, kiểm tra chính tả và lưu lịch sử của ô kết quả khi có thể.
* Với ảnh `W × H` hiển thị trong ô `w × h` theo `BoxFit.contain`, lấy `s = min(w/W, h/H)`, `dx = (w-W*s)/2` và `dy = (h-H*s)/2`. Tọa độ thật là `((x-dx)/s, (y-dy)/s)`. Giới hạn vào biên ảnh. Sau khi đọc crop, cộng lại góc trái trên của vùng cắt. Nếu phóng to, áp dụng nghịch đảo phép biến đổi trước bước trên.
* Không ghi log, gửi analytics, lưu lịch sử, chụp phần giao diện khác hoặc tự sao chép. Dữ liệu được người dùng chủ động sao chép có thể còn trong clipboard hệ điều hành. Nếu chính người dùng chia sẻ toàn màn hình, cảnh báo rằng người khác có thể thấy sheet.

## Kiểm thử độc lập

| Bài thử | Điều kiện đạt |
| --- | --- |
| Nguồn giả phát slide A rồi B | Bấm quét ở A, mở chế độ khi đã sang B vẫn đọc A. Bấm Quét lại mới đọc B. Không có lời gọi đọc khi chỉ xem. |
| Hai QR, một Wi-Fi và một URL | Chọn bằng ảnh và danh sách đều đúng. Không lộ mật khẩu trong tiêu đề. Link chỉ mở khi bấm. |
| Chữ Việt, email, IP, mã lớp và code | Chọn từ đúng vị trí sau xoay máy và crop, sửa được lỗi OCR, sao chép đúng phần chọn. |
| Nội dung bất thường | `javascript:`, `file:`, URL có tài khoản và nội dung HTML chỉ là văn bản. Không gọi ứng dụng khác. |
| Phiên A đổi B trong lúc đọc | Hủy sheet, trả kết quả A trễ không làm xuất hiện nội dung ở B. Thử lặp mở/đóng và theo dõi RAM sau 60 giây. |
| Phòng thật | Thử người xem, người phát, chuyển tab, đổi track và reconnect. Không thêm subscription, không đổi mic, không phát sinh POST chứa ảnh hoặc chữ. |

Nên đo riêng lần nạp đầu và lần đọc lại, thời gian từ bấm đến ảnh tĩnh, thời gian đọc QR/OCR và RAM lúc rảnh trên máy cấu hình thấp. Ghi lại độ phân giải nhận thực tế, vì chữ nhỏ hoặc bị nén có thể đọc sai.
