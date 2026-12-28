# 01 · Trợ lý cuộc họp và xử lý AI tại thiết bị

[Trang đầu](README.md) · [Các ca kiểm thử](04-kiem-thu.md) · [83 câu mẫu tiếng Việt](examples/voice_cases.txt)

## 1. Chọn đúng đầu vào

| Tính năng | Đầu vào tối thiểu | Xử lý | Đầu ra |
| --- | --- | --- | --- |
| Gọi tên | Chat mới của người khác hoặc lời nói từ `AUDIO` nhận | So khớp tên. Nhánh âm thanh cần nhận dạng tiếng Việt trước. | Báo cục bộ, chấm đỏ cho phòng chưa xem |
| Hộp câu hỏi | Chat chung trực tiếp | Quy tắc tiếng Việt | Nút dấu hỏi và danh sách riêng |
| Nhắc quên chia sẻ | Chat người khác, lời người khác, lời mình đang phát hoặc sự kiện UI | Quy tắc câu nói kết hợp trạng thái `SCREEN` | Gợi ý mở bộ chọn hoặc dừng chia sẻ |
| Bảo vệ camera | Khung thô của chính mình | MediaPipe Face Landmarker và bộ đếm thời gian | Cảnh báo và dừng camera |
| Tự giơ tay | Khung thô của chính mình | MediaPipe Gesture Recognizer | Yêu cầu giơ hoặc hạ tay qua WSS |
| Hiệu ứng đang có | Camera và cấu hình đã chọn | Điểm khuôn mặt, bàn tay, tư thế, mặt nạ, bộ lọc | Khung sau hiệu ứng dùng chung cho preview và phát |
| Quét nội dung | Một khung `SCREEN` khi bấm | Bộ đọc QR hoặc OCR | Xem, chọn vùng, sao chép hoặc xác nhận mở liên kết |
| Lọc tiếng ồn | Mic cục bộ trước mã hóa | Android hiện dùng xử lý âm thanh WebRTC. Desktop có thêm HarmoChrono. | Âm thanh phát đã xử lý |

Có thể giao ngay phần chat và nhắc theo UI cho người viết Dart. Không cần model ngôn ngữ để làm hai phần này. Nhận diện giọng nói, lọc ồn, quét nội dung và hiệu ứng có đầu vào và vòng đời riêng. Chức năng nghe lại hoặc ghi hình không phải nguồn dữ liệu bắt buộc. Phạm vi này không bao gồm tóm tắt nội dung họp.

## 2. Tổ chức mã Mobile

| Điểm nối | Trách nhiệm |
| --- | --- |
| `lib/controller/chat_controller.dart` | Chuyển một lần tin trực tiếp mới hợp lệ sau xử lý trùng. |
| `lib/services/assistant_rules.dart` (đề xuất) | Hàm thuần chuẩn hóa, phát hiện tên, câu hỏi và tín hiệu chia sẻ. Không phụ thuộc widget. |
| `lib/controller/assistant_controller.dart` (đề xuất) | Sở hữu trạng thái một phiên, thời gian giãn thông báo, nguồn kích hoạt tay và quyền thao tác. Nhận đồng hồ đơn điệu có thể thay trong test. |
| `lib/controller/media_controller.dart` và `lib/services/screen_share_service.dart` | Xác nhận trạng thái phát, chọn nguồn, dừng camera, dừng chia sẻ. Trợ lý chỉ yêu cầu thao tác thông qua chủ sở hữu. |
| `lib/api/collaboration_api.dart` và `lib/controller/collaboration_controller.dart` | Hai tệp hiện còn khung mô tả. Bổ sung lệnh tay và đồng bộ trạng thái bằng `SignalingClient` hiện có. |
| `lib/services/effects/` và cầu nối audio Android | Đẩy kết quả nhận diện đã gắn thế hệ. Hạn chế chuyển ảnh hoặc PCM qua Dart. |
| `lib/ui/screens/meeting_screen.dart`, `ui/components/meeting_header.dart`, `ui/sheets/` dưới `lib/` | Tạo trợ lý theo phiên thật, gắn cảnh báo, hộp câu hỏi, tùy chọn và lệnh thủ công. Không tạo mới trong mỗi lần `build`. |

Gợi ý hợp đồng nội bộ. Các hàm trả về danh sách hành động, lớp điều phối kiểm tra lại quyền và phiên rồi mới thực thi. Không gửi các đối tượng này qua WSS.

