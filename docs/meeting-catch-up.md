# Nghe bù trên Flutter Mobile

Tài liệu bàn giao cho nhóm Android và iOS. Mobile chưa có triển khai nghe bù. Nhóm có thể viết và kiểm thử luồng cục bộ bằng một `SignalGateway` giả và các nguồn PCM im lặng, không cần mã nguồn backend. Khi tích hợp với phòng thật, ứng dụng vẫn phải xác thực và đồng bộ quyền với máy chủ đang chạy phiên bản hỗ trợ nghe bù.

## Phạm vi và quyền riêng tư

* Mặc định tắt. Chủ phòng cho phép tính năng theo từng phiên. Thành viên chọn bắt đầu lưu tạm hoặc tự lưu khi chuyển sang phòng khác. Cho phép toàn phòng chưa kích hoạt lưu trên máy thành viên chưa chọn dùng.
* Thông báo cho người trong phòng khi chính sách thay đổi. Chỉ người đang nghe thấy trạng thái lưu và phát trên máy mình. Không gửi tên người nghe, mốc, vị trí phát hoặc âm thanh nghe bù về máy chủ.
* Chỉ nhận track âm thanh từ người khác trong phiên đã tham gia. Gồm `AUDIO` và `SCREEN_AUDIO`. Loại track của chính mình, mic cục bộ, nguồn âm thanh hệ điều hành, âm báo, âm thanh đang phát lại. Không xin quyền ghi mic mới để nghe bù.
* Dùng RAM, tối đa 10 phút gần nhất. Không xuất, tải lên, lưu tệp, ghi log PCM hay đưa vào sao lưu. Dừng lưu tạm vẫn cho nghe phần cũ trong thời hạn này. Nút **Xóa ngay** phải hủy cả bộ đệm, mốc và dữ liệu đang chờ giải mã.
* Mất mạng ngắn thì tạm dừng và đánh dấu gián đoạn. Hủy khi hết thời gian nối lại 2 phút, rời phòng, bị mời ra, phòng đóng, đổi tài khoản, tắt tính năng của phòng hoặc kết thúc ứng dụng. Thiết kế theo vòng đời phiên nên việc hệ điều hành kết thúc tiến trình không cần bước đồng bộ cuối.

## Phân việc đề xuất

| Vị trí | Nhiệm vụ |
| --- | --- |
| `lib/api/signaling_client.dart` | Dùng `SignalGateway` sẵn có và đúng `roomId`. Không mở socket khác. |
| `lib/api/meeting_api.dart` | Bổ sung hàm đọc chính sách, đổi quyền và nghe sự kiện. Tách phản hồi JSON khỏi phần audio. |
| `lib/services/room_session_service.dart` | Dùng `room.roomId`, `selfParticipantId`, `phase`, `isHost` và thế hệ cục bộ để đối chiếu khi nhận sự kiện. Gọi giải phóng khi kết thúc phiên. |
| `lib/services/webrtc_service.dart`, `audio_service.dart` | Cho phép đăng ký PCM của remote sau giải mã, trước bộ điều khiển loa. Giữ subscription âm thanh ở phòng nền đủ quyền. Tắt âm trực tiếp riêng với việc ngừng nhận track. |
| `lib/services/catch_up_service.dart` mới | Một bộ trộn, encoder và hàng đợi hữu hạn cho mỗi phiên. Một bộ phát duy nhất trên thiết bị. Chỉ giữ khối nén và mốc trong RAM. |
| `lib/controller/meeting_controller.dart` | Điều phối chuyển phòng, xác nhận trước khi đổi trạng thái mic, dọn khi thoát, kiểm tra tài nguyên và chọn phòng ưu tiên. |
| `lib/ui/sheets/` và `lib/ui/components/` | Bảng tùy chọn và thanh phát gọn phía trên thanh công cụ. Đọc trạng thái do controller cung cấp. |

