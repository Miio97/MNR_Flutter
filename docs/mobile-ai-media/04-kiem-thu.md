# 04 · Kiểm thử độc lập và nghiệm thu trên thiết bị

[Trang đầu](README.md) · [Trợ lý](01-tro-ly-ai.md) · [Thống kê](02-thong-ke-mang.md) · [AUTO](03-video-thich-ung.md)

## 1. Cách dùng bộ dữ liệu

Từ thư mục gốc Flutter, tạo test Dart thuần với đồng hồ giả, đọc tệp bằng `dart:io` và `dart:convert`. Các tệp nằm trong `docs/mobile-ai-media/examples/`. Không phải khai báo asset trong `pubspec.yaml` hoặc đóng gói bộ test vào ứng dụng.

| Dữ liệu | Cách phát lại | Tiêu chí |
| --- | --- | --- |
| [voice_cases.txt](examples/voice_cases.txt) | UTF-8, mỗi dòng gồm loại, cờ 1 hoặc 0, bí danh và câu nhận được, ngăn bằng dấu gạch đứng. `name` gọi hàm tên giọng nói, `own` gọi nhắc chia sẻ với mic mình, `remote` dùng lời người khác. | 43 câu gọi tên, 12 câu mic mình, 28 câu người khác. Đối chiếu từng dòng với cờ. |
| [mau-webrtc.json](examples/mau-webrtc.json) | Đọc từng `samples[]` theo `atUs`. Mỗi `pcs[]` có khóa PC, kind, chiều và danh sách `reports[]` theo cấu trúc rút gọn của `StatsReport`. | Mẫu đầu chưa có bitrate và FPS từ delta. Mẫu sau so các trường trong `expectedAtLastSample`. Cho sai số số thực nhỏ, ví dụ 0,001. Trường vắng không bắt buộc so, trường null phải còn thiếu. |
| [kich-ban-auto.json](examples/kich-ban-auto.json) | Khởi tạo policy mới cho từng `cases[]`. Mở rộng từng đoạn từ `fromSec` đến `toSec` **kể cả hai đầu** theo `tickSeconds`. Không tự lấp khoảng trống. | Ghi mức ở lần quan sát đầu và mọi lần thay đổi sau đó. So đúng toàn bộ bản đồ `expectedChanges`, kể cả việc không được phát sinh lần đổi thừa. |

Đoạn mẫu đọc bằng Dart khi chạy `flutter test` trên máy phát triển

```dart
import 'dart:convert';
import 'dart:io';

const folder = 'docs/mobile-ai-media/examples';
final voiceLines = File('$folder/voice_cases.txt').readAsLinesSync();
final raw = jsonDecode(File('$folder/mau-webrtc.json').readAsStringSync());
final scenarios = jsonDecode(
  File('$folder/kich-ban-auto.json').readAsStringSync(),
);
```

**Lưu ý về thời gian.** Bộ AUTO dùng một mẫu mỗi giây để kiểm tra quyết định. Bộ thu thực chạy mỗi 500 ms. Các trường trống ở từng đoạn là `null`, không kế thừa số liệu từ đoạn trước. `capture` theo thứ tự rộng, cao, FPS. Nếu vắng, lấy `defaultCapture`. Dùng `historyCapacity` giới hạn số mẫu, `t × 1000000` làm micro giây và `t.toString()` làm khóa JSON. Kiểm tra giây 0 là một mốc hợp lệ, không dùng 0 làm cờ chưa khởi tạo.

```text
cho mỗi case
    reset chính sách, lịch sử, mốc trước và danh sách chuyển mức
    cho mỗi thời điểm có mặt trong các segment
        tạo mẫu với dữ liệu của segment, các nhóm thiếu để unknown
        thêm mẫu và cắt lịch sử theo sức chứa
        phân tích đoạn liên tục ở cuối lịch sử
        lấy profile mới
        nếu là mẫu đầu hoặc vừa đổi mức thì ghi thời điểm và profile
    so kết quả với expectedChanges
```

## 2. Mốc kiểm chứng lúc bàn giao

