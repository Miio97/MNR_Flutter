# Trợ lý cuộc họp trên Flutter Mobile

[Hướng dẫn tích hợp chi tiết](mobile-ai-media/01-tro-ly-ai.md) · [Bộ câu mẫu tiếng Việt](mobile-ai-media/examples/voice_cases.txt) · [Kiểm thử](mobile-ai-media/04-kiem-thu.md)

Thiết kế cho Android trước. iOS thực hiện sau khi Android ổn định. Phần này chưa được cài vào app Mobile. Nhóm có thể viết và kiểm thử bộ quy tắc, trạng thái và giao diện bằng sự kiện Dart ngay trong repo này. Khi họp thật cần luồng WSS và WebRTC của ứng dụng. Không cần đọc source Java, thêm bảng MySQL hoặc tạo endpoint AI.

## 1. Điểm nối trong dự án

Màn hình họp còn dùng `MockMeetingController` cho một số trạng thái hiển thị. Phòng thật đã có `RoomSessionService`, `ChatController`, `MediaController`, `ChatApi` và `MediaApi`. Lấy trạng thái xác nhận từ các lớp này. Tệp `meeting_controller.dart` còn là khung mô tả.

| Nơi làm việc trong lib | Nhiệm vụ |
| --- | --- |
| `services/room_session_service.dart` và `controller/media_controller.dart` | Gắn một trợ lý cho mỗi phiên phòng. Cấp ID người dùng, ID thành viên, trạng thái kết nối và trạng thái chia sẻ thật. Dừng toàn bộ khi rời phòng. |
| `controller/assistant_controller.dart` đề xuất | Nhận sự kiện, quản lý các mốc thời gian, câu hỏi, chấm đỏ, đếm ngược. Dùng một đồng hồ đơn điệu có thể thay bằng đồng hồ kiểm thử. |
| `model/message.dart` và `controller/chat_controller.dart` | Chuyển tin trực tiếp mới của người khác sau bước chống trùng trong `_handleIncomingMessage`. |
| `api/signaling_client.dart` và `api/collaboration_api.dart` | Dùng chung socket của phiên, gửi và nhận trạng thái giơ tay bên dưới. |
| `services/camera_service.dart`, `audio_service.dart`, `webrtc_service.dart` | Một chủ sở hữu thiết bị. Cho phép lấy mẫu khung hình thô trước hiệu ứng và PCM đã giải mã. Chỉ gắn đầu vào đã được cho phép. |
| `services/screen_share_service.dart` | Báo sự kiện bắt đầu sau khi publish thành công. Dừng khi hệ điều hành thu hồi quyền, track kết thúc hoặc người dùng dừng. |
| `services/assistant_rules.dart` đề xuất | Các hàm Dart thuần để nhận biết tên, câu hỏi và tín hiệu chia sẻ. Không nhập Flutter, WSS, WebRTC trong file này. |
| `services/permission_service.dart` và `storage_service.dart` | Quyền theo nền tảng và cài đặt riêng của tài khoản trên thiết bị. |
| `ui/screens/meeting_screen.dart` và `ui/components/meeting_header.dart` | Lớp phủ cảnh báo, nút dấu hỏi có số lượng, chấm đỏ theo phòng, nút tắt camera cục bộ luôn nhìn thấy. |
| `ui/sheets/meeting_settings_sheet.dart`, `chat_sheet.dart` | Công tắc, bí danh, số giây bảo vệ, nhảy đến ID tin. Tạo `question_sheet.dart` cho danh sách riêng. |

Khóa phiên gồm ID tài khoản và `roomId` của lần vào phòng. Mỗi callback kiểm tra thêm số thế hệ nội bộ tăng sau khi rời phòng. Không lấy mã mời hiển thị làm khóa. Khi chỉ thay socket để resume cùng phòng, giữ trạng thái câu hỏi và chống trùng, hủy đăng ký cũ trước khi nối lại. Khi chuyển sang phiên mới, xóa toàn bộ nội dung tạm của phiên cũ.

## 2. Làm trước mà không cần máy chủ

Viết một bộ nhận sự kiện Dart có các đầu vào sau. Đây là tên hàm đề xuất trong app.

