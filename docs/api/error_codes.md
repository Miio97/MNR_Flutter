# Cách đọc lỗi và quyết định thử lại

[Chỉ mục](README.md) · [HTTPS](openapi.yaml) · [WSS](signaling.md) · [Tệp](file_transfer.md)

## Xác định lớp lỗi

| Nhận được | Nơi đọc | Hành động |
|---|---|---|
| Không có phản hồi, mất socket, timeout | Trạng thái kết nối, thao tác và requestId | Dữ liệu ghi có thể đã được xử lý. Giữ trạng thái chưa xác nhận. |
| HTTP 4xx hoặc 5xx | Thường là `{success:false,code,message}`, [ví dụ 401](examples/responses/http-invalidSession.json) | Xét cả status và code. Có thể không có JSON nếu lỗi proxy hoặc TLS. |
| HTTP 200 JSON | Với auth, avatar, room-control và danh sách phòng kiểm tra `success`. Các endpoint khác có thể không có trường này. | [Ví dụ sai mật khẩu](examples/responses/http-wrongPassword.json) vẫn là 200. |
| WebSocket `type: ERROR` | [body.code](examples/responses/ws-error.json) và requestId | Ghép về đúng thao tác. Tên một sự kiện cũng có thể là mã lỗi, chẳng hạn GAME_CHANGED. |
| HTTP 200 MMRF | Khung 14 `ERROR` hoặc thiếu khung cuối | Không đổi UI sang hoàn tất. Nếu là upload thì tra trạng thái UUID. |

## HTTPS và giới hạn

| HTTP | Mã thường gặp | Cách xử lý |
|---|---|---|
| 400 | `INVALID_REQUEST, QUERY_NOT_SUPPORTED, JSON_DEPTH, INVALID_REQUEST_ID` | Kiểm tra lại kiểu trường, tên action, ID và query. Lỗi RoomException cũng có thể dùng HTTP 400. |
| 401 | `AUTH_REQUIRED, SESSION_INVALID` | Kiểm tra Bearer hoặc khôi phục phiên hợp lệ. |
| 403 | `ORIGIN_DENIED` | Kiểm tra origin và cấu hình máy thử nghiệm. |
| 404 | `NOT_FOUND` | Kiểm tra URL và method. Route lạ có thể bị chặn xác thực trước khi trả 404. |
| 413, 415 | `REQUEST_TOO_LARGE, JSON_REQUIRED, TRANSFER_CONTENT_TYPE` | Kiểm tra byte và định dạng body. Không gắn charset vào MMRF. |
| 429 | `RATE_LIMIT, PIN_RATE_LIMIT` | Dừng lặp, chờ cửa sổ tiếp. Không đổi danh tính để gửi tiếp. |
| 500, 503 | `SERVER_ERROR, DATABASE_UNAVAILABLE, SERVER_BUSY, FILES_DISABLED` | Thông báo tạm lỗi, thử lại có giới hạn với truy vấn đọc. Nếu tệp bị tắt, kiểm tra cờ và ẩn thao tác liên quan. |

Trong middleware HTTPS, `/auth` có cửa sổ 30 yêu cầu/phút/IP, nhóm còn lại qua bộ đếm API là 180/phút/IP. Health và config chạy trước bộ đếm này. POST rooms còn áp dụng 5 lần/phút theo phiên. ApiServer có 32 suất xử lý đồng thời dùng chung, hạn xử lý 180 giây. Đây không phải thời gian người dùng luôn phải đợi hay số người dùng tối đa. WSS có giới hạn riêng trong [signaling.md](signaling.md).

## Mã nghiệp vụ thường gặp