```dart
typedef VisionTick = ({
  int atMs, int generation, bool? facePresent, double? openPalmScore
});
typedef SpeechTick = ({
  int atMs, int generation, String sourceId, bool own, bool isFinal, String text
});
```

- `facePresent == null` nghĩa là không có phép đo hợp lệ. `false` chỉ được xuất khi đã chạy thành công và không thấy mặt. Điểm tay `null` nghĩa là không đo, còn `0` là quan sát hợp lệ không thấy lòng bàn tay. Mỗi bộ đếm dùng thời điểm thu mẫu của chính nó.
- Đề xuất có các hàm `onLiveMessage`, `onSpeech`, `onVision`, `onHands`, `onVisibility`, `onPublish`, `dispose`. Hành động gồm hiển thị, chuyển đến tin, yêu cầu dừng thiết bị hoặc đặt giá trị tay tuyệt đối. Kết quả nhận diện chỉ hiện ở máy sử dụng. Trạng thái giơ tay và dừng phát được truyền theo giao thức phòng bình thường.
- Cài đặt lưu theo máy chủ và tài khoản. Mặc định bật gọi tên, âm báo, hộp câu hỏi, nhắc chia sẻ, nhắc khi đổi phòng hoặc thu nhỏ. Mặc định tắt nhận diện giọng, bảo vệ camera và cử chỉ. Cho sửa bí danh và thời gian bảo vệ. Ẩn tạm câu hỏi là trạng thái phiên.
- Chỉ lưu tùy chọn. Không ghi PCM, ảnh, transcript, nội dung câu hỏi hoặc kết quả OCR vào log, tệp phân tích hay cơ sở dữ liệu. Không tự xin quyền mic hoặc camera khi người dùng chỉ bật quy tắc chat.

## 3. Chat trực tiếp, tên và câu hỏi

**Điểm chèn Flutter.** Trong `ChatController._handleIncomingMessage`, sau `_mergeServerMessage(..., fromHistory: false)`, dùng kết quả `wasNew` và `!_isOwnMessage(...)`. Kiểm tra thêm `id > 0`, `userId > 0`, `content` có nội dung và phiên còn hiệu lực. Không gắn thêm listener `CHAT_MESSAGE` trong widget. Loại tin lịch sử, phân trang, pending, ACK, tin hệ thống, tin của mình và tin phát lại đã thấy. Nếu sau này có chat riêng, chỉ đưa chat chung vào trợ lý.

```json
{"id":101,"userId":42,"displayName":"Ngọc","content":"Khoa ơi, khi nào demo?","sentAt":"2026-12-24T09:15:00Z"}
```

Khi người nhận có bí danh Khoa và ID khác 42, mẫu trên tạo **một** cảnh báo tên và **một** câu hỏi. Nhận lại ID 101 trong cùng phiên không sinh thêm gì. Các bộ nhận biết chạy độc lập, không dùng chuỗi `else if` loại trừ nhau.

1. **Chuẩn hóa.** Chuyển chữ thường, phân rã Unicode NFD hoặc dùng bảng ánh xạ tương đương đã kiểm thử, xóa dấu kết hợp, đổi `đ` thành `d`, thay chuỗi ngoài `[a-z0-9]` bằng một khoảng trắng rồi trim. Kiểm tra cả văn bản Unicode tổ hợp và dựng sẵn.
2. **Gọi tên.** Nguồn bí danh gồm tên hiển thị, tên đăng nhập và chuỗi người dùng nhập tách bằng dấu phẩy hoặc chấm phẩy. Desktop giới hạn ô bí danh 180 ký tự. Bỏ bí danh đã chuẩn hóa ngắn hơn 2 ký tự. So cả cụm theo biên từ bằng cách bọc khoảng trắng hai phía. “Khoa” khớp “Khoa ơi” và không khớp “khoang”. Mỗi phòng chỉ báo lại sau 15 giây, cả chat và giọng dùng chung giới hạn. Chỉ đánh dấu đỏ khi phòng không được xem, xóa khi mở đúng phòng. Chạm thông báo mới chuyển nếu phiên còn sống. Nếu thiếu quyền thông báo, hiển thị trong app.
3. **Câu hỏi.** Bỏ URL khớp `https?://\S+` trước khi xét `?` hoặc `？`. Nếu không có dấu hỏi, dùng chuỗi đã chuẩn hóa với biểu thức bên dưới. Kiểm tra toàn chuỗi. Không đưa câu nhận diện bằng mic vào hộp câu hỏi.
4. **Hộp riêng.** Giữ tập ID theo thứ tự thêm tối đa 1.024 và tối đa 50 câu chưa xử lý mỗi phiên, bỏ cũ nhất trước. Dùng ID để mở chat và tìm dòng nếu còn tải. “Đã trả lời” hoặc “Chỉ câu này” loại mục khỏi hộp cục bộ. Không xóa tin gốc, không gửi trạng thái cho cả phòng. “Không quan tâm” cho ẩn 5, 15, 30 phút hoặc đến khi rời phòng, vẫn thu câu mới trong giới hạn. Có nút hiện lại. Tắt hẳn trong cài đặt sẽ ngừng thu và ẩn nút.

