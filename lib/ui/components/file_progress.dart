import 'package:material_ui/material_ui.dart';

import '../../controller/file_controller.dart';
import 'meeting_widgets.dart';

/// Thẻ hiển thị tiến trình gửi tệp (băm SHA-256, phần trăm upload, hủy hoặc thử lại).
class FileUploadProgressCard extends StatelessWidget {
  const FileUploadProgressCard({
    super.key,
    required this.task,
    required this.onCancel,
    required this.onRetry,
  });

  final FileUploadTask task;
  final VoidCallback onCancel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final pct = (task.progress * 100).round();
    final isFailed = task.phase == FileUploadPhase.failed;
    final statusText = switch (task.phase) {
      FileUploadPhase.queued => 'Đang chờ gửi…',
      FileUploadPhase.hashing => 'Đang kiểm tra SHA-256…',
      FileUploadPhase.uploading =>
        '${FileController.formatBytes(task.sentBytes)} / ${FileController.formatBytes(task.sizeBytes)} ($pct%)',
      FileUploadPhase.failed => task.errorMessage ?? 'Gửi tệp thất bại.',
      FileUploadPhase.cancelled => 'Đã hủy.',
      FileUploadPhase.completed => 'Hoàn tất.',
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: box(
        isFailed ? dangerTint : surface,
        16,
        isFailed ? pink.withValues(alpha: 0.35) : line,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            children: [
              Icon(
                isFailed
                    ? Icons.error_outline_rounded
                    : Icons.upload_file_rounded,
                color: isFailed ? pink : mint,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(task.fileName, bold: true, lines: 1),
                    label(
                      statusText,
                      size: 12,
                      color: isFailed ? pink : muted,
                    ),
                  ],
                ),
              ),
              if (isFailed)
                IconButton(
                  tooltip: task.resumable ? 'Tiếp tục gửi' : 'Thử lại',
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, color: mint),
                ),
              IconButton(
                tooltip: isFailed ? 'Xóa mục lỗi' : 'Hủy gửi',
                onPressed: onCancel,
                icon: Icon(
                  Icons.close_rounded,
                  color: isFailed ? pink : muted,
                ),
              ),
            ],
          ),
          if (task.phase == FileUploadPhase.hashing)
            const ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(6)),
              child: LinearProgressIndicator(minHeight: 5),
            )
          else if (task.phase == FileUploadPhase.uploading)
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(6)),
              child: LinearProgressIndicator(
                minHeight: 5,
                value: task.progress,
                backgroundColor: line,
                color: primary,
              ),
            ),
        ],
      ),
    );
  }
}
