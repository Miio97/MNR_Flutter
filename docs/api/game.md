# Trò chơi trong phòng

[Chỉ mục](README.md) · [WSS](signaling.md) · [game_api.dart](../../lib/api/game_api.dart)

Sau khi tham gia, gửi `INTERACTION_SYNC {"includeBoard":false}`, lấy `body.game`. Chỉ host gửi lệnh điều khiển. Tất cả thành viên có thể xem trạng thái.

| Lệnh | Body | Điều kiện |
|---|---|---|
| `GAME_OPEN` | `revision` hiện tại | Trò chơi đang đóng |
| `GAME_START` | `revision, kind, seconds, players` | Đã mở, vòng trước đã kết thúc |
| `GAME_CLOSE` | `revision` | Đang mở |

Ví dụ body bắt đầu một vòng khi revision thực tế là 1.

```json
{
  "revision": 1,
  "kind": "WHEEL",
  "seconds": 8,
  "players": [
    {"participantId":"p_demo","name":"Ngọc"},
    {"participantId":"p_khoa","name":"Khoa"}
  ]
}
```

- `kind` nhận `WHEEL, DUCKS, ROULETTE`. Thời lượng 1–60 giây. Danh sách cần ít nhất 2 người, không vượt số thành viên, mỗi participantId duy nhất và đang trong phòng. Tên phải khác trống, không ký tự điều khiển, tối đa 100.
- Host nhận `INTERACTION_REPLY`, người khác nhận push `GAME_CHANGED`. Hai bên dùng cùng cấu trúc `revision, session, kind?, players, seconds, startsAt, winner, serverTime`. Bộ đếm revision này độc lập với phòng. Session bằng 0 khi đóng, dương khi đang mở.
- `startsAt, serverTime` là epoch mili giây. Server đặt giờ bắt đầu sau khoảng 600 ms và chọn winner theo chỉ số từ 0. Khi chờ chưa có vòng, winner = -1. Giữ thứ tự players, không chọn lại kết quả ở client.
- Ước lượng thời gian hiện tại bằng serverTime cộng thời gian đã trôi trên đồng hồ đơn điệu sau khi nhận. Khi seconds > 0 và có kind, tiến độ bằng `clamp((now - startsAt) / (seconds × 1000), 0, 1)`. Khi vào muộn phát từ tiến độ tương ứng.
- `ERROR.body.code = GAME_CHANGED` nghĩa là trạng thái đã đổi, cần đồng bộ lại. Phân biệt với push cùng tên mang snapshot. `GAME_RUNNING` chờ vòng hiện tại kết thúc, `GAME_PLAYERS` cập nhật danh sách và cho chọn lại.

Nguồn gồm `common/meeting/MiniGame.java`, `server/signalingapi/{MiniGames,MeetingHandler}.java`.