```regex
^((cho (minh|em|toi) hoi|tai sao|vi sao|lam sao|bao gio|khi nao|ai biet|co ai)( .*)?|.* (khong|chua|duoc khong|the nao|bao nhieu|o dau|la gi|nao nhi|la ai)( a| vay| nhi)?)$
```

Đây là quy tắc gợi ý. Câu trần thuật có từ cuối trùng mẫu hoặc người khác cùng tên có thể tạo nhắc thừa. Không dùng kết quả để xác minh danh tính hay quyết định quyền.

## 4. Nhắc chia sẻ đúng thời điểm

| Tình huống | Điều kiện và hành động |
| --- | --- |
| Chat người khác | Nhận “chưa thấy màn hình”, “chưa bật chia sẻ”, “share screen đi”, “bật chia sẻ”. Loại câu xác nhận “đã/đang share screen” hoặc “đã/đang chia sẻ màn hình”. |
| Lời của mình | Mic đang phát và nhận diện được bật. Ví dụ “nhìn lên màn hình”, “thấy màn hình chưa”, “mình sẽ chia sẻ màn hình”. |
| Lời người khác | Ưu tiên câu báo thiếu hình, sau đó yêu cầu mở. Loại “không cần”, “đừng chia sẻ”, “thấy rồi”, “tắt chia sẻ”. Câu “đã/đang/sẽ/vừa chia sẻ” một mình không phải yêu cầu. |
| Đang chia sẻ rồi đổi phòng hoặc thu nhỏ | Nếu công tắc tương ứng bật và chính mình vẫn phát `SCREEN` thì nhắc “Tiếp tục” hoặc “Dừng chia sẻ”. Không tự bấm thay người dùng. |

Với ba dòng đầu, chỉ nhắc khi bản thân chưa phát `SCREEN` và không đang chờ hộp quyền hoặc khởi tạo. Giãn 30 giây mỗi phòng. Khi người dùng chọn chia sẻ, hỏi phạm vi rồi gọi `MediaController.startSharing(appOnly: ...)`. Trạng thái `ScreenService.active` có thể mới phản ánh nguồn cục bộ. Chỉ coi phát thành công sau xác nhận đường phát. Nút dừng phải gọi `stopSharing()` khi đúng nguồn vẫn phát. Kiểm tra lại ở thời điểm bấm để tránh khởi động lại sau khi hệ điều hành đã dừng nguồn.

## 5. Tiếng Việt cục bộ bằng Vosk

**Hiện trạng.** Desktop và Web có đường nhận dạng. Flutter chưa tích hợp Vosk. Kế hoạch Android trong `docs/meeting-assistant.md` dùng `vosk-model-small-vn-0.4` đóng gói trong ứng dụng. ZIP gốc 33.656.337 byte, giải nén 53.290.365 byte, chưa tính SDK, bản sao trích xuất và RAM. SHA-256 của ZIP được ghi nhận trong dự án là `EFE5C8494212110471A79BEFC48C79DA679E5B1FC52A4FFB500222FF86D622E5`. Khi tích hợp cần kiểm tra ABI, giấy phép, kích thước APK và khả năng nạp ngoại tuyến. Không dùng DLL Windows hoặc gói JS của Web trên Android.

**Lấy mẫu.** Xem `android/app/src/main/kotlin/com/minimeeting/mnr_flutter/RoomAudio.kt`. Tái sử dụng cách tìm track và gắn `LocalAudioTrack.addSink`, `AudioTrack.addSink` qua plugin. Tách sink trước khi trộn âm ghi hình. Chỉ lấy mic của mình khi đã phát, có chức năng nhắc chia sẻ và được bật nhận diện. Mỗi nguồn `AUDIO` từ người khác có decoder riêng. Bỏ `SCREEN_AUDIO`, âm thanh hệ thống, track đã dừng và lời của mình trong nhánh gọi tên. Không bật ghi hình để nghe PCM.

