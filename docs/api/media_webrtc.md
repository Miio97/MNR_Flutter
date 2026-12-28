# Media qua WebRTC

[Chỉ mục](README.md) · [Kết nối WSS](signaling.md) · [Model thống kê](../../lib/model/network_stats.dart)

[MediaApi](../../lib/api/media_api.dart) ghép yêu cầu và phản hồi WSS. [WebRtcService](../../lib/services/webrtc_service.dart) quản lý đăng ký nguồn. [MediaPublisher](../../lib/services/media_publisher.dart) điều phối một PeerConnection riêng cho từng loại. Android phát và nhận `VIDEO`, `AUDIO`, `SCREEN` và `SCREEN_AUDIO`. Luồng phát âm thanh hệ thống yêu cầu Android 10 trở lên và quyền thu âm. Xem [kiến trúc Android](../MEDIA_ARCHITECTURE.md).

## Khởi tạo

- Sau khi xác thực, gọi `GET /api/v1/ice` hoặc khi đã vào họp gửi `ICE_CONFIG {} → ICE_REPLY`. Đọc [iceServers và ttlSeconds](examples/responses/http-ice.json). Mobile dùng `ICE_CONFIG` qua WSS. Trên AWS, máy chủ `minimeetingroom-turn.duckdns.org` cung cấp STUN và TURN qua cổng 3478, TURN/TLS qua cổng 5349. Thông tin TURN có hiệu lực 3600 giây. Dùng danh sách nhận được theo phiên, kể cả khi rỗng, và lấy lại khi hết hạn. Không đưa khóa TURN của server vào ứng dụng.
- Sau ROOM_JOINED hoặc ROOM_RESUMED, gửi `MEDIA_WATCH {} → MEDIA_REPLY` và lắng nghe `MEDIA_SOURCES`. Đọc `body.generation, revision, snapshot, sources, pausedSources` cùng `simulcast, demands` nếu có. Kiểm tra đúng phòng và kết nối. Đây là ảnh chụp đầy đủ theo người nhận, có thể nhảy revision mà không mất delta.
- `sources` gồm các map `VIDEO, AUDIO, SCREEN, SCREEN_AUDIO`. Mỗi map ánh xạ participantId của nguồn sang publication. Ví dụ `{"VIDEO":{"p_khoa":"pub_a"},"AUDIO":{},"SCREEN":{},"SCREEN_AUDIO":{}}`. Khi publication đổi, bỏ subscription cũ. Không dùng userId số làm source.
- Đặt SDP local rồi đợi hoàn thành thu thập ICE trước khi gửi offer hoặc answer như Web. Server xử lý SDP hoàn chỉnh, không dùng lệnh `ICE_CANDIDATE` riêng. Tên chung `PUBLISH, SUBSCRIBE, SDP_OFFER, SDP_ANSWER` trả `MEDIA_NOT_READY`. Dữ liệu âm thanh và video đi trên WebRTC.

## Phòng dùng SFU

Dùng K là `VIDEO`, `AUDIO`, `SCREEN` hoặc `SCREEN_AUDIO`. Ví dụ `VIDEO_PUBLISH` trả `VIDEO_REPLY`, `SCREEN_AUDIO_PUBLISH` trả `SCREEN_AUDIO_REPLY`. Ghép theo requestId vì nhiều thao tác cùng loại phản hồi.