| Đã thực hiện | Kết quả | Phạm vi chứng minh |
| --- | --- | --- |
| Đưa văn bản mẫu qua `Assistant.spokenName` và `Assistant.spokenShare` ở mã Java tham chiếu | 83/83 khớp | Logic sau khi đã có văn bản |
| Chạy `NetworkQualityAnalyzer` và `AdaptiveVideoPolicy` với 11 kịch bản | 11/11 khớp ở tổng cộng 259 lượt phân tích | Mốc chuyển mức Java mặc định, gồm cả cao điểm và phục hồi |
| Chuyển dữ liệu mẫu sang `RTCStatsReport`, chạy `RtcQualityMonitor` và `NetworkStatsCalculator.display` | Khớp trường kỳ vọng, RTT 80 ms, jitter 18 ms, loss 2%, gửi 600 kbps, nhận 32 kbps, camera 20 FPS, nhãn FAIR | Kiểm tra phép tính bằng số liệu tổng hợp, không phải đo băng thông thực |
| Chạy 7 tệp test Flutter hiện có bên dưới | 67/67 đạt | Mô hình, đường phòng, chat, media và hiệu ứng hiện hữu |

Các lượt đối chiếu Java dùng công cụ kiểm tra tạm ngoài mã ứng dụng. Bộ bàn giao giữ dữ liệu đầu vào và đầu ra để nhóm viết test Dart độc lập. Chưa kiểm chứng bằng micro, camera, pin, nhiệt độ hoặc tốc độ mạng thực của thiết bị. Các bảng dưới là tiêu chí nghiệm thu khi lập trình, chưa phải kết quả chạy tính năng mới.

Lệnh chạy lại nhóm Flutter đã kiểm tra khi máy đã có dependencies

```sh
flutter test --no-pub --reporter expanded test/model_contract_test.dart test/android_media_test.dart test/effects_camera_test.dart test/room_flow_test.dart test/chat_file_webrtc_test.dart test/audio_devices_test.dart test/live_recording_controller_test.dart
```

Khi tích hợp xong, chạy thêm `flutter analyze` và `flutter test` cho toàn repo. Có thể chia test mới theo `assistant_rules_test.dart`, `assistant_controller_test.dart`, `network_stats_service_test.dart`, `adaptive_video_service_test.dart` và `media_adaptation_test.dart` dưới `test/`.

## 3. Ca cần có cho trợ lý

| Mã | Đầu vào hoặc thao tác | Kết quả kỳ vọng |
| --- | --- | --- |
| AI01 | Tin 101 “Khoa ơi, khi nào demo?” đến hai lần, sau đó load lịch sử | Một thông báo và một câu hỏi nếu người nhận là Khoa. Không có lần báo lại. |
| AI02 | Tin của mình, hệ thống, ACK và một URL `https://example.org/?id=3` | Không tự nhắc, dấu hỏi trong URL không tạo câu hỏi. |
| AI03 | “khoang”, “Khoa”, “KHOA”, tiếng Việt dấu tổ hợp, tên ghép | So theo biên từ. Chat không khớp gần. Giọng nói kiểm tra riêng bằng tệp 83 câu. |
| AI04 | Hai phòng cùng ID tin, thông báo ở giây 0, 14, 15 | Giới hạn tên 15 giây theo từng phòng. Chấm đỏ chỉ xóa khi xem đúng phòng. |
| AI05 | Nhận 51 câu, xử lý một câu, ẩn 5 phút, nhận thêm câu, quay lại sau 301 giây | Không vượt 50 mục. Không phục hồi câu đã xử lý. Tin gốc còn nguyên. Tắt trong cài đặt thì ngừng thu. |
| AI06 | “Chưa thấy màn hình” trong khi mình chưa phát, đang xin quyền, đã phát, hoặc vừa bị thu hồi | Chỉ hiện gợi ý phù hợp trạng thái. Không tự bắt đầu chia sẻ. Lặp trong 30 giây không báo dồn. |
| AI07 | Đang phát SCREEN, chuyển phòng rồi hệ điều hành dừng trước khi bấm thông báo | Không dừng nhầm nguồn khác hoặc tự mở lại. |
| AI08 | Vắng mặt 7 giây, camera treo 3 giây, rồi thấy mặt | Không dừng do khoảng trống. Vắng liên tục đủ 10 giây mới dừng thật. “Giữ camera” đặt lại thời gian. |
| AI09 | `Open_Palm` 0,64 rồi 0,65 đủ 1 giây. Mất tay 4,9 giây, thấy lại rồi mất đủ 5 giây | Một yêu cầu giơ. Chỉ hạ sau đoạn mất liên tục đủ 5 giây nếu tay do trợ lý giơ. |
| AI10 | Push tay đến trước ACK, lệnh timeout, host hạ và người dùng tự giơ | Tập ID hội tụ sau sync. Không đảo cờ hoặc tự hạ tay thủ công. |
| AI11 | Chỉ bật nhận cử chỉ, chuyển nền trong lúc xin quyền | Không phát video. Dừng track trả về muộn và giữ nút tay thủ công. |
| AI12 | Tắt nhận giọng, đổi người nói, hủy track, thiếu model, ba người nói đồng thời | Không tự mở mic. Không trộn người nói. Giới hạn decoder, trả bộ nhớ và giữ gọi thoại. |
| AI13 | Bấm quét khi chia sẻ, đổi publication trước khi OCR trả về | Bỏ ảnh và kết quả cũ. Không tự mở link, không tự quét lặp. |
| AI14 | Không chọn sticker hoặc nền nhưng bật bảo vệ, sau đó bật cả hiệu ứng và cử chỉ | Detector cần thiết vẫn chạy. Chỉ một đường camera và một lần suy luận đang xử lý. |