**Đề xuất worker Android theo mốc Desktop**

1. Chép đúng độ dài PCM16 khi buffer còn hợp lệ, trộn các kênh của cùng một track về mono. Đọc sample rate thật. Nếu chuẩn hóa về 16 kHz thì resample trước khi tạo decoder 16 kHz. Không đổi nhãn 48 kHz thành 16 kHz. Gắn khóa nguồn, thế hệ và thời điểm.
2. Callback audio chỉ đẩy việc qua hàng đợi hữu hạn, không chờ nhận diện. Mốc Desktop giới hạn 80 phần tử, mỗi khối tối đa 4.800 mẫu. Đặt thêm giới hạn độ tuổi dưới 1 giây theo thời gian thực. Khi đầy, bỏ khối cũ, đánh dấu gián đoạn và khởi tạo lại ngữ cảnh câu khi cần. Không làm nghẽn phát thoại.
3. Nạp model khi có dữ liệu hợp lệ. Tối đa hai người nói từ xa và một mic của mình trong phòng được ưu tiên. Khi cần lấy chỗ cho người thứ ba, chỉ thay nguồn xa đã im ít nhất 1.100 ms. Mốc tham chiếu giữ đuôi im lặng khoảng 2.200 ms, đặt lại khi gián đoạn quá 2.500 ms hoặc đổi tần số. Nếu quá tải, dừng nhận diện phòng không ưu tiên. Giữ cuộc gọi.
4. Chỉ kết quả cuối câu còn đúng nguồn và phiên mới kích hoạt quy tắc. Loại kết quả lặp, bỏ văn bản sau xử lý. Tắt công tắc, mất quyền, thay track hoặc rời phiên thì tháo sink và giải phóng decoder tương ứng. Khởi tạo lỗi thì báo trạng thái “Không thể nhận diện giọng nói” và giữ chat, gọi thoại.

**Khớp lời gọi tên.** Tách ranh giới chữ thường sang chữ hoa trong alias trước khi chuẩn hóa. Tên ghép khớp nguyên cụm, có xét cách viết liền. Tên cuối dài từ 2 ký tự được nhận khi theo sau là “ơi” hoặc đứng sau “mời”, “mời bạn/anh/chị/em”. Ngoài ngữ cảnh đó chỉ nhận tên cuối dài từ 4 ký tự, khác `minh`, đứng đầu câu và đứng một mình hoặc trước một từ trong `a nhe ha nay giup mo bat noi tra gui trinh xem kiem nghe vui share chia`. Chỉ dùng khớp gần khi có ngữ cảnh gọi. Cả hai từ cần dài từ 3 ký tự. Thử thay âm đầu `gi/r → d`, `tr → ch`, `x → s`. Nếu chưa khớp, tên gốc phải dài từ 4 ký tự, cùng chữ đầu và sai tối đa một lần thêm, bớt hoặc thay ký tự. Không áp dụng khớp gần vào chat.

**Khớp lời nhắc chia sẻ.** Sau chuẩn hóa đổi các biến thể `mang? (hinh|hin|hihn)` và `screen` về `man hinh` theo biên từ. Các biểu thức dưới đây dùng tìm theo biên từ, lần lượt là hủy, tự trình bày, báo thiếu, yêu cầu và câu kể. Dừng ngay nếu khớp hủy. Với mic mình chỉ xét tự trình bày. Với nguồn xa nhận khi báo thiếu hoặc khi có yêu cầu mà không có câu kể.

```regex
\b(khong can|khoi|(dung|ngung) nhin|(dung|ngung|khong( muon| nen)?)( bat| mo)? (chia se|share)|tat (chia se|share)|(thay|xem duoc) (man hinh )?roi)\b
\b(nhin (len |vao )?man hinh|(thay|xem duoc) man hinh.* (khong|chua)|(toi|minh|em) (se )?(share|chia se) man hinh)\b
\b((chua|khong) (nhin )?(thay|xem) (duoc )?man hinh|chua (bat |mo )?(share|chia se))\b
(^|\b(ban|anh|chi|em|oi|nho|giup|vui long) )(share|chia se) man hinh\b|\b(share|chia se) man hinh (di|voi|nhe|giup|lai)\b|\b(bat|mo) (chia se|share)\b
\b(da|dang|se|vua) (bat |mo )?(share|chia se)\b
```

