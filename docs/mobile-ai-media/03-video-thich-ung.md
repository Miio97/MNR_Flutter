# 03 · Video tự thích ứng và ưu tiên thoại

[Trang đầu](README.md) · [Quy tắc đo tín hiệu](02-thong-ke-mang.md) · [11 kịch bản chuyển mức](examples/kich-ban-auto.json)

## 1. Chia ba quyết định

1. **Máy đang gửi.** Giới hạn bitrate, FPS và kích thước của sender camera. Bộ điều khiển tắc nghẽn trong WebRTC vẫn tự quyết định lượng dữ liệu gửi thực tế bên dưới trần. Phân tích chia sẻ bằng lịch sử riêng.
2. **Máy đang nhận.** Chọn ai cần nhận theo viewport rồi yêu cầu lớp video phù hợp nếu người phát hỗ trợ nhiều lớp. Giảm số video nhận có thể giảm cả dữ liệu và công giải mã.
3. **Bảo vệ thoại.** Chỉ chuyển sang `VOICE_PRIORITY` khi có bằng chứng thoại xấu kéo dài. Giữ `AUDIO`. Khi phục hồi, chỉ cho phát lại nguồn trước đó vẫn còn được phép và được người dùng yêu cầu.

**Đề xuất Mobile** — lập trình phương án Desktop trong `lib/services/adaptive_video_service.dart`. Để thuật toán thuần Dart trả quyết định, lớp media chịu trách nhiệm áp dụng. Giữ AUTO, không thêm lựa chọn chất lượng thủ công. Không cần đổi codec hoặc tạo mới PeerConnection khi chỉ đổi trần.

## 2. Các mức gửi camera theo Desktop

| Mức nội bộ | Nhãn | Trần kích thước ngang | FPS tối đa | Bitrate tối đa cho một encoding |
| --- | --- | --- | --- | --- |
| `HD` | HD | 1280×720 | 30 | 2.500.000 bps |
| `LOW` | Tiêu chuẩn | 640×360 | 30 | 600.000 bps |
| `SAVING` | Tiết kiệm | 320×180 | 15 | 200.000 bps |
| `VOICE_PRIORITY` | Tạm dừng video để ưu tiên thoại | Ngừng phát hình | Không áp dụng | Encoding không hoạt động |

Trong enum Java, `VOICE_PRIORITY` mang số cấu hình dự phòng giống `SAVING`. Thao tác quyết định là `encoding.active = false`. Không báo đang phát 200 kbps khi video đã tạm ngừng. Có thể còn gói điều khiển của kết nối.

**Giới hạn thực tế.** `lib/services/camera_service.dart` hiện yêu cầu 640×480 ở 20 FPS. Mức `HD` chỉ cho phép tăng trần. Đầu vào 20 FPS không sinh ra 30 khung khác nhau mỗi giây. Chỉ dùng kích thước và tốc độ capture thật khi tính scale. Nếu nâng cấu hình capture ở lần mở camera sau, cần đo nhiệt, pin, CPU và độ trễ khi bật hiệu ứng. Không mở lại camera giữa cuộc gọi chỉ để đạt tên mức.

### Vì sao hai client có thể chạy khác nhau

| Nội dung | Desktop, mốc Mobile đề xuất | Web tại `web_client/web/meeting_io.js` |
| --- | --- | --- |
| Nhịp | Thu 500 ms, phân tích mỗi giây | Kiểm tra khoảng 2 giây |
| Hạ mức | Bằng chứng xấu liên tiếp theo thời gian, có CPU và thoại | Hai lượt xấu, xét RTT > 400 ms, loss > 5% hoặc có `bandwidth` |
| Nâng mức | Phục hồi đủ 15 giây và ràng buộc đầu vào | Tám lượt tốt, có dữ liệu, RTT nếu có < 200 ms, loss nếu có < 2%, không xấu |
| Khoảng đổi | 10 giây, có ngoại lệ khẩn cấp | Hơn 10 giây từ lần đổi |
| FPS camera theo thứ tự thấp đến cao | 15, 30, 30 | 15, 24, 30 |

Không lấy số lượt của Web nhân với nhịp 500 ms. Điều đó sẽ làm hạ quá sớm và tăng lại quá nhanh.

## 3. Tạo bằng chứng theo thời gian

Dùng `E`, `bad`, `critical` và `healthy` định nghĩa ở [mục phân hạng](02-thong-ke-mang.md). Giá trị đầu vào đã chuẩn hóa bằng ms, % và bps. `U` là camera gửi. `VU` và `VD` là thoại gửi và nhận. Với chia sẻ, thay `U` bằng `screenUp` và dùng thông số capture của màn hình.