## 4. Ca cần có cho mạng và AUTO

| Mã | Đầu vào hoặc thao tác | Kết quả kỳ vọng |
| --- | --- | --- |
| NET01 | Chưa có RTP, số 0 hợp lệ, trường thiếu, NaN, delta âm | Không gắn “Tốt” cố định. Tách số 0 khỏi giá trị chưa biết. Không sinh bitrate âm. |
| NET02 | Hai PC trùng ID, cặp ICE dự phòng chậm, RTT giây, timestamp micro giây | Khớp JSON mẫu, chỉ dùng cặp đã chọn, không nhân sai 1.000 lần. |
| NET03 | Replay cùng timestamp, đổi SSRC, thay PC nhưng giữ tên người gửi | Không tính lại cùng dữ liệu, không trừ hai bộ đếm khác nguồn. |
| NET04 | `fractionLost=0.08`, thiếu packetsReceived, sau đó không có gói trong khoảng đo | Đọc phản hồi 8%. Khi thiếu cả fraction và mẫu số hợp lệ thì loss để trống. |
| NET05 | Một PC treo trên 3 giây, PC khác còn tốt | Bỏ kết quả muộn, không xếp thêm lần đọc chồng, PC khác vẫn được đo. |
| NET06 | Chỉ heartbeat WSS hoạt động, WebRTC không có số liệu | UI không tạo RTT giả. Không dùng để nâng profile. |
| NET07 | Mở bảng số liệu, xoay máy, đóng mở sheet nhiều lần | Một bộ thu, không dựng lại lưới video mỗi mẫu. Vẫn mở được thông tin phòng. |
| VID01 | Jitter 60 ms từ giây 0 đến 14, khỏe lại từ giây 15 | LOW ở 4, SAVING ở 14, LOW ở 30, HD ở 45 nếu đủ điều kiện. |
| VID02 | Loss camera 12% kéo dài, không có thoại xấu | LOW ở 2, SAVING ở 3. Không tắt hẳn video. |
| VID03 | Thoại nhận mất 8% hoặc thoại gửi jitter 80 ms liên tục 5 giây | Chuyển VOICE_PRIORITY, giữ AUDIO, không coi SCREEN_AUDIO là mic. |
| VID04 | Mất mẫu quá 3 giây, đo lại, chỉ có bitrate khả dụng | Bắt đầu lại đoạn bằng chứng. Thiếu RTT, jitter và loss thì không tự nâng. |
| VID05 | Băng thông 749.999 rồi 750.000 bps, capture 640×360 và 640×480 | Phân biệt điều kiện tăng HD. Không ghi 720p nếu encoder đang gửi 640×480. |
| VID06 | Native trả false, ném lỗi, thiếu encodings hoặc host dừng khi await | Không cập nhật mức đã áp giả. Không mở lại thiết bị. Retry còn hợp lệ cách ít nhất 5 giây. |
| VID07 | Liên tục ghim, đổi trang, đổi người chia sẻ, nhận ACK lớp đến muộn | Chỉ giữ nguồn cần xem, không vượt trần. Không ghi ACK vào transport mới, vẫn nghe thoại. |
| VID08 | So nguồn đơn lớp với nguồn nhiều lớp và phòng trực tiếp | Đo kích thước, byte thực của luồng nhận. Không báo tiết kiệm chỉ dựa trên ACK. Không gọi SFU đổi lớp cho direct. |
| VID09 | Mạng yếu khi chia sẻ, rồi người dùng tắt camera và dừng chia sẻ trước lúc mạng hồi | Không phục hồi thiết bị đã tắt. Watchdog không nhầm khoảng tạm dừng chủ động. |
| VID10 | `CPU_LIMITED` kéo dài khi bật hiệu ứng và lời nói vẫn tốt | Giảm FPS và mức theo quy tắc CPU. Không hiển thị nguyên nhân mất mạng khi chưa có bằng chứng. |
| VID11 | Đang ở lớp high, đổi RTT lần lượt 400, 401, 800, 801 ms sau các khoảng giữ | Phân biệt dấu > ở chiều nhận. Sau khi xuống low, cần mẫu tốt liên tục 8 giây để trở lại high. |