[83 câu đối chiếu](examples/voice_cases.txt) kiểm tra logic sau nhận dạng. Kết quả các câu chữ không đánh giá độ chính xác của model với giọng thật.

## 6. MediaPipe, bảo vệ camera và giơ tay

**Hiệu ứng hiện có.** Android đã có MediaPipe Tasks Vision 0.10.35 và ba tệp model trong `assets/effects/models/` chiếm khoảng 17,9 MB gồm Face Landmarker, Gesture Recognizer và Pose Landmarker Lite. Khi bổ sung trợ lý, dùng lại các model này. Luồng hiện tại đi từ `EffectController` qua `EffectApi` và `EffectService`, sau đó chuyển tài nguyên và cấu hình cho bộ lọc. Giữ kiểm tra SHA-256 tài nguyên, quyền sticker và tùy chọn riêng theo tài khoản. Không thay danh mục hiệu ứng khi bật bảo vệ camera.

| Nhánh trong `FrameFilter.configure` | Dữ liệu cần | Quy tắc khi ghép trợ lý |
| --- | --- | --- |
| Bộ lọc màu | Độ sáng, độ ấm, tương phản, bão hòa và cường độ | Không buộc chạy nhận diện mặt nếu chỉ chỉnh màu. |
| Biến dạng khuôn mặt, phụ kiện và trigger `Face_` | Điểm trên khuôn mặt và điểm biểu cảm | Tái sử dụng kết quả hợp lệ trước hiệu ứng cho bảo vệ camera. |
| Nhãn dán cử chỉ | Phân loại tay, tư thế tùy trigger | Bật sticker không tự gửi lệnh giơ tay. Tắt sticker không được vô hiệu cử chỉ trợ lý đã chọn. |
| Thay nền | Mặt nạ, tư thế và nền đã chọn | Giữ cơ chế che toàn ảnh nếu chưa có mặt nạ hợp lệ. Không dùng khuôn mặt trên ảnh nền làm bằng chứng người dùng đang có mặt. |

**Tận dụng đường ảnh đang có.** Trong `lib/services/effects/` đọc `android_frames.dart`, `frame_filter.dart`, `vision.dart` và `gestures.dart`. Ảnh I420 thô đi qua xử lý xoay, thu nhỏ và isolate MediaPipe trước khi ghép nền và nhãn dán. Khi đang chạy một lượt suy luận, bỏ qua lượt mới. Giữ điều tiết hiện tại theo thời gian xử lý nhân 1,25, giới hạn 100–320 ms. Đặt nhu cầu face bằng “hiệu ứng cần mặt HOẶC bảo vệ đang bật”, nhu cầu hands bằng “hiệu ứng cần tay HOẶC cử chỉ đang bật”. Kiểm tra cả đường tắt bộ lọc khi không chọn hiệu ứng. Không tạo thêm camera cho mỗi tính năng.

`VisionResult.labels` hiện lọc cử chỉ ở khoảng 0,60. `scores` đang phục vụ khuôn mặt. Cần chuyển riêng độ tin cậy thô `Open_Palm` cho trợ lý, lấy giá trị lớn nhất trong các tay hợp lệ. Không thay ngưỡng sticker để dùng chung. Mẫu lặp, mẫu trễ, lỗi model hoặc không có tác vụ đo không được tính là “vắng mặt” hoặc “đã hạ tay”.

| Quan sát liên tục trên cùng nguồn | Hành động |
| --- | --- |
| Mốc thời gian không tăng hoặc kết quả sai thế hệ | Bỏ mẫu. Nếu cách hai phép đo hợp lệ quá 1 giây, bắt đầu lại khoảng liên tục. |
| Không thấy mặt | Bắt đầu đếm. Mặc định 10 giây, tùy chỉnh 6–120 giây. Chỉ hiển thị “Giữ camera” ở 5 giây cuối. Có mặt hoặc nhấn giữ thì xóa mốc vắng. |
| Hết hạn trên mẫu vắng mặt hợp lệ | Ưu tiên dừng thật qua `MediaController.stop` với đúng phiên camera. Thu hồi ý định phát và giải phóng thiết bị. Không tự bật lại. |
| `Open_Palm ≥ 0,65` đủ 1 giây, chưa giơ, không bị khóa | Gửi một lần `HAND_SET true`. Chờ trạng thái tay từ phòng. |
| Tay do trợ lý giơ đã được xác nhận, mất cử chỉ liên tục 5 giây | Gửi một lần `HAND_SET false`. Thấy lại tay trước hạn thì đếm lại. |
| Người dùng tự thao tác hoặc host hạ tay | Hủy quyền tự hạ. Chặn tự giơ lại đến khi mất cử chỉ liên tục ít nhất 500 ms. |
| Detector treo | Không suy ra vắng mặt từ timer. Đề xuất cảnh báo sau 6 giây thiếu kết quả, dừng camera chỉ dùng cho cử chỉ. |

