# Tương tác, bảng trắng, tài liệu và ghi hình

[Chỉ mục](README.md) · [WSS](signaling.md) · [Mini game](game.md)

Cần là thành viên của roomId trong phong bì. Trừ nhóm RECORDING, các lệnh trên trang này nhận `INTERACTION_REPLY` theo requestId. Sự kiện còn có thể được đẩy đến client khác. Không đợi nhận lại push của chính mình để kết thúc thao tác.

## Khởi động và đồng bộ

Gửi `INTERACTION_SYNC` với body mẫu sau khi vào phòng.

```json
{
  "after": 0,
  "watchBoard": true,
  "boardViewVersion": 1,
  "includeBoard": true
}
```

- Trang đầu có `strokes, done, next, boardRevision` cùng `hands, game, recording, wb`. Tiếp tục với `boardOnly:true` và `after` bằng next cho đến done. Khi chỉ cần quyền và tương tác dùng `includeBoard:false`. `DOC_GET` lấy tài liệu riêng.
- Khi gửi watchBoard, gửi cả số nguyên boardViewVersion tăng dần. Có thể gửi cặp trường này ngay trong JOIN_ROOM, RESUME_ROOM. Khi tắt theo dõi, client nhận `WB_CHANGED` thay cho dữ liệu nét. Tải lại trước khi mở bảng.
- Lớp đánh dấu màn hình dùng `screenOnly:true` và `after`, có `screenRevision` độc lập. Nếu bị thiếu sự kiện, tải lại lớp tương ứng. `next` là mốc seq, không phải số trang. Server giới hạn ngân sách một trang khoảng 4000 điểm.

## Tương tác và người đang nói

| type | Body | Phản hồi hoặc push |
|---|---|---|
| `HAND_SET` | `{"raised":true}` | `HAND_CHANGED {raised}` là danh sách ID đang giơ tay |
| `HAND_LOWER` | Host gửi `targetParticipantId` | `HAND_CHANGED` |
| `REACTION_SEND` | `kind` nhận LIKE, CLAP, HEART, LAUGH, WOW hoặc PARTY | `REACTION {participantId,kind}` tới người khác. Cách nhau ít nhất 500 ms. |
| `STAGE_WATCH` | `{}` | `revision, primary?, sharing, order`, tiếp theo `MEETING_STAGE` |
| `SPEECH_STATE` | `level` số hữu hạn 0–1 | `ok:true`. Nếu tắt mic server coi mức là 0. Không gửi mẫu âm thanh ở đây. |

## Bảng trắng

Body mẫu cho `WB_STROKE`. Tọa độ chuẩn hóa 0–1 theo mặt bảng. Gửi các phần tiếp theo của cùng nét với cùng ID.

```json
{
  "id": "stroke_001",
  "layer": "board",
  "kind": "PEN",
  "color": "#5849ED",
  "width": 3,
  "pts": [0.1, 0.2, 0.35, 0.45],
  "returnChange": true
}
```

| Lệnh | Hợp đồng |
|---|---|
| `WB_PERMISSION` | Host đổi `open` cho cả phòng hoặc `targetParticipantId, allowed`. Push có `open, editors`. Host, người được chỉ định hoặc người trong bảng mở có thể vẽ. |
| `WB_CURSOR` | `x, y` từ 0 đến 1, server có thể bỏ bản cập nhật cách nhau dưới 80 ms. Sự kiện có thêm participantId, không làm tăng revision. |
| `WB_STROKE` | `id` khớp `[A-Za-z0-9_-]{8,36}`. `layer` là board hoặc screen. `pts` cặp x,y, tối đa 200 điểm/khối. `returnChange:true` nhận thông tin nét đã ghi trừ pts. |
| `WB_TEXT_UPDATE` | Chủ nét hoặc host gửi `id,text,x,y` trên board. Ảnh cần thêm w,h, giữ nguyên ID tệp. Push `WB_TEXT_UPDATED`. |
| `WB_ERASE` | `id,layer`. Đọc `changed:false` nếu không xóa được nét. |
| `WB_UNDO` | `layer`, phản hồi ID nét đã hoàn tác hoặc chuỗi trống. Xóa và hoàn tác đều có thể phát `WB_UNDONE`. |
| `WB_CLEAR` | Host gửi `layer`. Sự kiện `WB_CLEARED`. |

PEN có thể gửi `eraser`. LINE, ARROW, RECT, ELLIPSE và IMAGE ban đầu cần hai cặp tọa độ, TEXT một cặp. Cờ fill dùng cho hình. Màu #RRGGBB, độ rộng 1–40, TEXT 10–96. Text dài 1–200. IMAGE chỉ dùng trên board, trường text là ID số dương của tệp dưới dạng chuỗi, tối đa 12 ảnh. Giới hạn 1000 nét, 60000 điểm, 2000 điểm/nét. Trên lớp screen lắng nghe `SCREEN_ANNOTATION_STROKE, SCREEN_ANNOTATION_UNDONE, SCREEN_ANNOTATION_CLEARED`. Phiên chia sẻ mới có thể xóa nét cũ của lớp này.

## Tài liệu chung

- `DOC_GET {}` trả `title, text, revision`. Dùng revision tài liệu, không dùng revision phòng.
- `DOC_SAVE` gửi `{"title":"Ghi chú","text":"Nội dung","revision":0,"format":1}`. Tiêu đề tối đa 120 ký tự, nội dung tối đa 16000. Với format 1 server có thể ghép một số thay đổi ở các dòng độc lập.
- Kiểm tra `accepted` trong kết quả. Nếu false giữ nháp riêng rồi đối chiếu bản mới, không tự ghi đè. Nếu true lấy lại revision trả về. Người khác nhận `DOC_CHANGED`.

## Quyền ghi hình

**Nghe bù trên Android** dùng chung `RECORDING_SYNC`, `RECORDING_REPLY` và `RECORDING_CHANGED`. Host gửi `RECORDING_CATCHUP {"allowed":true}` hoặc `false`. Quyền nghe bù yêu cầu `catchUp == true` và `catchUpEpoch` nguyên dương lẻ. Epoch đổi thì xóa bộ đệm và yêu cầu người dùng chọn lưu tạm lại. Bốn mảng bên dưới chỉ điều khiển ghi hình. [Chi tiết triển khai](../assistant-android.md).

Nhóm này nhận `RECORDING_REPLY`. Lệnh thay đổi còn đẩy `RECORDING_CHANGED`. Snapshot có `revision` và bốn mảng participantId gồm `requested, allowed, active, paused`.

1. `RECORDING_SYNC {}` lấy quyền. Thành viên gửi `RECORDING_REQUEST {}` khi cần.
2. Host gửi `RECORDING_PERMISSION {targetParticipantId,allowed}`. Khi bị thu hồi, dừng ghi cục bộ.
3. Host hoặc thành viên đã được phép dùng `RECORDING_START, RECORDING_PAUSE, RECORDING_RESUME, RECORDING_STOP` với `{}` theo vòng đời. Nếu không bắt đầu capture được sau khi server chấp thuận, báo STOP và giải phóng tài nguyên.
4. Các lệnh này chỉ quản lý quyền và trạng thái. [recording_service.dart](../../lib/services/recording_service.dart) còn phải triển khai capture, xin quyền hệ điều hành và lưu tệp.

Nguồn gồm `server/signalingapi/{MeetingHandler,RoomInteractionStore,MeetingStage,RecordingPermissions}.java`. Kiểm thử với hai thành viên sửa cùng dòng, chuyển màn hình khi đang vẽ, thu hồi quyền và vào phòng muộn.
