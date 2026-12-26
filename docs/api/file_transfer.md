# Truyền tệp và danh sách tệp

[Chỉ mục](README.md) · [Model](../../lib/model/meeting_file.dart) · [HTTPS](openapi.yaml) · [WSS](signaling.md)

Web hỗ trợ hai đường truyền. Đọc `rtcFiles` trong WELCOME để biết khả năng gửi trực tiếp. Để lưu bản sao, kiểm tra `serverFiles`, `fileBackup` và hạn mức `maxWebStoredFileBytes` từ config. Dùng `transport` của từng tệp để chọn đường tải. Cần giữ đúng kho và phiên khi tiếp tục lượt truyền.

## Danh mục qua WSS

Sau khi vào phòng, gửi [FILES_WATCH](examples/requests/ws-files.json). [FILES_SNAPSHOT](examples/responses/ws-files.json) trả `files, version, next, more`, mỗi trang tối đa 6 mục. Nếu còn trang, gửi `{ "offset":next, "version":version }`. Với `FILE_VERSION_GAP` bắt đầu lại từ 0.

- Lập chỉ mục theo cặp `transport:id`. `server:44` và `rtc:44` là hai mục riêng. Trong [FILES_DELTA](examples/responses/ws-fileDelta.json) chỉ áp dụng `added` và `removed` nếu `baseVersion` trùng version cục bộ, rồi gán version mới. `FILES_RESYNC` yêu cầu tải lại.
- Metadata gồm `id, roomId, userId, senderName, originalName, mimeType, sizeBytes, checksum, createdAt`. Danh mục WSS bổ sung transport. Không ghép originalName trực tiếp thành đường dẫn. Dùng tên an toàn, tránh ghi đè bản tải cá nhân.

## MMRF v1 qua HTTPS

`POST /api/v1/transfers` với Bearer phiên và đúng `Content-Type: application/vnd.minimeeting.transfer`, không kèm charset. Body là chuỗi khung byte liên tục. Server gắn token lấy từ header HTTP vào khung đầu. Không tự gắn token vào tệp hay metadata.

| Offset | Số byte | Giá trị big endian |
|---:|---:|---|
| 0 | 4 | `0x4D4D5246`, chữ MMRF |
| 4 | 2 | version unsigned 1 |
| 6 | 2 | type unsigned, mã trong bảng dưới |
| 8 | 4 | H, độ dài header, int32 2–16384 |
| 12 | 4 | P, độ dài payload, int32 0–262144 |
| 16 | 16 | UUID nhị phân, 8 byte cao rồi 8 byte thấp |
| 32 | H | object JSON UTF-8, sâu tối đa 16, rỗng dùng `{}` |
| 32 + H | P | byte nhị phân chỉ hợp lệ trên type 3 hoặc 8 |

Đọc đủ 32 byte, kiểm tra H và P trước cấp phát rồi đọc chính xác H+P byte. Một lần đọc HTTP có thể chứa một phần hoặc nhiều khung. Tính H bằng byte UTF-8, đặc biệt với tên tệp tiếng Việt. So khớp UUID trên mọi khung. [Mẫu hex FILE_LIST](examples/requests/mmrf-list.hex) có UUID `12345678-1234-4234-8234-123456789abc` và header `{"roomId":71,"afterId":0}`. Giải mã hex thành byte trước khi dùng.

| Mã | Type | Header và hướng |
|---:|---|---|
| 1 | UPLOAD_INIT | Client gửi `roomId` số, `roomIdentity` chuỗi, `originalName, mimeType, sizeBytes, checksum` |
| 2 | UPLOAD_ACCEPT | Server trả `offset, chunkSize` |
| 3 | UPLOAD_CHUNK | Client gửi `offset` và payload không rỗng |
| 4 | UPLOAD_COMPLETE | Client kết thúc với `{}`. Server xác nhận bằng metadata của tệp |
| 6 | DOWNLOAD_REQUEST | Client gửi `fileId, offset, checksum` và `prefixChecksum` nếu offset > 0 |
| 7 | DOWNLOAD_ACCEPT | Server trả `file, offset, chunkSize` |
| 8 | DOWNLOAD_CHUNK | Server trả `offset` và byte tệp |
| 9 | DOWNLOAD_COMPLETE | Server trả metadata cuối |
| 11 | FILE_AVAILABLE | Phản hồi danh sách `files` từ type 19 |
| 12 | TRANSFER_CANCEL | Dùng UUID upload, header `{}` |
| 13 | TRANSFER_STATUS | Hỏi trạng thái upload với `{}`. Kết quả `status, offset` hoặc type 4 nếu đã hoàn tất |
| 14 | ERROR | `code` và tùy chọn `message`, kể cả khi HTTP là 200 |
| 19 | FILE_LIST | Client gửi `roomId, afterId` dạng số. Bắt đầu bằng 0 |

Đầu một POST chỉ được dùng 1, 6, 12, 13 hoặc 19. Các mã khác có thể tồn tại trong enum dùng chung với Desktop. Không gửi mã quản lý phòng lên đường dẫn này.