```text
voiceBad   = VU.E(600,80,8) hoặc VD.E(600,80,8)
voiceGood  = ít nhất một chiều thoại có RTT, jitter hoặc loss
             và mỗi chiều có số đo đó đều healthy
CPU        = U.limitation bằng CPU_LIMITED
degrade    = liên tục (U.bad hoặc CPU)                       ≥ 4 giây
critical   = liên tục U.critical                              ≥ 2 giây
voiceThreat  = liên tục voiceBad                              ≥ 5 giây
voiceHealthy = liên tục voiceGood                             ≥ 15 giây
recover      = liên tục (U.healthy và !voiceBad và !CPU)       ≥ 15 giây
hdCapable    = (captureWidth > 640 hoặc captureHeight > 360)
               và captureFps > 0 và U.availableBitrateBps ≥ 750000
```

**Tính “liên tục”.** Duyệt lùi từ mẫu cuối tới mẫu đầu tiên còn thỏa điều kiện. Dừng ngay khi gặp mẫu sai hoặc khoảng cách giữa hai mẫu lớn hơn 3.000 ms. Lấy thời điểm cuối trừ thời điểm đầu của đoạn vừa tìm. Một mẫu đúng đơn lẻ tương ứng 0 giây. Nếu mẫu xấu đầu tiên ở giây 0, mẫu ở giây 4 mới đủ 4 giây. Không dùng số lượng mẫu nhân chu kỳ danh nghĩa. Bỏ mốc không tăng và kết quả đã cũ trên 3 giây ở lớp điều phối.

`hdCapable` dùng `600000 × 1,25` để thử tăng khi đang bị chặn ở mức tiêu chuẩn. Dùng ước lượng băng thông khả dụng cùng chiều, không dùng bitrate thực gửi. Thiếu ước lượng thì không nâng từ LOW lên HD theo Java. Điều kiện dùng **hoặc** cho kích thước nên 640×480 ở 20 FPS cũng thỏa phần capture. Thanh trạng thái cần hiện độ phân giải thực đo.

## 4. Máy trạng thái chính xác của bộ gửi

Khởi tạo chính sách với `HD`, chưa có thời điểm thay đổi. `cooldown` đúng khi đã đổi mức và thời gian từ lần đổi gần nhất nhỏ hơn 10 giây. Mỗi lần phân tích chỉ áp dụng nhánh đầu tiên thỏa điều kiện.

```text
nếu đã xử lý cùng mốc hoặc cũ hơn                 → giữ nguyên
nếu voiceThreat                                   → VOICE_PRIORITY
nếu đang VOICE_PRIORITY
    nếu (voiceHealthy hoặc recover)
       và xếp hạng U hiện tại khác POOR và CRITICAL → SAVING
    ngược lại                                      → giữ nguyên
nếu (degrade và không cooldown) hoặc critical       → hạ một bậc
nếu recover và không cooldown và
   (chưa đổi lần nào hoặc đã qua ít nhất 15 giây)
    nếu đang SAVING                               → LOW
    nếu đang LOW và hdCapable                     → HD
các trường hợp khác                               → giữ nguyên
```

- Đường hạ mức thông thường là `HD → LOW → SAVING`. `critical` bỏ qua cooldown nhưng mỗi lượt vẫn chỉ hạ một bậc. Ở SAVING vẫn giữ video nếu thoại không bị đe dọa. RTT camera cao đơn lẻ, cảnh tĩnh ít byte hoặc `qualityLimitationReason = bandwidth` đơn lẻ chưa đủ để kết luận cần hạ.
- `voiceThreat` bỏ qua cooldown. Khi đang tạm dừng, camera có thể không còn số đo. Nếu thoại khỏe đủ thời gian và `U` là `UNKNOWN` thì Java cho về SAVING. Chiều ngược lại, nếu không có số đo thoại nhưng camera khỏe liên tục và không có `voiceBad` thì `recover` cũng có thể cho thoát. Nếu cả hai mất dữ liệu thì giữ nguyên. Không coi mất socket là bằng chứng phục hồi.
- Cập nhật `changed` chỉ khi mức thực sự đổi trong policy. Tách `desiredProfile`, `applying` và `appliedProfile` để lỗi plugin không tạo thông báo đã áp dụng thành công. Nếu chủ sở hữu phiên thay PC, xóa mốc, bằng chứng và công việc cũ. Không dùng reset về HD như lệnh bật camera.
- Camera và màn hình có hai lịch sử phân tích. Không lấy jitter của camera người khác để hạ bitrate camera mình. Hai nguồn hình cùng chịu quy tắc ưu tiên thoại.

