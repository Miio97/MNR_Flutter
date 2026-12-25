# Hiệu ứng, ảnh nền và quyền sticker

[Chỉ mục](README.md) · [WSS](signaling.md) · [effect_api.dart](../../lib/api/effect_api.dart)

Tách danh mục, quyền sử dụng và xử lý ảnh trên máy. `SERVER_WELCOME.body.effectCatalog` chứa preset đóng gói cùng server. Sau xác thực dùng bản công bố từ các lệnh sau. Cả hai trả `APP_RESULT`. Luồng Mobile không truy vấn bản nháp Admin.

| Lệnh | Body | Dữ liệu trả về |
|---|---|---|
| `EFFECT_PAGE` | `{"kind":"STICKER","search":"","offset":0}` | `items, revision, chunkBytes, more?` |
| `EFFECT_IMAGE` | `kind, id, hash, offset` | `data` Base64, `mime` và `next` theo byte |

1. `kind` là `STICKER, FILTER, BACKGROUND`. Tìm kiếm tối đa 45 ký tự. `offset` trang là số mục đã đọc. Mỗi trang tối đa 8. Tăng offset theo số item, dừng khi more khác true. Nếu revision đổi giữa các trang, nạp lại từ 0.
2. Mỗi item có `id, name, visible, options, width, height, bytes` và `hash` nếu có tệp. Giữ id dưới dạng chuỗi. Tôn trọng visible. STICKER có thể dùng `anchor, trigger, scale`. FILTER có `accessory` và các thông số điều chỉnh. BACKGROUND có `color, ink, text, zoom`. Giữ được trường chưa nhận biết để tương thích.
3. Chỉ gọi EFFECT_IMAGE khi có hash và bytes > 0. Dùng đúng kind, id tối đa 40 ký tự, hash SHA-256 và offset tính theo **byte ảnh**, bắt đầu bằng 0. Giải mã Base64 từng đoạn rồi nối byte, kể cả khi có padding. Kiểm tra `next` tăng đúng số byte nhận, không vượt tổng bytes. Kích thước đoạn do server chọn, tối đa 73728 byte, phụ thuộc giới hạn khung.
4. Kiểm tra kích thước và hash trước khi cập nhật cache. Với `STALE_EFFECT`, bỏ bản tạm và lấy lại danh mục. `EFFECT_SCHEMA_REQUIRED` cần backend kiểm tra cấu hình. Khi có `EFFECTS_CHANGED`, đánh dấu danh mục cần làm mới.
5. Trong phòng, host gửi `SET_STICKERS {targetParticipantId,allowed}`. Dựa vào role HOST hoặc `ParticipantView.stickersAllowed`. Khi bị thu hồi, tắt sticker trong pipeline cục bộ. Dữ liệu mô tả và ảnh còn cần [effect_service.dart](../../lib/services/effect_service.dart) để áp dụng lên khung hình thực tế.

Kiểm thử phân trang, version đổi giữa lượt, ảnh sai checksum, thiết bị mất mạng và host thu hồi quyền. Nguồn gồm `common/meeting/EffectCatalog.java`, `common/admin/EffectOptions.java`, `server/admin/AdminEffects.java` và `server/signalingapi/MeetingHandler.java`.

## Áp dụng trên Android

[EffectController](../../lib/controller/effect_controller.dart) tách cấu hình nháp và cấu hình đã lưu. Khi có `EFFECTS_CHANGED`, client tải lại danh mục theo phiên đăng nhập. Ảnh được kiểm tra trước khi [chuẩn bị hiệu ứng](../../lib/services/effects/artwork.dart). Các byte ảnh chỉ dùng trong thiết bị. Khi chủ phòng thu hồi quyền nhãn dán, bộ xử lý bỏ nhãn dán trên khung gửi và giữ các hiệu ứng khác. Xem [Khám phá](../EXPLORE.md) và [nghiệm thu đầu nhận](../MEDIA_TESTING.md).
