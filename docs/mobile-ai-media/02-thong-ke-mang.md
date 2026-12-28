# 02 · Thống kê chất lượng mạng WebRTC

[Trang đầu](README.md) · [Hai vòng báo cáo Android mẫu](examples/mau-webrtc.json) · [Chính sách AUTO](03-video-thich-ung.md)

**Mục tiêu** — hiển thị số liệu thật cho người dùng, đồng thời cấp dữ liệu cho bộ điều chỉnh video. Nhãn chung mô tả trải nghiệm toàn phòng tại thiết bị đang dùng. Quyết định giới hạn camera dựa trên chiều gửi camera và bằng chứng thoại. Nhãn chung không điều khiển encoder trực tiếp.

## 1. Đăng ký nơi đo

Đề xuất một bộ thu thuộc phiên media, tách bộ đọc plugin khỏi bộ tính Dart thuần. Không gọi `getStats()` từ widget. Giữ tham chiếu PC trong lớp sở hữu nó và cấp cho bộ thu một hàm đọc có thể hủy đăng ký.

| Vị trí trong Flutter | Việc cần làm |
| --- | --- |
| `lib/services/media_publisher.dart`, `MediaPublisher._start`, `_Sender` | Gắn nguồn đo phát khi tạo PC theo kind. Lưu sender từ transceiver để AUTO dùng sau. Tháo khi dừng, thay PC hoặc khởi tạo lỗi. |
| `lib/services/webrtc_service.dart`, `_FlutterWebRtcReceiver` | Cấp hàm đọc cho PC nhận. Đề xuất interface đọc stats tùy chọn để `RemoteVideoReceiver` hiện có, `_HeadlessTestReceiver` và fake receiver trong test vẫn hoạt động khi thiếu stats. |
| `_Channel` và `_ActiveSubscription` | Gắn kind, chiều, người phát, publication, transport và thế hệ PC. Khi nguồn bị thay thế, gỡ đúng đăng ký của nguồn cũ kể cả khi ID người phát vẫn giống. |
| `lib/services/network_stats_service.dart` (đề xuất) | Một lịch lấy mẫu cho tất cả nguồn của phiên. Giữ bộ đếm, dữ liệu đã chuẩn hóa và phát mẫu bất biến. |
| `lib/model/network_stats.dart` | Tái sử dụng `NetworkStats` cho một nhóm theo chiều. Kiểu này chưa chứa thời điểm, khóa nguồn hoặc lịch sử. |
| `lib/services/adaptive_video_service.dart` | Nhận bản chụp lịch sử mà không giữ PC, tham chiếu UI hoặc báo cáo plugin. |
| `lib/ui/components/meeting_header.dart` và `lib/ui/overlays/network_stats_overlay.dart` | Thay nhãn “Tốt” cố định bằng trạng thái đo, mở bảng chi tiết. Hiện nút đi đến `Panel.info`, cần giữ đường xem thông tin phòng trong `ui/sheets/meeting_tools.dart`. |

`MediaPublisher._watchProjection` đã đọc `media-source.frames` mỗi 3 giây và có kiểm tra nhiều lần khung đứng. Khi ghép, chia sẻ kết quả đọc của cùng PC, giữ nhịp kiểm tra cũ. Không tăng nhịp watchdog lên 500 ms, không để mất báo cáo hoặc tạm ngừng chủ động bị coi là nguồn chia sẻ đã chết.

## 2. Cấu trúc mẫu đề xuất

```dart
typedef NetworkSample = ({
  int atUs,
  NetworkStats uplink, NetworkStats downlink,
  NetworkStats voiceUp, NetworkStats voiceDown,
  NetworkStats screenUp, NetworkStats screenDown,
  int? captureWidth, int? captureHeight, double? captureFps
});
```

| Thực thể | Gửi từ máy | Nhận ở máy | Vai trò |
| --- | --- | --- | --- |
| `VIDEO` | `uplink` | `downlink` | Camera, FPS mã hóa và giải mã |
| `AUDIO` | `voiceUp` | `voiceDown` | Lời nói, quyết định ưu tiên thoại |
| `SCREEN` | `screenUp` | `screenDown` | Hình chia sẻ, có chính sách gửi riêng |
| `SCREEN_AUDIO` | Flutter hiện chưa phát kênh riêng này | Đo bổ sung nếu có | Âm thanh của nội dung trình chiếu, không đưa vào hai nhóm thoại |

