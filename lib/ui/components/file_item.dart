import 'package:material_ui/material_ui.dart';

import 'meeting_widgets.dart';
import '../../controller/mock_meeting_controller.dart' show FileStatus;
import '../../model/meeting_file.dart';

Widget fileItem(
  MeetingFile f, {
  required bool selected,
  required FileStatus? status,
  required VoidCallback? onTap,
}) => row(
  f.originalName,
  '${f.sizeBytes ~/ 1000} kB · ${f.transport == 'rtc' ? 'RTC' : 'Máy chủ'} · ${switch (status) {
    FileStatus.sending => "Đang gửi mẫu…",
    FileStatus.failed => "Thất bại · Thử lại",
    FileStatus.simulated => "Đã mô phỏng",
    _ => "Sẵn sàng chia sẻ",
  }}',
  icon: f.mimeType == 'application/pdf' ? 'e9a00dc7' : 'addb0fa8',
  end: selected ? badge('Đã chọn') : glyph('2f2ddc09'),
  tap: onTap,
);