| Hàm | Dữ liệu | Kết quả |
| --- | --- | --- |
| `onMessage(message, live)` | `Message`, cờ tin trực tiếp | Cập nhật hộp câu hỏi và tín hiệu gọi tên hoặc chia sẻ |
| `onSpeech(own, text)` | Kết quả cuối câu, phân biệt mic của mình | Thông báo cục bộ, không tạo câu hỏi chat |
| `onVision(timeMs, face, palm)` | Mẫu hợp lệ, thời điểm lấy mẫu, hai cờ boolean | Đếm ngược, yêu cầu tắt camera hoặc đặt tay |
| `onHands(ids)` | Tập ID thành viên đang giơ tay | Xác nhận hiển thị, tôn trọng host hạ tay |
| `onVisibility(isSelected, appActive)` | Tab phòng và vòng đời ứng dụng | Nhắc chia sẻ, dừng camera cục bộ, xóa chấm khi xem |
| `onPublish(kind, confirmed)` | AUDIO, VIDEO hoặc SCREEN | Quyết định có đủ điều kiện nhận diện và có nên nhắc |
| `leave()` | Đóng hoặc rời phòng | Hủy subscription, timer, worker, model và track do trợ lý sở hữu |

Dùng `StreamController` hoặc gọi trực tiếp các hàm trên trong test. Truyền các callback `setHand(bool)`, `stopCamera()`, `openSharePicker()` và `notifyRoom()` từ ngoài vào. Trong test chỉ ghi nhận callback và thời điểm, không cần dựng API giả. Khi ghép họp thật thay callback bằng thao tác đang dùng trong toolbar.

## 3. Ghép WSS khi đã có phiên họp

Đọc [signaling](api/signaling.md), [chat](api/chat.md) và [tương tác](api/collaboration.md) trong cùng repo. Dùng luồng chat đã có trong `ChatController`. Tại `_handleIncomingMessage`, sau khi có `wasNew`, gọi `assistant.onMessage(msg, true)` cho tin mới hợp lệ của người khác, độc lập với việc panel chat có đang mở. Không đăng ký thêm `CHAT_MESSAGE`. Mẫu dưới dành riêng cho tay.

```dart
final handSub = signal.onEvent('HAND_CHANGED', (event) {
  assistant.onHands((event.body['raised'] as List).cast<String>().toSet());
}, roomId: roomId);

Future<void> setHand(bool value) async {
  await signal.request('HAND_SET', {'raised': value},
      roomId: roomId, expected: 'INTERACTION_REPLY');
}
```

Sau join hoặc resume, dùng `hands` từ kết quả `INTERACTION_SYNC` đang có. Nếu chưa lấy, gửi body `{"after":0,"includeBoard":false}` và chờ `INTERACTION_REPLY`. So sánh với `selfParticipantId` dạng chuỗi. Phân biệt với `userId` dạng số trong chat. Đọc `raised` từ push, không đảo cờ theo mỗi lần nhận ACK. Tối đa một lệnh tay đang chờ. Lỗi hoặc timeout thì đồng bộ lại, không tự phát lại. Gọi `handSub.cancel()` và tháo callback trợ lý khỏi chat khi giải phóng phiên.

Tin mẫu để thử độc lập với `Message.fromJson`

```json
{"id":101,"userId":42,"displayName":"Ngọc","content":"Khoa ơi, khi nào demo?","sentAt":"2026-12-24T09:15:00Z"}
```

## 4. Quy tắc chức năng và cài đặt

Lưu các lựa chọn theo tài khoản, ví dụ `assistant-42-privacy`. Chỉ lưu công tắc, bí danh và số giây. Mặc định bật thông báo tên, âm báo, câu hỏi và nhắc chia sẻ. Tắt mặc định nhận diện giọng nói, cử chỉ và bảo vệ camera. Không lưu PCM, ảnh, transcript, danh sách câu hỏi hoặc trạng thái đã trả lời ra đĩa.