Tách từng nguồn cho đến bước gộp. Khóa đề xuất là `(sessionEpoch, pcIdentity, transportEpoch, kind, direction, participantId, publication, reportType, reportId, ssrc, rid)`. Một số trường có thể thiếu trong P2P. Luôn có định danh PC và thế hệ cục bộ. Ví dụ hai PC trong JSON cùng có báo cáo `v1` nhưng bộ đếm hoàn toàn độc lập.

### Nhịp tham chiếu Desktop

| Việc | Giá trị mặc định | Cách áp dụng |
| --- | --- | --- |
| Lấy mẫu | 500 ms | Đo thực tế bằng đồng hồ đơn điệu, bỏ lượt nếu vòng trước còn bận |
| Phân tích và cập nhật UI | Mỗi việc 1.000 ms | Dùng mẫu mới nhất, không phân tích lại cùng thời điểm |
| Lịch sử | 40 mẫu | Khoảng cách từ mẫu đầu đến cuối là 19,5 giây khi đều 500 ms. Chỉ RAM. |
| Timeout | 3.000 ms | Hết hạn thì bỏ kết quả muộn. Dữ liệu cũ quá 3 giây không được dùng để điều chỉnh. |
| Giới hạn bộ thu Java | 160 nguồn, dọn counter sau 20 giây, xóa bộ counter khi vượt 4.096 | Mốc bảo vệ bộ nhớ, không phải số người trong phòng. Mobile đo chi phí bridge trước khi quyết định ngân sách riêng. |

Dùng `Stopwatch.elapsedMicroseconds` để tính chênh lệch theo thời gian thu. Một vòng thu chụp danh sách PC còn sống, lấy mỗi PC đúng một lần, không xếp hàng vô hạn. Đặt giới hạn đồng thời, thời hạn chung cho vòng, bắt lỗi từng PC. Ví dụ với PC chậm, chỉ bỏ kết quả của PC đó và tiếp tục xử lý phần còn lại. `Future.timeout` không hủy cuộc gọi native. Khóa bận theo PC phải giữ đến khi Future gốc kết thúc hoặc thế hệ đó bị hủy. Không để timeout này tạo phép đọc thứ hai chồng lên lần đầu.

## 3. Chuyển báo cáo plugin thành số đo

Trên Android đã đối chiếu, `await pc.getStats()` trả `List<StatsReport>`. Mỗi phần tử có `id`, `type`, `timestamp` và `values`. Bridge Android dùng `getTimestampUs()` nên mốc gốc có đơn vị micro giây. Dùng nó để kiểm tra báo cáo có mới hơn trên cùng nguồn, không so trực tiếp với đồng hồ UI. Xác minh lại đơn vị trên iOS hoặc SDK mới. Các trường RTT và jitter trong `values` vẫn tính bằng **giây**.

Đọc hai lượt trong một danh sách. Lượt một lập bản đồ transport, cặp ICE được chọn và liên kết ID. Lượt hai lấy số đo để không phụ thuộc thứ tự trả về.

| Loại `report.type` | Trường cần đọc | Diễn giải |
| --- | --- | --- |
| `transport` | `selectedCandidatePairId`, `dtlsState` | Chỉ định cặp ICE hiện hành. Trạng thái đưa lên UI nếu plugin trả về. |
| `candidate-pair` | `currentRoundTripTime`, `availableOutgoingBitrate` hoặc `availableIncomingBitrate` | Chỉ lấy ID đã chọn. Nếu không có ID mới xét `selected` hoặc `nominated`. Không lấy cặp dự phòng chậm để đánh giá đường đang dùng. |
| `outbound-rtp` | `bytesSent`, `framesEncoded`, `frameWidth`, `frameHeight`, `qualityLimitationReason` | Tốc độ và kích thước gửi. Nếu thiếu bộ đếm encode có thể dùng `framesSent` nhưng phải ghi đúng ý nghĩa. |
| `remote-inbound-rtp` | `localId`, `roundTripTime`, `jitter`, `fractionLost`, `packetsLost`, `packetsReceived` khi có | Phản hồi phía nhận cho chiều gửi của mình. Không cộng bytes lần nữa. Ghép bằng localId nếu có. |
| `inbound-rtp` | `bytesReceived`, `framesDecoded` hoặc `framesReceived`, `framesDropped`, `packetsLost`, `packetsReceived`, `jitter`, kích thước | Tín hiệu nhận từ nguồn xa. Không tính tỷ lệ mất gói chiều gửi từ bộ đếm nhận của máy mình. |
| `media-source` hoặc bộ đếm camera thực | `width`, `height`, `frames`, `framesPerSecond` nếu có | Đánh giá đầu vào trước scale và giới hạn encoder. Không lấy FPS sau encode làm FPS camera. |

