# Tham gia, duyệt, điều khiển và rời cuộc họp

[Chỉ mục](README.md) · [Mã phòng](room.md) · [Phong bì WSS](signaling.md) · [Chat](chat.md) · [Media](media_webrtc.md)

## Tham gia và khôi phục

1. Sau khi tạo hoặc tìm phòng, lấy roomId dạng chuỗi từ room hoặc preview. Gửi [JOIN_ROOM](examples/requests/ws-join.json) với roomId ở đỉnh. Trong body có `joinCode, pin` kiểu chuỗi và hai boolean `mic, camera`. Nếu dùng lời mời, truyền cả `invitationId` như lúc tra cứu.
2. [ROOM_JOINED](examples/responses/ws-join.json) có `body.join`. Truyền đúng object này vào `RoomJoinReply.fromJson`. Lưu `selfParticipantId`, `room.roomId` và `room.collaborationRoom.id`. Đăng ký media, lịch sử chat, tệp và tương tác sau khi được nhận. Mic/camera yêu cầu chưa chứng minh luồng đang phát.
3. Khi mất mạng tạm thời, server giữ chỗ theo `Limit.GRACE` từ lúc ghi nhận ngắt. Mặc định là 120 giây, Admin có thể đặt từ 10 đến 120 giây. Sau khi xác thực lại WSS, gửi [RESUME_ROOM](examples/requests/ws-resume.json) với roomId cũ và `body.participantId` của mình. Kiểm tra [ROOM_RESUMED.body.join](examples/responses/ws-resume.json) khớp. Lấy lại các snapshot, tạo lại đường media khi cần và tôn trọng lựa chọn riêng tư của người dùng. Không gửi LEAVE vì lỗi mạng.
4. Nếu bị thu hồi phiên, phòng đã đóng hoặc `RECONNECT_EXPIRED`, giải phóng thiết bị, ngừng gửi tệp và trở về sảnh hoặc đăng nhập. Reconnect không bảo đảm khi server đã khởi động lại.

## Chờ duyệt

| Người tham gia | Chủ phòng |
|---|---|
| Khi `ERROR.body.code = APPROVAL_PENDING`, giữ socket và roomId, chuyển sang chờ. | Bật duyệt với [ROOM_SETTINGS](examples/requests/http-approval.json). Host gửi [GET_ADMISSION_VIEW](examples/requests/ws-admission.json) và đọc [ADMISSION_VIEW.body.admission](examples/responses/ws-admission.json). |
| Thời hạn chờ thông thường 5 phút, khác thời gian nối lại. Không gửi JOIN lặp. Có thể hủy bằng `LEAVE_ROOM`. | Lắng nghe `ADMISSION_CHANGED.body.admission`. Lấy `state.waiting[].userId`, dùng `version` riêng để tránh ghi đè dữ liệu mới. |
| Khi nhận `ADMISSION_DECISION {decisionId, approved}`, gửi `ADMISSION_ACK {decisionId}`. Hỏi `ADMISSION_STATUS {}` để chốt kết quả. Nếu nghi mất push, hỏi trạng thái trước khi tạo lại yêu cầu. | Gửi [ROOM_PENDING_APPROVE](examples/requests/http-approve.json) hoặc `ROOM_PENDING_REJECT`. Sau phản hồi kiểm tra `success`. Chỉ coi người dùng đã vào khi có cập nhật phòng. |
| Thành công nhận `ROOM_JOINED.body.join`. Với `ADMISSION_REJECTED / ADMISSION_EXPIRED` dừng chờ. | Nếu thiếu sự kiện lấy lại GET_ADMISSION_VIEW. Quyết định có thời hạn xử lý ngắn, ACK ngay. |

Phòng khóa có thể trả `ROOM_LOCKED` trước khi xếp hàng. Mở khóa trước khi duyệt. Hàng chờ tối đa 20 tài khoản. Tắt duyệt khi phòng mở có thể tự chấp nhận các yêu cầu chưa bị từ chối. Lời mời hợp lệ gắn với đúng người và phòng có thể bỏ qua hàng chờ, vẫn chịu khóa phòng.