Phiên bản `RoomSessionService` hiện giữ một `_room`. Trước khi ghép nhiều phòng thật, cần có một chủ sở hữu riêng cho mỗi phiên và bộ điều phối chọn phòng đang hiển thị. Có thể làm bản một phòng với nút lưu thủ công trước, sau đó thử chuyển phòng với hai phiên giả. Không dùng lại một `_room` cho nhiều bộ đệm.

## Giao tiếp WSS

Giữ token và cơ chế tạo request ID như ứng dụng hiện tại. Đăng ký sự kiện trước khi đọc snapshot. Ví dụ bên dưới sử dụng `SignalGateway signal` và `String roomId` của phòng đã vào. `acceptPolicy` do nhóm Mobile viết theo quy tắc bên dưới.

```dart
final subscription = signal.onEvent(
  'RECORDING_CHANGED',
  (event) => acceptPolicy(event.body),
  roomId: roomId,
);
final state = await signal.request(
  'RECORDING_SYNC', const {},
  roomId: roomId, expected: 'RECORDING_REPLY',
);
acceptPolicy(state);

// Chỉ gọi sau khi host đổi công tắc.
final reply = await signal.request(
  'RECORDING_CATCHUP', {'allowed': enabled},
  roomId: roomId, expected: 'RECORDING_REPLY',
);
acceptPolicy(reply);

// Khi hủy chủ sở hữu phiên
await subscription.cancel();
```

Ví dụ dữ liệu trong `body` của snapshot hoặc sự kiện

```json
{
  "revision": 12,
  "catchUp": true,
  "catchUpEpoch": 3,
  "allowed": [],
  "requested": [],
  "active": [],
  "paused": []
}
```

1. `roomId` nằm ở phong bì WSS. Chỉ nhận khi socket, tài khoản, mã phiên, mã thành viên và thế hệ controller còn khớp. Mã mời có thể được sử dụng lại khi mở lại phòng.
2. Dùng `body.revision` của trạng thái ghi hình, không dùng revision của danh sách thành viên. Bỏ snapshot cũ. Xử lý lặp cùng revision phải an toàn. Nếu lấy `INTERACTION_SYNC` thì đọc `body.recording`.
3. Chỉ cho phép khi `catchUp == true` và `catchUpEpoch` là số nguyên lẻ. Bắt đầu ở 0. Mỗi lần bật hoặc tắt thực sự tăng một đơn vị. Khi epoch đổi, hủy dữ liệu cũ trước khi áp dụng quyền mới. Ví dụ người dùng mất mạng ở epoch 1 rồi về epoch 3 thì phải xóa bộ đệm, dù cả hai lần đều được phép.
4. `allowed`, `requested`, `active` và `paused` dùng cho ghi hình. Không dựa vào các trường đó để quyết định nghe bù. Không gửi `RECORDING_START` khi nghe bù.
5. Nếu mất kết nối, khóa bộ phát ngay và ngừng lấy mẫu. Sau khi resume đúng phiên, nhận snapshot mới trước khi tiếp tục. Lỗi xác minh, thiếu trường hoặc máy chủ cũ thì không cho chạy. Lỗi `HOST_REQUIRED` cần đồng bộ lại quyền của chủ phòng. Không đổi trạng thái quyền bằng suy đoán từ giao diện.

## Đường đi âm thanh