## 5. Nghiệm thu kết hợp

1. Dùng một thiết bị Android thật cùng một máy Desktop hoặc Web ở phòng thử. Kiểm tra lần lượt chỉ mic, chỉ camera, cả hai, chia sẻ, tắt cả hai. Lặp ở đường SFU, phòng cá nhân trực tiếp và nếu có điều kiện thì TURN. Đo baseline với cùng nguồn, ánh sáng, chuyển động và số người.
2. Chạy lại khi bật từng tính năng, rồi bật đồng thời hiệu ứng, nhận giọng và AUTO. Dùng mạng thử có kiểm soát, thay một yếu tố mỗi lần. Theo dõi riêng trễ cao, jitter, mất gói, giảm dung lượng gửi, giảm dung lượng nhận và phục hồi. Không dùng máy chủ sản xuất cho bài gây tải.
3. Thực hiện mất kết nối ngắn, resume, host dừng phát, đóng rồi mở lại cùng mã phòng, đổi tài khoản và 20 vòng vào/ra. Kiểm tra số listener, timer, sink, PC, decoder và mức RAM sau khi ổn định. Không còn callback cập nhật phòng cũ.
4. Lưu kết quả đã loại dữ liệu cá nhân theo mẫu dưới. Đặt dấu “chưa đo” nếu plugin không cung cấp, ví dụ FPS render thường cần bộ đếm phía renderer riêng. Không kết luận giảm tải từ nhãn mức hoặc số đo một lần.

| Nhóm | Ghi khi đo |
| --- | --- |
| Bối cảnh | Bản build, thiết bị, hệ điều hành, loại đường truyền, số nguồn phát và nhận, thời lượng |
| Mạng và hình | RTT, jitter, loss, bps thực gửi và nhận, available, capture/encode/decode/render FPS, kích thước, khung rơi, thời điểm đổi mức |
| Thoại | Số lần ngắt tiếng, thời gian đến ưu tiên thoại, thời gian phục hồi, trạng thái mic và chia sẻ |
| Trợ lý | Số báo đúng, báo nhầm, bỏ sót, độ trễ trung vị và P95, trễ lần đầu nạp model |
| Tài nguyên | CPU, RAM, nhiệt độ, pin, số PC, lượt getStats bị bỏ, hàng đợi xử lý, số sink và worker còn lại |

Với trợ lý, tính độ chính xác trong các lần đã báo bằng `đúng / (đúng + báo nhầm)` và tỷ lệ phát hiện bằng `đúng / (đúng + bỏ sót)`. Nếu mẫu số bằng 0 thì để chưa xác định. Chỉ ghi số đếm và thời gian, tránh lưu âm thanh, ảnh, nội dung cuộc họp, token, SDP hoặc địa chỉ mạng của người dùng.