1. **Gọi tên.** Chuyển chữ thường, bỏ dấu tiếng Việt và dấu kết hợp, đổi đ thành d, thay dấu câu bằng khoảng trắng, gộp khoảng trắng. So sánh cả cụm theo biên từ với tên hiển thị, username và bí danh phân tách bằng dấu phẩy hoặc chấm phẩy. Tối thiểu 2 ký tự. Không coi “khoang” là “Khoa”. Bỏ lời của mình. Giãn thông báo 15 giây mỗi phòng. Khi phòng ở nền, đánh dấu đỏ đến khi mở đúng phòng. Chạm thông báo để chuyển phòng khi phiên còn hợp lệ. Không tự chuyển. Tôn trọng lựa chọn âm thanh và quyền thông báo.
2. **Nhắc chia sẻ.** Mic mình đang phát có “nhìn lên màn hình”, “thấy màn hình ... không”, “mình sẽ chia sẻ màn hình”, hoặc người khác báo “chưa thấy màn hình”, “share screen đi”. Chỉ nhắc khi chưa chia sẻ. Giãn 30 giây. Bấm mới mở bộ chọn nguồn của hệ điều hành. Nếu đang phát SCREEN khi chuyển phòng hoặc thu nhỏ, nhắc tiếp tục hoặc dừng. Kiểm tra lại trạng thái ngay khi người dùng bấm, tránh đảo trạng thái nhầm.
3. **Câu hỏi.** Bỏ URL trước khi xét dấu ? hoặc ？, các cụm “cho mình hỏi”, “tại sao”, “bao giờ”, “khi nào”, “được không”, “ở đâu”. Chỉ tin chat chung của người khác được đẩy trực tiếp. Lưu tối đa 50 câu và 1024 ID chống lặp theo phòng. Nhấn câu để mở chat đến ID gốc nếu còn tải. “Đã trả lời” và “Chỉ câu này” xóa khỏi hộp riêng, không sửa chat. “Không quan tâm” cho ẩn 5, 15, 30 phút hoặc đến khi rời. Trong lúc ẩn vẫn tiếp nhận câu mới có giới hạn. Có nút hiện lại và công tắc tắt hẳn trong cài đặt.
4. **Bảo vệ camera.** Dùng ảnh thô trước phông nền. Sau 10 giây không thấy mặt liên tục thì tắt và giải phóng thiết bị. Cho chỉnh từ 6 đến 120 giây. Trong 5 giây cuối hiện “Giữ camera” để đếm lại. Có mặt thì hủy. Lỗi model, khung lặp hoặc khoảng trống trên 1 giây không được tính là vắng mặt. Không tự bật lại khi thấy mặt hoặc quay về tab.
5. **Cử chỉ.** Tín hiệu `Open_Palm` có điểm từ 0,65 liên tục 1 giây mới gửi true. Chỉ tay do trợ lý vừa giơ mới có thể tự hạ. Không còn thấy lòng bàn tay liên tục 5 giây mới gửi false. Tay xuất hiện lại thì đếm lại. Sau khi host hạ hoặc người dùng thao tác tay, không giơ lại cho đến khi mất cử chỉ ít nhất 0,5 giây. Tắt hẳn camera thì vẫn dùng nút tay thủ công. Chế độ riêng chỉ được mở sau thao tác rõ ràng, có nhãn đang dùng và nút dừng. Tuyệt đối không thêm track riêng này vào PeerConnection.

## 5. Media thực tế