1. Làm mẫu thử trên thiết bị trước khi chọn thư viện. Kiểm tra SDK WebRTC của nhóm có cung cấp PCM nhận riêng từng track và điều khiển âm lượng đầu ra độc lập. Nếu chỉ có MediaStream và không có PCM, cần bổ sung cầu nối native vào sink nhận audio. Không dùng thu mic, ghi toàn hệ thống hoặc gửi ngược âm thanh lên server để thay thế.
2. Mỗi nguồn có hàng đợi tối đa 200 ms. Callback nhận chỉ sao chép mẫu. Trên worker riêng, chuẩn hóa 48 kHz mono, 20 ms mỗi khối, 960 mẫu. Trộn theo thời gian và giới hạn biên độ. Bỏ khối quá cũ nếu nghẽn, đánh dấu gián đoạn. Không chờ encoder trên luồng audio hay UI.
3. Mã hóa Opus mono mục tiêu 32.000 bit/s. Gom thành trang khoảng một giây, gắn giờ đơn điệu và cờ im lặng. Giữ tối đa 600 trang và 3.000.000 byte dữ liệu nén. Cắt theo thời gian ngay cả khi tạm dừng. Tính lại hạn ngay khi ứng dụng thức dậy. Dữ liệu thuần 10 phút bằng 32.000 × 600 ÷ 8 = 2.400.000 byte mỗi phòng, chưa tính codec, cấu trúc lưu, PCM, thiết bị âm thanh và WebRTC.
4. Dùng chung đồng hồ đơn điệu cho mốc câu hỏi, gọi tên, mất kết nối và con trỏ phát. Giữ tối đa 256 mốc mỗi phòng. Chọn mốc thì lùi 10 giây, giới hạn ở đầu dữ liệu còn giữ. Chỉ lưu nhãn và thời điểm.
5. Khi về phòng, cho chọn **Nghe bù** hoặc **Về trực tiếp**. Trong khi nghe, tiếp tục cập nhật bộ đệm và chặn loa trực tiếp. Nếu mic đang bật, hỏi trước khi tắt mic. Khi người dùng muốn bật mic, hỏi trước khi rời chế độ nghe bù. Không tự bật mic lúc nghe xong.
6. Hỗ trợ 1×, 1,25×, 1,5× mặc định, 2×, 2,5× và 3× với xử lý giữ cao độ. Có tạm dừng, tua ±10 giây, thanh kéo, âm lượng, rút ngắn im lặng và độ trễ còn lại. Cập nhật thời gian theo mốc gốc sau khi bỏ im lặng. Khi bắt kịp thì xả đầu ra phát lại trước khi mở âm thanh trực tiếp. Phát từ trang gần nhất, bỏ phần trước điểm tua.
7. Giới hạn ứng dụng là 5 phòng với tối đa 4 phòng nền. Ưu tiên cuộc họp hiện tại và phòng được đánh dấu. Giảm số phòng đang xử lý khi pin yếu, encoder bị nghẽn hoặc mạng chuyển sang ưu tiên thoại. Phải báo gián đoạn. Không tự mở thêm kết nối WebRTC nếu track có sẵn.
8. Chuyển phòng trong ứng dụng khác với đưa cả ứng dụng xuống nền. Thử riêng trường hợp khóa màn hình, cuộc gọi điện thoại, mất audio focus, thay tai nghe và khi hệ điều hành ngừng cấp thời gian xử lý. Nếu không thể tiếp tục, báo gián đoạn và dừng. Không cam kết ghi đủ khi hệ điều hành đình chỉ.

## Tiêu chí bàn giao

- Kiểm tra quyền mặc định tắt, host chuyển quyền, sự kiện đến sai thứ tự, thu hồi trong lúc tua, tắt rồi bật khi mất mạng, lỗi resume và phòng mở lại.
- Với đồng hồ giả, đẩy 7.200 trang mỗi phòng. Bộ nhớ phải bị giới hạn, không phát được mẫu cũ quá 10 phút. Không trộn A sang B. Đổi tài khoản và hủy phiên khi hàng đợi còn callback rồi xác nhận callback muộn bị bỏ.
- Dùng nguồn thử im lặng, kiểm tra 6 tốc độ, phát trong khi tiếp tục lưu, chạm cuối, tạm dừng quá 10 phút và tua qua khoảng mất mạng. Kiểm tra chỉ có một đầu phát.
- Đo thời gian ra trang đầu, CPU, bộ nhớ native và Dart, pin, số subscription và độ trễ khi đổi phòng trên thiết bị thật. So sánh lúc tắt với lúc bật trong cùng điều kiện. Kiểm tra không có file, dữ liệu âm thanh hoặc nội dung hội thoại trong log, lưu trữ ứng dụng và gói WSS.
- Thử với thiết bị thật sau khi nhóm chốt SDK, cách lấy PCM và đường phát giữ cao độ. Đây là các phần Mobile cần kiểm chứng độc lập.