Lọc `kind` hoặc `mediaType` đúng audio/video của PC. Dùng kind đã gắn tại thời điểm đăng ký để tách camera khỏi chia sẻ. Không cộng `transport.bytesSent`, bytes của ICE hay các báo cáo `remote-*` vào tổng payload RTP đã tính. Nếu muốn đo chi phí TCP, UDP, relay hoặc tổng băng thông card mạng, cần phép đo khác.

### Tính chênh lệch

```text
dt = (nowUs - previousUs) / 1_000_000
delta(x) = current.x - previous.x
bitrateBps = 8 × delta(bytes) / dt
fps = delta(frames) / dt
droppedFps = delta(framesDropped) / dt
lossPct = 100 × delta(packetsLost) / (delta(packetsLost) + delta(packetsReceived))
lossFromRemotePct = 100 × fractionLost
rttMs = 1000 × roundTripTime
jitterMs = 1000 × jitter
```

- Mẫu đầu chỉ tạo mốc cho các bộ đếm tích lũy. Vẫn lấy RTT, jitter, kích thước, bitrate khả dụng hoặc `fractionLost` nếu có. `fractionLost` hợp lệ trong đoạn 0–1. Khi có cả hai tỷ lệ mất gói hợp lệ, lấy giá trị lớn hơn theo Desktop.
- Mốc báo cáo trùng hoặc lùi thì bỏ và giữ mốc cũ. Khi đếm giảm, SSRC hoặc PC đổi, lấy mốc mới và bỏ phép tính delta bị ảnh hưởng. Không tính khi `dt ≤ 0`, thiếu bộ đếm, delta âm hoặc tổng gói bằng 0. Không biến lỗi đo thành mạng tốt.
- Ví dụ hàm Dart thuần cho tốc độ. Bước kiểm tra khóa và độ mới chạy trước khi gọi hàm.

```dart
double? rate(num? before, num? now, int dtUs, {int factor = 1}) {
  if (before == null || now == null || dtUs <= 0 ||
      !before.isFinite || !now.isFinite || before < 0 || now < before) {
    return null;
  }
  final value = (now - before) * factor * 1000000 / dtUs;
  return value.isFinite ? value : null;
}
```

Dùng `factor: 8` cho byte. Bộ đếm giữ nguyên sau một giây có nghĩa tốc độ đo được bằng 0. Không có bộ đếm có nghĩa chưa đo được.

### Miền hợp lệ của model Flutter

| Trường | Miền hoặc cách đọc |
| --- | --- |
| `rttMs`, `jitterMs` | 0–60.000 ms và 0–10.000 ms |
| `lossPct` | 0–100 phần trăm |
| `bitrateBps`, `availableBitrateBps` | 0–1.000.000.000 bit/s. Chuẩn hóa thành bps trước khi tạo model. |
| `fps`, `droppedFps` | 0–240 khung/giây |
| `width`, `height` | 1–7.680 pixel, số nguyên |
| `connectionState` | Chuẩn hóa thành `connecting`, `connected`, `failed`, `closed` hoặc `unknown` theo dữ liệu thực |
| `profile`, `limitation` | Chuỗi mức áp dụng và nguyên nhân giới hạn. Bỏ trống khi chưa biết. |

Giá trị không hữu hạn, ngoài khoảng hoặc thiếu dùng `null`. Đọc `num` có kiểm tra kiểu trước khi ép sang số nguyên, không đưa nguyên `StatsReport.values` vào `NetworkStats.fromJson`. Giữ số gốc để phân loại, chỉ làm tròn khi hiển thị.

## 4. Gộp số liệu và phân hạng

**Trong một nhóm.** Cộng tốc độ các luồng phân biệt đã biết. Lấy lớn nhất của RTT, jitter, loss, FPS, FPS bỏ và kích thước theo mốc Java, nhỏ nhất của các ước lượng bitrate khả dụng đã biết. Nên giữ thêm từng cặp kích thước theo nguồn trên Mobile để tránh ghép chiều rộng của khung ngang với chiều cao khung dọc khác. Tất cả thiếu thì kết quả thiếu. `qualityLimitationReason` ưu tiên `cpu → CPU_LIMITED` rồi `bandwidth → NETWORK_LIMITED`, `none → NONE`, còn lại `UNKNOWN`.