| Mã | Phản ứng phía Mobile |
|---|---|
| `VALIDATION_ERROR, USERNAME_TAKEN, EMAIL_TAKEN, INVALID_CREDENTIALS` | Đưa lỗi về form, giữ dữ liệu hợp lệ, không lưu mật khẩu vào log. |
| `OTP_REQUIRED` | Có thể đi với success=true. Chuyển sang bước OTP cho đúng mục đích. |
| `OTP_COOLDOWN, OTP_INVALID, OTP_EXPIRED, OTP_LOCKED, MAIL_UNAVAILABLE` | Chờ, cho nhập lại hoặc xin mã mới theo [quy tắc OTP](authentication.md). |
| `SESSION_EXPIRED, SESSION_INVALID` | Kết thúc phiên không hợp lệ. Lỗi mạng hoặc database không mặc nhiên là thu hồi phiên. |
| `AVATAR_TOO_LARGE, INVALID_AVATAR` | Chọn lại ảnh. Kiểm tra dung lượng, kích thước và loại. |
| `FRAME_LIMIT, STALE_CONNECTION, ALREADY_AUTHENTICATED, UNKNOWN_OPERATION` | Kiểm tra khung, WELCOME mới nhất và phiên bản client. Có thể phải tạo socket mới. |
| `MAINTENANCE, SERVER_CAPACITY, SERVER_CONTROL_NOT_READY` | Dừng tạo yêu cầu mới liên tục. Hiển thị trạng thái hệ thống. |
| `ROOM_NOT_FOUND, ROOM_NOT_STARTED, ROOM_NOT_ACTIVE, ROOM_ALREADY_ACTIVE` | Tải lại sảnh và kiểm tra đúng hành động mở hoặc tham gia. |
| `INVALID_ROOM, INVALID_PIN, WRONG_PIN, ROOM_LOCKED, ROOM_FULL, ROOM_TAB_LIMIT` | Báo nhập lại hoặc chờ phòng khả dụng. Bản hiện tại giới hạn 5 tab phòng. |
| `ROOM_CLEANING, ROOM_CLEANUP_OWNER_REQUIRED` | Đợi trạng thái cleaning thay đổi. Trường hợp owner cần kiểm tra phía server. |
| `APPROVAL_PENDING, ADMISSION_REJECTED, ADMISSION_EXPIRED, QUEUE_FULL` | Duy trì giao diện chờ chỉ khi pending. Các trạng thái còn lại kết thúc lượt chờ. |
| `HOST_REQUIRED, HOST_DECISION_REQUIRED, PARTICIPANT_NOT_FOUND` | Làm mới quyền, yêu cầu chọn người kế nhiệm hoặc đóng phòng khi cần. |
| `RECONNECT_EXPIRED, NOT_IN_ROOM, NOT_A_MEMBER, STALE_ROOM` | Dừng lệnh của phiên cũ. Lấy lại phòng và tham gia lại nếu còn quyền. |
| `REQUEST_ID_REUSED, REQUEST_ALREADY_ENDED` | Kiểm tra ý định và ID. Không tự đổi khóa để lặp thao tác chưa rõ kết quả. |
| `CHAT_BUSY, RATE_LIMIT` | Giữ nháp có giới hạn. Khi mất ACK kiểm tra CHAT_STATUS. |
| `FILE_VERSION_GAP, TRANSFER_BUSY, INVALID_OFFSET, PREFIX_MISMATCH, CHECKSUM_MISMATCH, VERSION_MISMATCH` | Đối chiếu danh mục, offset, UUID và dữ liệu tạm trước khi tiếp tục. |
| `MEDIA_NOT_READY, MEDIA_CLOSED, MEDIA_REUSE_EXPIRED, SOURCE_UNAVAILABLE, SHARE_IN_USE` | Bỏ đường media lỗi, kiểm tra snapshot và ý định bật trước khi tạo lại. |
| `WB_FORBIDDEN, WHITEBOARD_FULL, RECORDING_FORBIDDEN, RECORDING_NOT_STARTED` | Giới hạn thao tác theo quyền, đồng bộ lại trạng thái. |

Mã chi tiết theo chức năng nằm tại [lịch](schedule.md), [hiệu ứng](effect.md), [game](game.md) và [lời mời](notification.md). Nếu gặp mã mới, hiển thị thông báo chung và ghi mã đã lọc. Không dùng nguyên văn thông báo nội bộ để ra quyết định.

## Những yêu cầu không tự gửi lại

- Tạo phòng có khóa cũ mới đối chiếu được. Kiểm tra sảnh trước khi tạo lại. Đổi roomId là đổi cuộc họp.
- Tin nhắn cần CHAT_STATUS cùng phòng, phiên và clientMessageId. Upload cần TRANSFER_STATUS cùng UUID.
- Lệnh duyệt, chuyển host, đổi mật khẩu, gửi OTP, ghi tài liệu và xóa cần đọc lại trạng thái hoặc để người dùng quyết định khi không biết server đã hoàn thành chưa.
- Với truy vấn đọc, có thể chờ tăng dần và giới hạn số lần thử. Hủy khi rời màn hình hoặc đổi tài khoản. Đây là khuyến nghị cho client, không phải cam kết server tự thử lại.

Nguồn gồm `server/api/{ApiServer,ApiRouter}.java`, `server/api/middleware/RateLimiter.java`, `server/signalingapi/SignalingServer.java` và các service được nêu ở từng trang.
