# Chat trong phòng

[Chỉ mục](README.md) · [WSS](signaling.md) · [Message, ChatSend và ChatAck](../../lib/model/message.dart)

Phải là thành viên của roomId hiện tại. Tất cả lệnh dùng WSS. Không có HTTP POST riêng cho chat.

| Gửi | Phản hồi | Ý nghĩa |
|---|---|---|
| [CHAT_SEND](examples/requests/ws-chat.json) | [CHAT_SENT](examples/responses/ws-chat.json) | `content, clientMessageId` → đọc `body` bằng ChatAck |
| Server push | [CHAT_MESSAGE](examples/responses/ws-message.json) | `body` là Message, có thể nhận trước ACK kể cả bên gửi |
| [CHAT_HISTORY](examples/requests/ws-history.json) | [CHAT_HISTORY_RESULT](examples/responses/ws-history.json) | `body.messages` theo thứ tự cũ đến mới, có thể thiếu clientMessageId |
| [CHAT_STATUS](examples/requests/ws-status.json) | [CHAT_STATUS_RESULT](examples/responses/ws-status.json) | Tối đa 8 ID/lần. Chỉ trả các ACK còn tìm thấy trong cùng phiên và phòng. |

## Gửi không trùng

1. Tạo `clientMessageId` khớp `[A-Za-z0-9_-]{1,64}`. Lưu tạm theo tài khoản và roomId, đặt trạng thái đang gửi. `requestId` dùng để ghép phản hồi của lần gọi, tách riêng với ID tin. Nếu thiếu clientMessageId, server dùng requestId.
2. Nếu nhận push của chính mình trước ACK, hợp nhất bằng userId và clientMessageId. Khi có ID server, chống trùng theo roomId và id, không dựa vào nội dung. Nếu ACK đến trước, đổi trạng thái ngay, ghép push sau.
3. Nếu timeout, giữ trạng thái chưa rõ rồi hỏi CHAT_STATUS trên đúng phiên. Danh sách rỗng không chứng minh server chưa nhận. Khi thử lại cùng tin, giữ clientMessageId và nội dung. Không tự phát lại sau đổi phiên hoặc mở lại phòng.
4. Server đối chiếu theo `sessionId + roomId + clientMessageId` và nội dung. Cùng khóa khác nội dung trả `REQUEST_ID_REUSED`. Biên nhận nằm trong bộ nhớ khoảng 10 phút với giới hạn 1024 mục trong store. Không bảo đảm gửi đúng một lần sau restart.

## Phân trang và giới hạn

- Tải trang đầu với `limit` mặc định 50, server chặn về 1–100. Trang cũ gửi `beforeId` là ID nhỏ nhất đã nhận. Cận này không bao gồm chính nó. Chèn đầu danh sách, giữ vị trí tin đang đọc, gộp push tới trong lúc tải.
- Kho tạm hiện giới hạn 500 tin/phòng. Không dùng lịch sử chat làm bằng chứng lưu vĩnh viễn. Dừng và xóa bản nháp gắn phiên cũ khi phòng kết thúc.
- Server đọc tối đa 4000 ký tự trước khi lọc, bỏ ký tự điều khiển trừ CR, LF, tab và trim. Nội dung cuối phải có ít nhất một ký tự và tuân theo `Limit.CHAT` của Admin (mặc định 2000). Bộ giới hạn mỗi kết nối có sức chứa 10, nạp theo `Limit.RATE` mặc định 5 tin/giây.
- Test cả ACK trước push, push trước ACK, timeout sau ghi, trùng nội dung với hai ID khác nhau, đổi phòng khi còn pending và đọc trang cũ khi có tin mới.

Nguồn gồm `server/signalingapi/{MeetingHandler,RoomChatStore}.java` và `common/admin/Limit.java`.
