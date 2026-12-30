# Công cụ trong phòng họp Android

Dùng hai tài khoản thử trong cùng một phòng, một chủ phòng và một thành viên. Mở một bảng trắng duy nhất. Xem [kiểm thử media](MEDIA_TESTING.md) và [các lệnh cộng tác](api/collaboration.md).

## Phạm vi đã kiểm tra

- Chạy `flutter analyze --no-pub` và `flutter test --no-pub -r expanded`. Các ca trong `meeting_tools_test.dart`, `room_host_commands_test.dart`, `whiteboard_tools_test.dart`, `screen_share_feature_test.dart`, `feedback_test.dart`, `recording_feature_test.dart` và `chat_file_webrtc_test.dart` có thể chạy riêng. Kiểm thử kết nối Java trong `bridge_live_test.dart` cần tài khoản QA và chứng chỉ thử.
- Trên Pixel 8 API 36 chạy ở chế độ chỉ đọc với hai camera mô phỏng, ứng dụng kiểm thử cục bộ đã nhận khung hình, đổi camera hai lần, dừng rồi mở lại camera và vào chế độ cửa sổ nổi. Đã thử lấy một khung hình từ track WebRTC cục bộ. Ảnh PNG tổng hợp được nén thành JPEG 18.565 byte, đọc đúng mã QR `MMR-SMOKE` và dòng **Họp nhóm Flutter 2026** trong vùng cắt.
- Chưa kiểm tra webcam vật lý trên Windows, định tuyến Bluetooth, âm thanh hệ thống, đồng bộ giữa hai máy hoặc khả năng tự phục hồi khi chuyển mạng trong cuộc gọi thực. Các bước dưới đây dành cho nghiệm thu trên thiết bị.

- Kiểm tra riêng trên máy ảo Pixel 8 API 36 với gói thử độc lập và camera sau mô phỏng. Nhấn Home đưa activity vào chế độ pinned, mở lại trở về toàn màn hình. Lệnh kết thúc đã tắt PiP. Hai MP4 thử có H.264 dọc 720×1280 và ngang 1280×720, AAC, tạm dừng và tiếp tục, đổi bố cục, chuyển giữa camera, nguồn mô phỏng chia sẻ và avatar. Chưa xác minh âm thanh từ hai người hoặc chia sẻ thật trong phòng qua máy chủ.

## Thử trên một máy

- Mở phòng theo chiều dọc và ngang. Chờ 5 giây để thanh điều khiển ẩn. Chạm vào video để hiện thanh và kiểm tra người được ghim vẫn giữ nguyên. Giữ tay trên màn hình hơn 5 giây rồi nhả để kiểm tra thời gian đếm lại. Mở một bảng công cụ, đợi hơn 5 giây rồi đóng và kiểm tra thanh vẫn hiện.

- Trước khi vào phòng, bật micro để xem mức âm. Chạm **Thử loa** để nghe âm báo ngắn. Thử lại khi rút tai nghe, kết nối Bluetooth và từ chối quyền. Mức âm phản ánh mẫu PCM trên track micro. Nếu thiết bị không cung cấp mẫu, cần kiểm tra riêng quyền và đầu vào.
- Trong **Camera và hiệu ứng → Ánh sáng và làm đẹp**, thử chỉnh từng thanh rồi đặt lại. Các giá trị áp dụng ngay trong phiên và không ghi đè bộ lọc đã lưu. Thử đổi camera khi đang bật hiệu ứng, đưa ứng dụng xuống nền rồi trở lại. Khi khởi động hoặc đổi camera, Android kiểm tra đã nhận được khung hình. Kiểm tra cả thiết bị chỉ có một camera.
- Tìm tên thành viên hoặc tin nhắn đã tải bằng chữ có hoặc không dấu. Giữ một tin đã được máy chủ xác nhận để ghim trong phiên hoặc soạn trích dẫn. Chọn emoji để tạo bản nháp trích dẫn kèm emoji. Chỉ khi bấm gửi thì cả phòng mới nhận văn bản. Thử tải tin cũ, đổi phòng và xác nhận ghim không đi theo.
- Trong trình phát bản ghi, mở **Mốc thời gian**, thêm mốc, tua tới mốc và xóa. Mốc của bản ghi trong thư viện được lưu cục bộ theo chủ sở hữu và ID bản ghi. Mốc của video ngoài chỉ tồn tại khi đang xem.
- Gửi phản hồi bằng tài khoản thử sau khi kiểm tra ảnh xem trước. Có thể gỡ ảnh, thay ảnh hoặc gửi riêng nội dung. Ảnh được mã hóa lại thành JPEG tối đa 1.600 pixel mỗi cạnh và 60.000 byte trước khi chuyển Base64. Sau khi gửi, kiểm tra trạng thái trong danh sách.
- Với máy chủ thử nghiệm, kiểm tra thông báo bảo trì và giới hạn video trong APP_PROFILE lúc đăng nhập, sau APP_CHANGED và sau kết nối lại. Kiểm tra tài khoản khác không nhận thông báo cũ. Camera dùng giới hạn bitrate, FPS và hệ số thu nhỏ dựa trên độ cao đầu vào danh định 480. Quyết định cho phép thao tác trong bảo trì vẫn do máy chủ thực thi.