Nếu camera tắt, nút giơ tay thủ công vẫn dùng được. Chế độ chỉ nhận cử chỉ phải được người dùng chủ động mở, có chỉ báo và nút dừng. Không đưa track riêng này vào PC phát, ghi hình hoặc preview của phòng. Dừng khi app xuống nền, đổi phòng, mất quyền hay đóng chế độ. Kiểm tra quyền trả về muộn.

**Giao thức tay.** Dùng `roomId` của phiên trong envelope hiện có. Màn hình `reaction_sheet.dart` và `video_grid.dart` cần phản ánh trạng thái đã đồng bộ thay cho cờ tay demo.

| Lệnh hoặc push | Body | Cách xử lý |
| --- | --- | --- |
| `INTERACTION_SYNC` | `{"after":0,"includeBoard":false}` | Sau join, resume hoặc kết quả bất định, đọc `hands` từ `INTERACTION_REPLY`. Dùng lại lần sync chung nếu đã có. |
| `HAND_SET` | `{"raised":true}` hoặc `{"raised":false}` | Chỉ một yêu cầu chờ. Mong đợi `INTERACTION_REPLY`. Không đảo cờ khi nhận ACK. |
| `HAND_CHANGED` | `{"raised":["p01","p22"]}` | Thay tập ID, so với `selfParticipantId`. Xử lý được push tới trước ACK. Timeout thì đồng bộ lại, không phát lại mù quáng. |

## 7. Quét chia sẻ và lọc ồn nâng cao

**Quét theo yêu cầu.** Đề xuất `ScreenScanController` nhận khóa phiên, người phát, `publication` và thế hệ track `SCREEN`. Khi bấm “Quét nội dung”, giữ một ảnh đúng chiều trong RAM từ chính track đó rồi chọn QR hoặc OCR Việt và Anh. Dùng một frame sink hoặc API lấy ảnh từ track, không chụp toàn bộ giao diện điện thoại. Hỗ trợ chọn vùng, quy đổi tọa độ theo scale và phần đệm, sửa văn bản, sao chép URL, email, số điện thoại, mã phòng, đoạn mã. Chỉ mở URL HTTP(S) sau xác nhận. Không tự quét theo giây, mở link, kết nối Wi-Fi hay gọi số. Hủy khi đổi nguồn, đóng sheet, chuyển tab, mất kết nối. Giải phóng QR ngay và OCR sau 60 giây rảnh. Thiết kế chi tiết nằm trong `docs/screen-scanner.md` của Flutter.

**Lọc mic.** `lib/services/audio_service.dart` yêu cầu echo cancellation, noise suppression và auto gain control của WebRTC. Desktop có lựa chọn `HarmoChronoFilter` dùng ONNX `model_int8.onnx` 15.518.972 byte, mono PCM16 48 kHz, mỗi lượt 480 mẫu tức 960 byte trong 10 ms, FFT 2.048. Tham chiếu `MicrophoneCapture` dùng worker riêng, hàng đợi tối đa 8 khung và bỏ 6 khung làm nóng khi đánh giá tải. Nếu vượt ngân sách 10,5 ms trong 15 khung liên tục thì quay về lọc ồn WebRTC. Ngưỡng treo là 80 ms.

Nếu nghiên cứu chuyển sang Android, trước tiên chứng minh có điểm chèn tín hiệu đã lọc **vào đường phát** trước mã hóa. Sink chỉ đọc phục vụ nhận diện chưa làm thay đổi âm gửi. Đo trễ, tiếng vọng, tải khi chạy cùng Vosk, tự trở về mic WebRTC nếu không đáp ứng. Chưa có thay đổi SDK hay gói model nào trong đợt tài liệu này.

**Mã đối chiếu ở dự án chính** — `src/main/java/client/assistant/Assistant.java`, `LocalSpeech.java` cùng thư mục, `src/main/java/client/UI/components/MeetingAssistant.java`, `src/main/java/client/media/HarmoChronoFilter.java`, `MicrophoneCapture.java`, `web_client/lib/state/meeting_assistant.dart`, `web_client/test/voice_cases.txt`.