**Trên bảng tổng.** Sáu nhóm chính lấy max riêng cho từng trường RTT, jitter, loss. Nhãn mạng phân loại bộ ba đó với available để trống. Tổng gửi là tổng bitrate đã biết của ba nhóm up, tổng nhận tương tự với down. Ô FPS và kích thước mặc định của Desktop dùng camera gửi. Âm thanh chia sẻ nếu đo riêng cần chú thích khi cộng thêm vào tổng Mobile.

**Định nghĩa.** Gọi `E(r,j,l)` là có ít nhất một trường đã biết vượt hoặc bằng ngưỡng tương ứng, dùng toán tử HOẶC. Gọi `A` là availableBitrateBps cùng chiều. Điều kiện so sánh với trường thiếu luôn sai.

```text
known    = có ít nhất một trong RTT, jitter, loss
bad      = jitter ≥ 60 hoặc loss ≥ 5 hoặc (A < 350000 và E(200,20,1))
critical = jitter ≥ 100 hoặc loss ≥ 12 hoặc (A < 140000 và E(250,30,2))
healthy  = known và không E(200,35,2)
```

Xét bảng theo thứ tự, dừng ở dòng đầu khớp.

| Điều kiện | Mức nội bộ | Nhãn ngắn đề xuất |
| --- | --- | --- |
| Không có `known` và không có `A` | `UNKNOWN` | Chưa có dữ liệu |
| `critical` | `CRITICAL` | Kém |
| `bad` hoặc `E(500,60,5)` | `POOR` | Kém |
| `E(200,30,2)` | `FAIR` | Trung bình |
| `E(120,15,1)` | `GOOD` | Tốt |
| Còn lại | `EXCELLENT` | Tốt |

Điểm biên của Java đáng lưu ý. Nếu có mỗi `A` thì phân hạng nhóm có thể là `EXCELLENT`, nhưng `healthy` vẫn sai và nhãn chung vẫn `UNKNOWN`. RTT 550 ms một mình làm nhãn kém nhưng chưa đủ để giảm mức gửi camera. Hàm cũ `NetworkStatsCalculator.calculateQuality` dùng ngưỡng khác, không ghép nó vào AUTO.

**Nguyên nhân giới hạn.** Thuật toán Java giữ `CPU_LIMITED` trước tiên, sau đó ưu tiên `NETWORK_LIMITED` nếu `bad`, kế tiếp `CAMERA_LIMITED` khi `0 < captureFps < 30`. Trường hợp còn lại giữ lý do gốc. Đây là gợi ý kỹ thuật. Ví dụ camera đang yêu cầu 20 FPS theo cấu hình ứng dụng có thể được gắn CAMERA_LIMITED dù thiết bị vẫn có khả năng cao hơn.

## 5. Ví dụ tính tay và tiêu chí giao diện

Trong [mẫu JSON](examples/mau-webrtc.json), hai lần thu cách nhau 1 giây, hai PC dùng lại ID `v1`.

| Phép tính | Kết quả |
| --- | --- |
| Camera gửi `(175000 − 100000) × 8` | 600.000 bps, hiển thị 600 kbps |
| Khung đã mã hóa `70 − 50` | 20 FPS, 640×480 |
| Cặp được chọn `pair1` và báo cáo xa | RTT lớn hơn giữa 80 và 75 là 80 ms, jitter 9 ms, mất 1%, khả dụng 1.100.000 bps. Bỏ cặp `unused`. |
| Thoại nhận `(29000 − 25000) × 8` | 32.000 bps, jitter 18 ms |
| Thoại mất `1 / (1 + 49) × 100` | 2% |
| Kết quả | Camera gửi `GOOD`, nhãn tổng `FAIR` do mất gói thoại. Chưa đủ căn cứ tạm dừng video. |

Bảng chi tiết nên có các dòng camera, thoại và chia sẻ theo hai chiều, hiển thị kbps hoặc Mbps hệ thập phân, RTT, jitter, loss, FPS, độ phân giải, lý do giới hạn, mức AUTO và thời điểm mẫu gần nhất. Dùng “—” cho thiếu, “0” cho số 0 đã đo. Chưa có PC hoặc dữ liệu quá hạn thì hiển thị “Chưa có dữ liệu” hoặc “Đang kết nối lại”. Không thay số đo WebRTC bằng RTT heartbeat WSS hoặc số vạch Wi-Fi. Chỉ dựng lại phần số liệu khi có thay đổi.

**Mã đối chiếu trong `src/main/java/client/media/`** — `NetworkStatsConfig`, `NetworkStatsCollector`, `SingleFlightStats`, `RtcQualityMonitor`, `NetworkSample`, `NetworkStatsBuffer`, `NetworkStatsCalculator` và `NetworkQualityAnalyzer`.