## HTTPS điều khiển

Gửi `POST /api/v1/room-control` kèm Bearer. Các trường chung gồm `action`, `roomId` **số**, `ticket` = selfParticipantId và tùy chọn `omitMembers` để giảm dữ liệu trả về. Đọc [RoomResponse](examples/responses/http-control.json) trực tiếp. Khi dùng omitMembers, đừng dùng danh sách rỗng trong ACK để xóa toàn bộ danh sách đang hiển thị.

| action | Trường bổ sung và quyền |
|---|---|
| `ROOM_POLL` | Trạng thái hiện tại. Ưu tiên sự kiện WSS trong lúc họp. |
| `ROOM_MEDIA` | `microphone?, camera?` theo lựa chọn bản thân. Không khởi tạo RTP. |
| `ROOM_SETTINGS` | Host gửi `approval?`, `locked?`. Chỉ gửi trường muốn đổi. |
| `ROOM_PENDING_APPROVE, ROOM_PENDING_REJECT` | Host gửi `target` là userId số của người chờ. |
| `ROOM_KICK, ROOM_MIC_OFF, ROOM_CAMERA_OFF, ROOM_TRANSFER` | Host gửi `target` là userId số của thành viên. |
| `ROOM_CLOSE` | Host đóng phòng. Với giao diện rời phòng nên dùng LEAVE_ROOM để diễn đạt lựa chọn một lần. |

## WSS trong phòng

Với lệnh thay đổi hỗ trợ `sinceRevision`, gửi revision gần nhất trong body. `ROOM_SNAPSHOT` có thể trả `room` đầy đủ, `delta` một bước hoặc chỉ `revision` nếu không đổi. `GET_ROOM {}` luôn lấy `body.room`.

| Lệnh | Body | Kết quả |
|---|---|---|
| `SET_LOCKED` | `locked` | `ROOM_SNAPSHOT` |
| `TRANSFER_HOST` | `targetParticipantId` | `ROOM_SNAPSHOT`, host cũ vẫn trong phòng |
| `KICK` | `targetParticipantId` | `PARTICIPANT_KICKED` với ok và cập nhật phòng |
| `STOP_PUBLISH` | `targetParticipantId, kind` thuộc AUDIO, VIDEO hoặc SCREEN | `ROOM_SNAPSHOT`, thiết bị đích xử lý `PUBLISH_STOPPED` |
| `SET_STICKERS` | `targetParticipantId, allowed` | `ROOM_SNAPSHOT` |
| `SET_MEDIA_STATE` | Gửi đủ `mic, camera, share` vì thiếu mặc định false | `ROOM_SNAPSHOT` |

Theo dõi `PARTICIPANT_JOINED, PARTICIPANT_LEFT, PARTICIPANT_STATE, ROOM_STATE`. Áp dụng `body.delta` khi revision đúng bằng hiện tại + 1, bỏ bản cũ. `member, userId` cập nhật danh tính, `removed` chỉ người rời, `host, locked` cập nhật phòng. Nếu thiếu revision hoặc không đối chiếu được hai danh sách thành viên, gọi GET_ROOM.

## Rời phòng

Thành viên gửi `LEAVE_ROOM {}`. Host chọn `{ "closeRoom":false, "successorParticipantId":"p_next" }` với người khác đang kết nối hoặc [đóng cho mọi người](examples/requests/ws-leave.json). Chủ phòng duy nhất có thể gửi lệnh không có lựa chọn để đóng. Đọc [ROOM_LEFT](examples/responses/ws-leave.json). Push `ROOM_CLOSED` hoặc `ROOM_LEFT` cũng phải kết thúc UI nếu đúng phòng, kể cả không có requestId. Dọn subscription một lần và trở lại sảnh.

Nguồn gồm `server/meeting/RoomService.java`, `server/signalingapi/MeetingHandler.java` và `web_client/lib/state/app_controller.dart`.
