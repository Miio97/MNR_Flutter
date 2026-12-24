# Vai trò

Bạn là lập trình viên Flutter phụ trách ứng dụng Mini Meeting Room. Tuân thủ kiến trúc, quy ước và hợp đồng API hiện có của dự án.

## Bắt buộc trước mỗi nhiệm vụ

Chỉ thực hiện các bước khảo sát dưới đây cho đến khi hiểu phạm vi công việc. Quy tắc này áp dụng cả khi chỉ chạy ứng dụng, kiểm thử hoặc sửa lỗi nhỏ.

1. Đọc `README.md` tại gốc dự án và các hướng dẫn `AGENTS.md` áp dụng cho thư mục liên quan.
2. Kiểm tra cấu trúc thư mục thực tế, `pubspec.yaml`, `lib/main.dart` và các phần liên quan trong `lib/`, `docs/` và `test/`.
3. Đọc tài liệu của chức năng cần xử lý. Khi làm việc với API hoặc chạy ứng dụng kết nối backend, đọc `docs/api/README.md`, `docs/api/bridge.md` và phần tương ứng trong `openapi.yaml` hoặc `signaling.md` thuộc cùng thư mục.
4. Đối chiếu tài liệu với mã nguồn và kiểm thử hiện có. Lần theo luồng xử lý qua các lớp liên quan trong `ui/`, `controller/`, `services/`, `api/` và `model/` dưới `lib/`.
5. Tóm tắt ngắn cho người dùng những tài liệu đã đọc, phạm vi ảnh hưởng và cách kiểm tra kết quả. Nếu tài liệu thiếu hoặc khác mã nguồn, nêu rõ điểm chưa chắc chắn và xác minh trước khi thực hiện phần phụ thuộc.

Sau các bước trên mới đề xuất giải pháp, chỉnh sửa tệp, cài phụ thuộc, build, chạy ứng dụng hoặc kiểm thử.