**Ví dụ diễn biến.** Máy bắt đầu HD. Jitter camera là 60 ms từ giây 0 đến 14, thoại vẫn bình thường. Đến giây 4 chuyển LOW, đến giây 14 chuyển SAVING. Mạng tốt trở lại từ giây 15, đầu vào và băng thông đủ. Đến giây 30 lên LOW và giây 45 mới lên HD. Nếu chỉ có thoại mất 8% liên tục từ giây 0 đến 5, giây 5 chuyển thẳng VOICE_PRIORITY.

## 5. Áp dụng trên Android

### 5.1. Điểm chèn và kiểm tra kết quả

Trong `MediaPublisher._start` hiện gọi `await pc.addTransceiver(...)` với `SendOnly` mà không giữ kết quả. Đề xuất giữ `transceiver.sender` trong `_Sender` gắn đúng kind và thế hệ. Sau khi SDP được áp thành công, lấy thông tin sender hiện hành theo ID từ `pc.getSenders()` khi cần. Không sửa sender AUDIO trong đường cấu hình video.

| API của phiên bản đã đối chiếu | Cách dùng |
| --- | --- |
| `RTCRtpSender.parameters` | Getter Dart trả bộ tham số đang giữ. Kiểm tra `encodings` có tồn tại và không rỗng. Không gọi API JS `getParameters()` trên đối tượng Dart. |
| `RTCRtpEncoding.active` | Trạng thái bật của từng encoding. Tôn trọng tạm ngừng của người dùng và trạng thái bản phát. |
| `maxBitrate`, `maxFramerate`, `scaleResolutionDownBy` | Lần lượt `int` bps, `int` FPS, `double` từ 1 trở lên. Giữ nguyên RID, codec, số encoding, thứ tự và các trường không điều khiển. |
| `await sender.setParameters(p)` | Trả `bool`, có thể ném lỗi. Bản Dart cache `_parameters` trước khi native trả lời, nên đọc lại ngay cùng getter chưa xác nhận thành công. |

Trình tự thực hiện đề xuất cho một sender

1. Chụp khóa `(phiên, PC, senderId, thế hệ, yêu cầu)` và thông số đã được xác nhận trước. Một thao tác native đang chạy trên mỗi sender. Nếu phát sinh thêm yêu cầu, gộp và giữ mức mới nhất.
2. Lấy bộ tham số hiện hành hợp lệ. Làm việc trên bản sao đầy đủ, tránh sửa trực tiếp bản cuối đã xác nhận. Nếu dùng `RTCRtpParameters.fromMap(p.toMap())` cần kiểm tra các trường tùy chọn, đặc biệt `rtcp` và danh sách encoding. Kiểm thử vòng chuyển đổi giữ nguyên các trường bắt buộc của plugin.
3. Tính trần và `active` cho từng encoding. Kiểm tra lại PC chưa đóng và đúng thế hệ rồi gọi `setParameters`. Không giữ khóa UI hoặc khóa toàn bộ phòng trong lúc await.
4. Khi trả về `true` và còn đúng phiên thì cập nhật mức đã áp. Đối chiếu với sender lấy lại từ PC và các báo cáo `outbound-rtp` sau một vài vòng. Hình tĩnh có thể gửi ít hơn trần. Chỉ hiển thị FPS, độ phân giải theo số đo thật.
5. Nếu `false`, ngoại lệ hoặc không có encoding, giữ mức thành công trước, báo giới hạn áp dụng, không xác nhận giả. Đọc lại tham số native trước lần sau, giãn thử lại tối thiểu 5 giây theo Desktop. Hủy retry khi người dùng tắt hoặc phiên kết thúc. Tránh vòng lặp tạo PC.

### 5.2. Tính giới hạn hiệu dụng

```text
scale = max(1.0, sourceWidth / targetWidth, sourceHeight / targetHeight)
fps   = min(fps nguồn nếu biết, fps mức, mọi trần bổ sung có hiệu lực)
bps   = min(bps mức, mọi trần bitrate có hiệu lực)
```

Áp dụng trên cùng hướng ảnh. Đề xuất Mobile xoay kích thước đích nếu ảnh thật ở hướng dọc, kiểm tra metadata xoay trước để không xoay hai lần. Ví dụ 1280×720 xuống 640×360 dùng scale 2. Nguồn 640×480 với đích 640×360 dùng scale khoảng 1,33 nếu giữ tỷ lệ và không crop. Không ép video 4:3 thành 16:9.