## Thử giữa hai máy

1. Mở **Bảng trắng → ⋮ → Con trỏ laser**. Máy còn lại thấy tên và vị trí con trỏ khi đang xem bảng. Vị trí gửi tối đa 10 lần mỗi giây, tự mất sau 2 giây và không thuộc lịch sử vẽ. Chấm laser cục bộ biến mất sau 650 ms. Thử phóng to, xoay màn hình và ngắt mạng.
2. Chọn **⋮ → Chọn đối tượng**. Kéo chữ hoặc ảnh, chạm chữ để sửa, kéo nút góc dưới bên phải ảnh để đổi kích thước. Kiểm tra quyền chủ phòng, người tạo, người chỉ xem và trường hợp bị thu hồi quyền giữa lúc kéo. Màu và cỡ chữ áp dụng khi tạo chữ mới.
3. Chia sẻ màn hình cùng micro và âm thanh hệ thống. Trên máy nhận, chạm hai lần để phóng to tại điểm chạm hoặc trở về kích thước ban đầu. Dùng hai ngón tay để phóng tối đa 4 lần. Tắt riêng tiếng chia sẻ, đổi người trình bày và dừng chia sẻ từ thông báo. Thử mất WSS rồi kết nối lại, kiểm tra không tự khởi động lại MediaProjection sau khi người dùng đã dừng.
4. Chạm **Quét nội dung** trên bản trình chiếu. Ứng dụng lấy một khung hình từ track SCREEN và xử lý trong bộ nhớ. Chọn cả ảnh hoặc kéo vùng, thử [QR](https://developers.google.com/ml-kit/vision/barcode-scanning/android) và [nhận diện văn bản](https://developers.google.com/ml-kit/vision/text-recognition/v2/android) với tiếng Việt, tiếng Anh và đoạn mã. Kiểm tra lại dấu, dấu câu và thụt dòng trước khi dùng. Chọn mã cần xem, kiểm tra tên miền trước khi xác nhận mở HTTP(S). Thử ảnh trống và đổi nguồn giữa lúc đang quét. Khi ứng dụng mất trạng thái hoạt động, rời phòng hoặc đổi nguồn, kết quả cũ phải đóng. Dữ liệu người dùng đã sao chép nằm trong clipboard hệ thống.
5. Trên thiết bị hỗ trợ [Hình trong hình](https://developer.android.com/develop/ui/views/picture-in-picture), nhấn Home khi đã vào phòng. Thử cả khi đang mở bảng công cụ, chat hoặc một hộp thoại. Kiểm tra cửa sổ chỉ hiển thị người nói hoặc màn hình chia sẻ từ xa và chỉ báo ghi nếu có. Mở lại ứng dụng và kiểm tra bảng cũ vẫn còn. Kiểm tra không có nút mở thủ công trong **Thêm**. Kết thúc phòng khi đang thu nhỏ, rồi nhấn Home ngoài phòng để kiểm tra không tự mở lại. Nếu Android tắt quyền Hình trong hình, ứng dụng vẫn về nền bình thường.
6. Chủ phòng chọn thành viên đang tắt thiết bị và chọn **Đề nghị bật … qua chat chung**. Xem bản nháp rồi hủy hoặc gửi. Người nhận tự thao tác bật thiết bị. Luồng này không tự cấp quyền hoặc mở thiết bị từ xa.

## Giới hạn giao thức

Các đề xuất sau chưa được gọi trên ứng dụng. Muốn đồng bộ, cần bổ sung hỗ trợ ở máy chủ và những client khác.

| Nhu cầu | Dữ liệu và hành vi cần có |
|---|---|
| Trả lời, ghim, thu hồi, biểu cảm theo tin | ID tin gốc, ID thao tác chống gửi lặp, kiểm tra quyền theo phòng, sự kiện thay đổi và trạng thái khi tải lịch sử. Cần trạng thái thu hồi để máy kết nối lại không hiện nội dung cũ. |
| Xin bật mic hoặc camera riêng tư | Yêu cầu có ID, người gửi, người nhận, thiết bị, hạn dùng và phản hồi chấp nhận hoặc từ chối. Chỉ máy người nhận mở thiết bị sau khi xác nhận. |
| Biến đổi nét và định dạng chữ đã lưu | Lệnh cập nhật theo ID, phiên bản, hình học và kiểu hiển thị kèm quyền sửa. WB_TEXT_UPDATE hiện hỗ trợ chữ và vị trí hoặc ảnh giữ ID tệp với tọa độ và kích thước. |
| Bảng nhiều trang | ID trang ổn định, danh sách và thứ tự trang, tải theo trang, quyền, con trỏ và lịch sử hoàn tác theo trang. Cần phân biệt trang đang trình chiếu với trang đang xem. |

