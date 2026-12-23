# Sảnh, tạo, tra cứu và mở lại phòng

[Chỉ mục](README.md) · [Vào họp và duyệt](meeting.md) · [WSS](signaling.md) · [Model phòng](../../lib/model/room.dart)

## Bốn mã cần tách trong controller

| Giá trị | Kiểu | Dùng ở đâu |
|---|---|---|
| `RoomInfo.id` hay `room.collaborationRoom.id` | số nguyên, ví dụ 71 | HTTPS room-control, metadata tệp, sảnh |
| `joinCode` hay `RoomInfo.code` | chuỗi `MMR-…` | Mã mời, tra cứu, mở lại |
| `roomId` của RoomSnapshot hoặc RoomPreview | chuỗi opaque, ví dụ `r_demo` | Đỉnh phong bì WSS và `roomIdentity` của upload |
| `selfParticipantId` của RoomJoinReply | chuỗi, ví dụ `p_demo` | `ticket` trên HTTPS, khôi phục lần tham gia |

Hai lần mở cùng một phòng có thể dùng chung mã mời và ID số. Luôn thay roomId theo kết quả mới. Bỏ hàng đợi gửi tin, yêu cầu cũ và cache nội dung của phiên đã đóng.

## HTTPS

Gửi Bearer của phiên. Với POST gửi JSON và kiểm tra object bao ngoài trước khi chuyển dữ liệu cho model.

| Lệnh | Dữ liệu gửi | Kết quả |
|---|---|---|
| `GET /api/v1/rooms` | Không query | [AuthResponse có rooms, hasMoreRooms](examples/responses/http-list.json). Đây là trang đầu, không tự thêm `?offset`. |
| `POST /api/v1/rooms` tạo | [CreateRoomRequest](examples/requests/http-create.json) và `Idempotency-Key` | [room](examples/responses/http-create.json) → `Room.fromJson(result['room'])` |
| `POST /api/v1/rooms` tìm | [LOOKUP_ROOM](examples/requests/http-lookup.json), kèm `invitationId` nếu có | [preview](examples/responses/http-lookup.json) → `RoomPreview.fromJson(result['preview'])` |

- Luôn đặt action. Nếu thiếu, server chọn `CREATE_ROOM`. Tên sau khi trim dài 1–100. PIN là chuỗi rỗng hoặc 4–6 chữ số. Khi tra cứu và JOIN, gửi `pin: ""` nếu không dùng PIN. Để nguyên số 0 ở đầu. Dùng joinCode do server trả thay vì tự tạo mã.
- `Idempotency-Key` dài 16–64 ký tự trong `[A-Za-z0-9_-]`. Tạo một lần cho một ý định và giữ nguyên cùng nội dung khi kết quả chưa rõ. Nếu bỏ header, server chọn UUID và client không biết khóa đó.
- `roomType` chuẩn gồm `MEETING, PERSONAL, SOCIAL, CLASSROOM, WEBINAR`. Phòng cá nhân giới hạn 2, trường capacity nhận 0 hoặc 2. Với loại khác, bản server này không lấy capacity do client gửi làm hạn mức. Không hiển thị 0 như phòng hết chỗ. Vẫn phải xử lý từ chối do tài nguyên server.
- Hai action dùng chung giới hạn 5 lần/phút theo phiên. Không tự động tra cứu lại sau khi tạo đã có roomId.
- Phòng vừa tạo có thể ở `READY`. Thành công tạo hoặc tra cứu chưa đồng nghĩa đã vào phòng. Chuyển sang [JOIN_ROOM](meeting.md).

## Sảnh theo thời gian thực

Sau xác thực WSS, gửi `ROOM_CATALOG_WATCH` với `{ "watchId":"lobby_1", "limit":20, "recent":true }`. Có thể thêm `roomIds` gồm tối đa 100 ID số cần quan tâm. `watchId` có thể bỏ, khi đó server dùng requestId. Server chặn limit về 3–200, có xét số ID quan tâm.

1. Nhận `ROOM_CATALOG_SNAPSHOT` rồi `ROOM_CATALOG_CHANGED`. Cả hai chuyển trực tiếp `body` cho `RoomCatalog.fromJson`. Snapshot thay trang hiện tại.
2. Chỉ áp dụng thay đổi đúng `watchId`, revision nối tiếp. Gộp `rooms` theo ID. `removed` là các ID không còn được xem. `evicted` chỉ ra khỏi trang. Thay tập `cleaning` bằng danh sách mới. Nếu thiếu revision, đăng ký lại với watchId mới.
3. Tắt nút mở lại khi ID nằm trong `cleaning`. Dù UI đã bật, server vẫn kiểm tra quyền và trạng thái. Khi rời sảnh gửi `ROOM_CATALOG_UNWATCH` với `{}` → `ROOM_CATALOG_UNWATCHED`. Khi kết nối lại cần WATCH mới.
4. Mở lại bằng WSS `REOPEN_ROOM` với `{ "joinCode":"MMR-ABCDEFGHJKLMNPQR" }` → `ROOM_REOPENED.body.room`. Gọi JOIN với danh tính phòng vừa nhận. Lịch chưa mở dùng [SCHEDULE_OPEN](schedule.md).

WSS cũng hỗ trợ `CREATE_ROOM → ROOM_CREATED.body.room` và `LOOKUP_ROOM → ROOM_PREVIEW.body.preview`. Dùng cùng trường nghiệp vụ như HTTPS, bỏ action và đặt requestId ở phong bì. Không gọi cả hai kênh cho một lần bấm.

Nguồn Java gồm `server/api/controllers/RoomController.java`, `server/meeting/{RoomCatalog,RoomService,RoomRepository}.java` và `server/signalingapi/MeetingHandler.java`.