| Điều kiện Desktop | Tác động cần cân nhắc trên Mobile |
| --- | --- |
| `CPU_LIMITED` | Trần 15 FPS, giữ hạn chế CPU đến khi đủ điều kiện phục hồi. Kiểm tra chi phí xử lý MediaPipe và hiệu ứng. |
| Camera đang qua TURN | Trần 1.500.000 bps, 24 FPS, tối đa 1280×720. Chỉ áp theo đường relay thật hoặc chính sách buộc relay có căn cứ. |
| Cấu hình ứng dụng | Desktop còn lấy min với chiều cao, FPS và kbps trong `ApplicationProfile`. Chỉ áp thông số Mobile thực sự nhận được. |
| Đồng thời chia sẻ | Desktop giới hạn camera ở SAVING khi qua SFU, LOW khi trực tiếp. Hết chia sẻ thì bỏ trần này và áp lại chính sách còn hiệu lực. |
| `SCREEN` | Desktop mặc định tối đa 1920×1080, 24 FPS, 1.800.000 bps ở mức cao. Không gán nhầm 720p/30 của camera cho màn hình. Đọc kích thước track trình chiếu thực tế trên Android. |
| Nhiều lớp phát | Java giữ trần FPS chung, nếu không yêu cầu high thì tối đa 24 FPS khi có mid, 15 FPS khi chỉ có low. Flutter hiện phát một encoding theo đường đang dùng. |

### 5.3. Ưu tiên thoại và quyền người dùng

- Đề xuất tách `userWantsVideo`, `allowedByRoom`, `captureLive`, `networkPaused`, `userPaused`. Phát hiệu dụng khi mọi điều kiện cho phép và không có cờ tạm dừng. Thao tác tắt, host thu hồi, camera tự bảo vệ hoặc Android kết thúc MediaProjection có hiệu lực ngay cả khi policy đang chờ.
- Khi vào `VOICE_PRIORITY`, giữ mic và nhận thoại, ngừng encoding hình của mình bằng `active=false` nếu SDK thực thi được. Kiểm tra thực tế delta frames và bytes. Trên Desktop luồng chia sẻ chờ xác nhận phát trước khi áp tạm ngừng, giữ cấu hình riêng để phục hồi. Không phát lệnh `SCREEN_PAUSE` vì không có lệnh đó. Không sử dụng cơ chế `VIDEO_PAUSE/RESUME` dành cho giữ đường phát khi người dùng tắt mở để thay cho mọi lần đổi bitrate.
- Thu hẹp tập nhận hình và âm thanh hệ thống của chia sẻ, giữ các nguồn `AUDIO`. Flutter `setViewport` hiện tác động VIDEO. Muốn tạm ngừng cả chia sẻ cần điều phối thêm `SCREEN` và `SCREEN_AUDIO` khi tính tập mong muốn. Không để watchdog của projection tự kết thúc do chính thao tác tạm ngừng. Nếu SDK không tạm dừng được, báo trạng thái chưa áp dụng và giữ thoại, không tự đóng rồi xin lại thiết bị.
- Khi đủ điều kiện phục hồi, tính lại quyền hiện tại, nguồn mới nhất, viewport và mức SAVING. Không dùng danh sách PC cũ. Không tự bật mic, camera hoặc chia sẻ mà người dùng đã tắt, kể cả sau reconnect. Tạm dừng phát vẫn có thể giữ thiết bị đang capture, UI phải thể hiện rõ và cho người dùng dừng hẳn.

## 6. Tối ưu chiều nhận và giao thức SFU

**Hành vi Flutter hiện tại.** `WebRtcService._Channel` loại chính mình và giới hạn tối đa 12 đường nhận camera, một SCREEN và một SCREEN_AUDIO khi có. `_desiredLayerFor` dùng high nếu là direct, không phải nguồn hình hoặc chỉ còn một nguồn. Khi có người ưu tiên, nguồn đó high và các ô còn lại low. Không có ưu tiên thì hiện dùng high cho tất cả nguồn hiển thị. Trần kỹ thuật 12 không phải mục tiêu phải nhận đủ 12. Với bố cục một chính và năm nhỏ, chỉ đăng ký những ô đang được xem.

**Mốc `ReceiverLayerPolicy`.** Khởi tạo high. Khi vừa được ưu tiên, Java đặt lại và giữ high 3 giây. Đánh giá theo thứ tự dưới đây. Các phép so sánh ở đây dùng dấu lớn hơn nghiêm ngặt, khác ngưỡng hạ mức gửi.