| Lệnh | Nội dung body | Sau phản hồi |
|---|---|---|
| `K_PUBLISH` | `sdp` offer gửi, tối đa 110000 ký tự. `simulcast:true` chỉ khi thực sự phát nhiều lớp. SCREEN_AUDIO cần thêm `publication` của SCREEN. | Áp SDP answer, lưu transport trả về. Web dùng requestId nếu transport vắng. |
| `K_SUBSCRIBE` | `source, publication, sdp` offer nhận. Video có thể gửi `layer`. | Áp SDP answer cho PeerConnection nhận và gắn track. Ghi nhớ transport của thuê bao. |
| `K_UNSUBSCRIBE` | `transports` là mảng chuỗi ID, mỗi chuỗi 1–96 ký tự | Bỏ các đường nhận được chỉ định. Java chấp nhận tối đa 50 ID cho AUDIO, 12 với VIDEO trong SOCIAL, 6 với các trường hợp còn lại mỗi lệnh. |
| `K_STATE` | `{}` | Trạng thái riêng loại, gồm sources và pausedSources. SCREEN có thể trả publication của mình. |
| `K_STOP` | `{}` | Dừng phát loại đó và giải phóng thiết bị tương ứng. |
| `VIDEO_LAYER, SCREEN_LAYER` | `transport, layer` | Chọn lớp cho đường nhận. Web dùng `high` cho nguồn chính và `low` cho ô nhỏ. |
| `VIDEO_PAUSE, VIDEO_RESUME, AUDIO_PAUSE, AUDIO_RESUME` | `transport` của đường phát đang giữ | Nếu `MEDIA_REUSE_EXPIRED`, chỉ đàm phán mới nếu người dùng vẫn muốn phát. |

Khi đổi trang, ghim hoặc có chia sẻ, tính lại tập video cần nhận, bỏ đường nhận không còn hiển thị và giữ thoại. Layer chỉ có tác dụng khi nguồn và SFU hỗ trợ đúng lớp. Với màn hình, phát SCREEN trước SCREEN_AUDIO và dừng cả hai khi kết thúc chia sẻ. `PUBLISH_STOPPED` do host phải được ưu tiên hơn kết quả bất đồng bộ cũ. Đổi camera hoặc rời phòng trong lúc chờ SDP cần hủy hoặc bỏ qua phản hồi cũ, đóng PeerConnection thừa.

## Phòng PERSONAL

Phòng cá nhân dùng đàm phán trực tiếp. Gửi `K_PUBLISH {direct:true,sdp}`, nhận `direct:true, transport`. Đây là ID publication, chưa có answer. Người nhận thấy publication trong nguồn, gửi `K_SUBSCRIBE` và nhận SDP **offer** trong phản hồi trực tiếp. Tạo answer sau khi nhận đủ ICE, gửi `DIRECT_ANSWER {publication,sdp}`. Bên phát nhận push cùng tên và áp answer cho đúng publication. Các lệnh DIRECT trả `DIRECT_REPLY`.

Xử lý `DIRECT_RESET` khi cấu hình peer cũ không còn dùng được. `DIRECT_TURN` và `DIRECT_FAILED` chuyển tín hiệu sang bên kia. WebRTC chọn cặp ICE từ các ứng viên đã thu thập. Android báo `DIRECT_TURN` khi quan sát ứng viên relay được chọn. Sau `DIRECT_RESET`, ứng dụng đăng ký lại nguồn và cần người dùng chủ động bật thiết bị. Không coi việc gửi DIRECT_TURN là đã nối được relay.

## Đo và nghiệm thu

Lấy thống kê từ thiết bị theo từng luồng. Quy đổi RTT và jitter sang ms nếu SDK trả giây. Bitrate bps tính bằng `8 × Δbyte / Δgiây` khi hai mẫu cùng luồng, chưa reset và thời gian tăng. Cất riêng `availableBitrateBps`. Không thay số thiếu bằng 0. Lệnh `NETWORK_STATS` cũ chỉ nhận ACK có `dropped, retired`. Không xây bộ gửi thống kê định kỳ trên đường này.

Thử hai tài khoản ở MEETING rồi PERSONAL, lần lượt phát camera, thoại, màn hình, đổi nguồn và mất mạng ngắn. Kiểm tra track từ xa và việc thu hồi thiết bị sau khi rời. Android phát một lớp video. Quy trình [nghiệm thu](../MEDIA_TESTING.md) phân biệt kiểm thử cục bộ với cuộc gọi qua mạng thật.

Nguồn gồm `server/media/{IceServers,VideoCoordinator}.java`, `server/meeting/RoomService.java`, `server/signalingapi/MeetingHandler.java` và `web_client/lib/platform/platform_web.dart`.
