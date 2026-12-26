# WebSocket bảo mật và phong bì lệnh v1

[Chỉ mục](README.md) · [Lỗi](error_codes.md) · [signaling_client.dart](../../lib/api/signaling_client.dart)

## Mở kết nối

1. Dùng `GET /api/v1/config` để lấy [signalingUrl](examples/responses/http-config.json). Kiểm tra đây là địa chỉ máy thử nghiệm tin cậy mà điện thoại truy cập được. Đường dẫn chính xác là `/signaling`, trên AWS là `wss://minimeetingroom.duckdns.org/signaling` qua cổng 443. Giữ kiểm tra chứng chỉ TLS.
2. Khi bắt tay, gửi header `Origin` khớp hoàn toàn một origin trong `web.origins`. Giá trị gồm giao thức HTTP(S), host và cổng nếu có, không có dấu / cuối. Với Flutter native cần cấu hình header này. Java kiểm tra cả khi kết nối từ thiết bị thật. Không truyền token qua query.
3. Đợi [SERVER_WELCOME](examples/responses/ws-welcome.json). Lưu `serverEpoch, connectionId, generation` ở đỉnh và `body.maxFrameBytes, protocolVersion, rtcFiles, serverFiles, fileBackup, effectCatalog`. Mẫu rút gọn danh mục hiệu ứng.
4. Gửi [AUTHENTICATE](examples/requests/ws-authenticate.json) với token hiện hành trong body. [AUTHENTICATED](examples/responses/ws-authenticate.json) trả `expiresAt, selfDisplayName`. Chỉ đăng ký watch sau bước này. Mỗi socket chỉ xác thực một lần.
5. Tham chiếu Flutter Web gửi `HEARTBEAT` với `{}` mỗi 7 giây, chờ `HEARTBEAT_ACK`. Đây là nhịp của client. Heartbeat được xử lý trước kiểm tra đăng nhập, nên ACK này không xác nhận phiên. Hủy timer khi đóng socket.

## Cấu trúc bản tin

Một WebSocket text message chứa một object JSON UTF-8. Không thêm tiền tố độ dài 4 byte của client TCP desktop, không gửi binary frame. Chỉ dùng các khóa sau.

| Khóa | Quy tắc |
|---|---|
| `version, type` | Số 1 và tên lệnh viết hoa khớp `[A-Z_][A-Z0-9_]{1,47}` |
| `requestId` | Mỗi yêu cầu có ID riêng. Dùng UUID dạng chuỗi cho tương thích lệnh tạo, đặt lịch, vào và rời phòng. Phản hồi lặp lại ID. Push thường không có trường này. |
| `serverEpoch, connectionId, generation` | Chép nguyên hai chuỗi và một số nguyên từ WELCOME mới nhất. Không tự tăng generation server. |
| `roomId` | Chuỗi opaque của lần mở phòng. Bỏ khi lệnh không gắn phòng. |
| `participantId, revision` | Tùy chọn ở đỉnh. Không thay cho `body.targetParticipantId`, `body.participantId` hay `body.sinceRevision` mà từng lệnh yêu cầu. |
| `body` | Bắt buộc là object, dùng `{}` khi không có dữ liệu. |

ID ở đỉnh chỉ dùng chữ Latin, chữ số, gạch dưới và gạch ngang, dài 1–96. Nhiều nghiệp vụ dùng giới hạn chặt hơn, chọn requestId 16–64. JSON tối đa 32 cấp. Giới hạn khung mặc định 131072 byte, lấy số thật từ WELCOME. `body.maxFrameBytes` khi AUTHENTICATE nếu có phải là số nguyên 16384–1048576, đầu ra server bị chặn bởi mức thấp hơn giữa cấu hình và khả năng client.

## Ghép phản hồi và phục hồi

- Duy trì một listener cho mỗi kết nối. Đưa completer vào bảng theo requestId trước khi gửi. Hủy khỏi bảng khi có kết quả, timeout hoặc ngắt kết nối. Giới hạn tối đa 16 lệnh đang xử lý mỗi kết nối phía server, tốc độ mặc định 50 yêu cầu/giây kể cả heartbeat, có thể cấu hình.
- Bỏ gói của socket cũ hoặc sai bộ ba định danh. Nếu requestId khớp, kiểm tra type mong đợi hoặc `ERROR.body.code`. [Ví dụ lỗi](examples/responses/ws-error.json) vẫn ghép được dù không có roomId. Phản hồi muộn không biến thành push. Những sự kiện phòng phải khớp roomId hiện hành.
- Trên reconnect, đóng timer, đánh dấu thao tác chưa rõ kết quả, lấy WELCOME mới và AUTHENTICATE lại. Tại sảnh đăng ký [WATCH](examples/requests/ws-watch.json) mới. Trong cuộc họp dùng [RESUME_ROOM](meeting.md). Không phát lại hàng loạt lệnh ghi.
- Mỗi luồng có bộ đếm riêng. Room dùng revision, danh sách chờ dùng version, sảnh dùng watchId và revision, tệp dùng version. Nếu hụt sự kiện, tải snapshot đúng luồng.
- Không ghi raw frame vào log vì body có thể chứa token, PIN, SDP hay thông tin người dùng. Log loại lệnh, mã lỗi và thời lượng đã đủ cho bước tích hợp.

Nguồn gồm `common/signaling/{SignalMessage,SignalWire}.java`, `server/api/websocket/WebSignalServer.java`, `server/signalingapi/SignalingServer.java` và `web_client/lib/signaling/signaling_client.dart`.