- [Đường media Android](MEDIA_ARCHITECTURE.md) có khung I420 trước hiệu ứng và một kết nối nhận theo từng nguồn. Chưa có đầu ra PCM cho trợ lý. Trước khi triển khai, xác minh khả năng nhận PCM từng track bằng API Dart. Tách nguồn micro cá nhân và `SCREEN_AUDIO`, không mở micro thứ hai.
- Có thể tái sử dụng kết quả Face Landmarker và Gesture Recognizer trong [bộ xử lý hiện tại](../lib/services/effects/vision.dart) khi người dùng bật trợ lý. Không tự bật camera và không gửi hình ảnh để nhận diện từ xa. Kiểm tra riêng chiều xoay, ảnh gương và tải CPU.
- **Giọng nói tiếng Việt** dùng [vosk-model-small-vn-0.4](https://alphacephei.com/vosk/models) cho nhận diện cục bộ. Đây là chức năng chuyển lời nói thành văn bản, độc lập với lọc ồn micro. Web đóng gói `vosk-browser@0.0.8` và mô hình cùng bản build, tải nền khoảng 39 MB sau đăng nhập. Desktop Windows x64 đi kèm bốn DLL từ `com.alphacephei:vosk:0.3.45` và mô hình, tổng khoảng 107 MB. Trên cả hai bản, người dùng chỉ cần bật nhận diện trong cài đặt.
- **Kế hoạch Android** hiện chưa có SDK Vosk và mô hình trong ứng dụng. Khi triển khai, đóng gói mô hình vào assets cùng ứng dụng và chọn SDK Android tương thích ABI. Không dùng DLL Windows, JS Web hay yêu cầu tải thêm trong phòng. Kiểm tra giấy phép, kèm thông báo và giấy phép tương ứng. Bản ZIP gốc 33.656.337 byte có SHA-256 `EFE5C8494212110471A79BEFC48C79DA679E5B1FC52A4FFB500222FF86D622E5`. Kiểm tra khi build, trước khi giải nén. Mô hình giải nén chiếm 53.290.365 byte, chưa gồm SDK.
- Giữ nhận diện **tắt mặc định**. Chỉ khởi tạo từ tài nguyên trong ứng dụng khi bật và có âm thanh hợp lệ. Nếu SDK cần đường dẫn thật, giải nén vào thư mục riêng theo phiên bản ở luồng nền, kiểm tra đầy đủ trước khi dùng. Nếu nạp lỗi, thông báo và giữ cuộc họp hoạt động. Không mở mic chỉ để chuẩn bị mô hình. Đo RAM thực tế khi nạp.
- Trộn kênh về mono, resample đúng 16 kHz nếu đầu vào cần chuyển. Không trộn lẫn người nói. Tách decoder mic mình và tối đa hai người có tiếng mỗi phòng, ưu tiên phòng người dùng chọn khi thiếu tài nguyên. Không chặn audio callback, giới hạn hàng đợi dưới 1 giây. Chỉ kích hoạt nhắc từ kết quả cuối câu, bỏ kết quả lặp. Bỏ transcript sau khi xét quy tắc.
- Khi app bị đưa xuống nền, dừng camera cục bộ và hủy xử lý khi mất quyền. Không cam kết hệ điều hành duy trì nhận diện khi app bị treo. Nếu chỉ chuyển tab nội bộ, giữ nhận âm thanh theo lựa chọn, tắt đầu phát ra loa của phòng nền. Chỉ nhận giọng nói khi được bật. Cấp quyền camera, mic và thông báo đúng lúc người dùng sử dụng từng tính năng. Cài đặt từ chối phải có đường quay lại mà vẫn họp được.

## 6. Tiêu chí bàn giao

Chạy `flutter analyze` và `flutter test` trong repo Mobile. Với các test Dart, giả lập mốc thời gian, không dùng chờ thật. Dùng thiết bị thật ở bước nghiệm thu media sau khi ghép WebRTC.

| Ca | Kết quả bắt buộc |
| --- | --- |
| A và B cùng nhận tin ID 101, socket A nhận lại lần hai | Mỗi phòng chỉ có một câu. Bấm xử lý ở A không ảnh hưởng B. |
| Tên trong chat lịch sử, chat mình, URL có dấu hỏi | Không bật lại cảnh báo hoặc câu hỏi cũ. |
| Bật ẩn 5 phút, nhận thêm 2 tin rồi quay lại sau 301 giây | Hiện lại câu chưa xử lý, không khôi phục câu đã bỏ qua. |
| Giơ 0,9 giây, sau đó đủ 1 giây, hạ 4,9 giây rồi giơ lại | Một true, chưa có false. Hạ liên tục đủ 5 giây mới có false. |
| Host hạ khi tay còn trước camera, sau đó người dùng bấm giơ tay | Không giơ lại ngay và không tự hạ tay thủ công. |
| Mất mặt 7 giây, mất khung 3 giây, thấy mặt hoặc bấm giữ | Không tự tắt sai. Sau 10 giây vắng mặt mới liên tục phải tắt thật. |
| Chỉ camera cử chỉ, chuyển phòng lúc chờ cấp quyền | Không có video sender. Track phải dừng cả khi quyền được trả về muộn. |
| Đang chia sẻ, hệ điều hành dừng trước lúc bấm thông báo | Không mở chia sẻ lại. |
| Đổi tài khoản, reconnect, rời phòng 20 lần | Không rò câu hỏi, nhận trùng, track sống hoặc timer tồn đọng. |
| Cài mới Android, tắt mạng, bật trợ lý với mẫu PCM cục bộ | Khi đã tích hợp, nhận diện được tiếng Việt mà không cần tải gói hay mở mic. Khi tắt, không chạy nhận diện. |
| Hai người nói chồng, 3 phòng, máy yếu | Ghi số câu bỏ sót, độ trễ, RAM, pin, FPS và audio drop. Không chặn luồng gọi để chờ trợ lý. |