| Bằng chứng | Mức mạng |
| --- | --- |
| Thiếu cả RTT và loss | Giữ mức hiện tại |
| Chưa đủ 5 giây sau lần đổi | Giữ mức để chờ khung chính và đo lại |
| RTT > 800 ms hoặc loss > 10% | low |
| RTT > 400 ms hoặc loss > 4% | mid |
| Có số liệu, mọi RTT đã biết < 200 ms, mọi loss đã biết < 2%, đủ 8 giây | high |
| Còn lại | Giữ mức |

Java dùng mẫu gộp hiển thị. Đề xuất Mobile đánh giá theo chiều nhận của nguồn, yêu cầu bằng chứng mới liên tục khi nâng, hủy mốc tốt nếu mất mẫu. Ghép `requestedLayer = min(viewportLayer, networkLayer)` theo `low < mid < high`. Ưu tiên tạm thời không được mở lại nguồn khi đang bảo vệ thoại. `LOW` của bộ gửi là mức tiêu chuẩn 640×360, còn `low` của SFU là lớp không gian thấp nhất.

**Luồng lệnh.** Dùng `MediaApi.send` của phòng. Bảng ghi body rút gọn, thay SDP và ID minh họa bằng dữ liệu thật. `K` là VIDEO hoặc SCREEN cho điều khiển lớp.

| Bước | Lệnh và body | Kết quả |
| --- | --- | --- |
| Phát | `K_PUBLISH {"sdp":"<offer>"}` | Đọc answer và ID bản phát. Chỉ thêm `simulcast:true` khi thực sự có nhiều lớp phát. |
| Theo dõi | `MEDIA_WATCH {}` rồi nhận `MEDIA_SOURCES` | Snapshot theo người xem. Đọc `generation`, `revision`, `sources[kind][participantId]`, `pausedSources` và khi có `simulcast[publication]`, `demands`. |
| Nhận | `VIDEO_SUBSCRIBE {"source":"p02","publication":"pub7","sdp":"<offer>","layer":"low"}` | Áp answer, giữ `transport` của **đường nhận**. |
| Đổi lớp | `VIDEO_LAYER {"transport":"sub8","layer":"mid"}` hoặc `SCREEN_LAYER` | Ghép `VIDEO_REPLY` hoặc `SCREEN_REPLY` với đúng request. Khi SFU chuyển lớp cần chờ khung chính. |
| Bỏ nguồn | `K_UNSUBSCRIBE {"transports":["sub8"]}` | Flutter chia nhóm tối đa 6 ID mỗi lệnh. Dọn receiver và mốc đo. |

`simulcast` cho biết nguồn có nhiều lớp hay không. `demands` là nhu cầu lớp dành cho luồng mình đang phát. Không lấy `publication` thay `transport` của subscription. Snapshot đầy đủ có thể nhảy revision. Bỏ bản cũ, tính lại tập mong muốn khi ghim, đổi trang, đổi publication, bắt đầu chia sẻ hoặc phục hồi.

**Rủi ro cần xử lý.** Hiện `_reconcileSubscriptions` có đường ghi `existing.layer` trước khi `_updateLayer` hoàn tất, còn lỗi có thể bị bỏ qua. Khi ghép AUTO, tách `desiredLayer`, `inFlightLayer` và `ackedLayer`. Chỉ một lệnh đang chờ mỗi subscription. Khi người dùng đổi liên tục, áp đích mới nhất sau phản hồi. Nếu lỗi, không xác nhận đích. Nếu nguồn đã thay, bỏ phản hồi cũ. ACK có thể thành công cả với nguồn đơn lớp, cần dùng `inbound-rtp` xác minh kích thước và byte trước khi kết luận giảm tải. Thu nhỏ widget đơn thuần không làm giảm bitrate.

**Phòng cá nhân trực tiếp.** `K_PUBLISH {direct:true,sdp}` có thể trả transport mà chưa có answer. Flutter gửi `K_SUBSCRIBE` với `sdp: "direct"`, nhận offer, trả `DIRECT_ANSWER` và bên phát áp answer đúng publication. Giữ cơ chế `completeSdp` chờ ICE hiện có. Không thêm lệnh ICE riêng hoặc gọi SFU đổi lớp cho P2P. Dùng điều chỉnh sender cục bộ, giữ đường trực tiếp và kiểm tra riêng trường hợp relay.

**Mã đối chiếu** — `src/main/java/client/media/AdaptiveVideoPolicy.java`, `NetworkQualityAnalyzer.java`, `VideoCallController.java`, `NativeVideoSession.java`, `ReceiverLayerPolicy.java`, `ScreenCallController.java`, `ScreenVideoInput.java`, `media/video/simulcast.go`, `web_client/web/meeting_io.js` và `lib/api/media_api.dart` của Flutter.