## Upload và tiếp tục

1. Đọc theo luồng để tính SHA-256 toàn tệp dưới dạng 64 ký tự hex thường. Tạo UUID cho lượt truyền, gắn với tài khoản, roomId opaque, ID số, tên và checksum. Tên tối đa 255 ký tự, MIME tối đa 100. Luôn gửi `roomIdentity` từ phòng hiện hành.
2. Với lượt mới, gửi cùng một POST gồm `1 → 3… → 4`, offset tính bằng byte từ 0. Web dùng khối 65536 byte, bằng cấu hình mặc định. Không vượt `chunkSize` thực tế. Đọc `GET /api/v1/config` trước khi chọn cách gửi. Trên AWS, `maxWebFileBytes` đang là 536870912 (512 MiB), nhưng `maxWebStoredFileBytes=0` nghĩa là không gửi bản sao lên máy chủ. Dù `serverFiles=true` và `webUploadBatches=true`, cần kiểm tra hạn mức lưu riêng. Đây là hợp đồng của Backend, phần truyền tệp trong `lib/api/file_api.dart` trên Mobile chưa triển khai.
3. Một số HTTP client chỉ đọc được phản hồi sau khi gửi hết body. Không đợi đọc type 2 giữa chừng nếu thư viện hoạt động như vậy. Với lượt tiếp tục, hỏi type 13 bằng POST riêng trước. Nếu `PAUSED`, bắt đầu từ offset server trả trong lượt POST mới cùng UUID và metadata. Nếu nhận type 4, dừng gửi. Nếu chunkSize server khác mặc định, thống nhất cấu hình với nhóm backend trước tích hợp.
4. Phản hồi thông thường là `2 → 4` hoặc `14`. Ưu tiên kiểm tra khung cuối. Hủy upload dở bằng type 12, có thể nhận `CANCELLED` hoặc `TRANSFER_BUSY` nếu lượt còn giữ khóa. Hủy không phải lệnh xóa tệp đã hoàn tất.

## Download

Gửi type 6 và kiểm tra `7 → 8… → 9`. Khi tiếp tục, tính SHA-256 của đúng đoạn đã lưu từ byte 0 đến trước offset. Đối chiếu `file.id, checksum` và offset tăng liên tục. Ghi vào tệp tạm, xác minh số byte và SHA-256 toàn bộ trước khi đưa vào thư mục người dùng. Nếu sai tiền tố, chỉ bỏ bản tạm thuộc ứng dụng. Khi đóng phòng, mất quyền, HTTP bị ngắt hoặc thiếu khung cuối, giữ trạng thái chưa hoàn tất. Không tự nối dữ liệu vào một phiên họp khác.

## Tệp chia sẻ trực tiếp qua WebRTC DataChannel

Khi tích hợp đường `rtc` của Web, các lệnh WSS trả `P2P_FILE_REPLY`. Người chia sẻ phải còn kết nối và giữ tệp nguồn.

1. `P2P_RTC_SHARE` gửi đúng `shareId, name, mimeType, sizeBytes, checksum`, shareId là UUID chữ thường, checksum SHA-256 hex thường. Đọc `body.file`. Lệnh `P2P_RTC_LIST` dùng `afterId`, `P2P_RTC_UNSHARE` chỉ dùng `shareId`.
2. Người tải tạo kênh có thứ tự `mmr-file-v1` rồi gửi `P2P_RTC_OFFER {transferId,fileId,sdp}`. Người chia sẻ trả `P2P_RTC_ANSWER` với cùng hai ID và SDP trả lời. TransferId là UUID chữ thường. Server chuyển sự kiện có participantId, thêm shareId vào offer. SDP tối đa 24000 ký tự, một media application cho data channel, backend hiện từ chối candidate relay ở đường tệp P2P này.
3. Trên kênh đã mở, bên nhận gửi offset dạng chuỗi thập phân. Bên gửi trả một thông điệp binary dài `min(16384, sizeBytes - offset)`. Yêu cầu khối tiếp khi đã ghi khối trước, cuối cùng kiểm checksum. Không đóng gói MMRF trên kênh này. Khi nguồn rời phòng có thể nhận `P2P_FILE_UNAVAILABLE`.
4. Nhánh `P2P_FILE_*` dùng địa chỉ và TCP/TLS của Desktop là giao thức riêng. Không dùng thay cho `P2P_RTC_*`.

Kiểm thử đề xuất gồm tệp tiếng Việt, khung bị chia ở byte 31, checksum sai, ngắt giữa chừng, hỏi lại trạng thái sau khi mất ACK và từ chối tiếp tục sau khi roomIdentity đổi.

Nguồn gồm `common/filetransfer/TransferProtocol.java`, `server/api/controllers/FileController.java`, `server/filetransfer/{TransferConfig,FileTransferService}.java`, `server/signalingapi/{FileCatalog,PeerFileSignals}.java`, `web_client/lib/files/file_service.dart` và `web_client/web/meeting_io.js`.
