# Lịch hẹn

[Chỉ mục](README.md) · [Schedule và ScheduleBoard](../../lib/model/schedule.dart) · [WSS](signaling.md)

Gửi trên WSS đã xác thực. Trước khi vào phòng, dùng joinCode trong body cho thao tác trên lịch. Không có endpoint HTTPS `/schedules` trong ApiRouter hiện tại.

| type | Body | Phản hồi |
|---|---|---|
| [SCHEDULE_VIEW](examples/requests/ws-schedule.json) | `date` tùy chọn, dạng yyyy-MM-dd | [SCHEDULE_VIEW](examples/responses/ws-schedule.json), đưa body vào `ScheduleBoard.fromJson` |
| `SCHEDULE_BOOK` | `title, startsAt, requirePin, roomType` | `SCHEDULE_BOOKED.body.meeting` |
| `SCHEDULE_EDIT` | `joinCode, title, startsAt` và tùy chọn `roomType` | `SCHEDULE_EDITED` |
| `SCHEDULE_CANCEL` | `joinCode` | `SCHEDULE_CANCELLED` |
| `SCHEDULE_OPEN` | `joinCode` và `pin` nếu có | `SCHEDULE_OPENED.body.room`, sau đó [JOIN_ROOM](meeting.md) |
| `VIEW_ROOM_PIN` | `joinCode` | `ROOM_PIN.body.pin`, chuỗi rỗng nếu không đặt |
| `RESET_SCHEDULE_PIN` | `joinCode` | `SCHEDULE_PIN_RESET`, chỉ cho lịch đủ điều kiện. Có thể gặp `PIN_ALREADY_SET`. |

## Quy tắc thời gian và quyền

- `date, earliestDate` là ngày lịch Việt Nam (Asia/Ho_Chi_Minh). `slots[]` và `startsAt` dùng mốc ISO 8601 UTC có Z. Ví dụ `2026-05-05T17:15:00Z` thuộc ngày 06/05 lúc 00 giờ 15 tại Việt Nam. Dữ liệu mẫu dùng kiểm thử parser, khi đặt thật phải lấy slot còn hợp lệ.
- Server chia mốc 15 phút, cách thời điểm đặt tối thiểu 15 phút. Ngày sớm hơn giới hạn có thể được đổi thành earliestDate. Hiển thị ngày trả về. Dùng slots để chọn giờ, lọc meetings theo ngày khi cần.
- Tên lịch sau trim dài 1–100. Người tạo cần email đã xác minh. Gửi requestId 16–64 ký tự. Nếu cần PIN đặt `requirePin:true` để server sinh PIN. Không gửi PIN tùy ý với kỳ vọng server lưu giá trị đó.
- `meeting` có `joinCode, title, startsAt, reserved, hasPin, roomType`. Sửa hoặc hủy khi vẫn reserved, chưa đến giờ và thuộc người tạo. Tải lại bảng sau thay đổi. Không tự mở lịch của người khác.
- Cửa sổ mở lần đầu là `startsAt ≤ now < startsAt + openWindowMinutes`. Admin điều chỉnh được thời lượng. Dùng số trong phản hồi. Đây là hạn bắt đầu, không phải giờ kết thúc cuộc họp. Khi hết hạn mở, không tự gọi LEAVE trên một phòng đang họp.
- Xử lý `SCHEDULE_EMAIL_REQUIRED, SCHEDULE_SLOT_UNAVAILABLE, SCHEDULE_TIME_CONFLICT, SCHEDULE_TOO_EARLY, SCHEDULE_EXPIRED, SCHEDULE_ALREADY_OPENED, WRONG_PIN`. Với `SCHEDULE_SCHEMA_REQUIRED` báo nhóm vận hành thay vì thử liên tục.

Kiểm thử mốc giao ngày Việt Nam, trước giờ mở, đúng thời điểm hết cửa sổ, hai lần đặt cùng slot và lịch đã mở. Nguồn gồm `server/meeting/{ScheduleTimes,RoomService,RoomRepository}.java` và `common/meeting/ScheduledMeeting.java`.
