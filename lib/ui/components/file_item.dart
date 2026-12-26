import 'package:material_ui/material_ui.dart';

import '../../controller/file_controller.dart';
import '../../model/meeting_file.dart';
import 'meeting_widgets.dart';

/// Một mục tệp trong danh mục phòng họp kèm tiến trình tải về, mở/lưu tệp và dừng chia sẻ P2P.
class MeetingFileItemCard extends StatelessWidget {
  const MeetingFileItemCard({
    super.key,
    required this.file,
    required this.downloadState,
    required this.isOwnedP2pShare,
    required this.onDownloadOrExport,
    required this.onCancelDownload,
    this.onStopSharing,
  });

  final MeetingFile file;
  final FileDownloadState downloadState;
  final bool isOwnedP2pShare;
  final void Function(BuildContext buttonContext) onDownloadOrExport;
  final VoidCallback onCancelDownload;
  final VoidCallback? onStopSharing;

  @override
  Widget build(BuildContext context) {
    final isDownloading = downloadState.phase == FileDownloadPhase.downloading;
    final isCompleted = downloadState.phase == FileDownloadPhase.completed;
    final isFailed = downloadState.phase == FileDownloadPhase.failed;
    final transportLabel = file.transport == 'rtc' ? 'Trực tiếp' : 'Máy chủ';
    final pct = (downloadState.progress * 100).round();

    final subtitle = isDownloading
        ? 'Đang tải… ${FileController.formatBytes(downloadState.receivedBytes)} / ${FileController.formatBytes(file.sizeBytes)} ($pct%)'
        : '${FileController.formatBytes(file.sizeBytes)} · ${file.senderName} · $transportLabel';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: box(
        surface,
        16,
        isFailed ? pink.withValues(alpha: 0.4) : line,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            children: [
              iconBox(
                file.mimeType == 'application/pdf' ? 'e9a00dc7' : 'addb0fa8',
                file.transport == 'rtc' ? 2 : 0,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(file.originalName, bold: true, lines: 1),
                    label(subtitle, size: 12, color: muted, lines: 1),
                    if (isFailed && downloadState.errorMessage != null)
                      label(
                        downloadState.errorMessage!,
                        size: 11,
                        color: pink,
                        lines: 2,
                      ),
                  ],
                ),
              ),
              if (isOwnedP2pShare && onStopSharing != null)
                IconButton(
                  tooltip: 'Ngừng chia sẻ',
                  onPressed: onStopSharing,
                  icon: const Icon(
                    Icons.stop_circle_outlined,
                    color: pink,
                    size: 21,
                  ),
                ),
              if (isDownloading)
                IconButton(
                  tooltip: 'Hủy tải xuống',
                  onPressed: onCancelDownload,
                  icon: const Icon(Icons.close_rounded, color: muted, size: 20),
                )
              else
                Builder(
                  builder: (btnContext) => IconButton(
                    tooltip: isCompleted || isOwnedP2pShare
                        ? 'Lưu hoặc chia sẻ tệp'
                        : 'Tải xuống tệp',
                    style: IconButton.styleFrom(
                      backgroundColor: tint,
                      minimumSize: const Size.square(44),
                    ),
                    onPressed: () => onDownloadOrExport(btnContext),
                    icon: Icon(
                      isCompleted || isOwnedP2pShare
                          ? Icons.ios_share_rounded
                          : isFailed
                          ? Icons.refresh_rounded
                          : Icons.download_rounded,
                      color: mint,
                      size: 20,
                    ),
                  ),
                ),
            ],
          ),
          if (isDownloading)
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(6)),
              child: LinearProgressIndicator(
                minHeight: 4,
                value: downloadState.progress,
                backgroundColor: line,
                color: primary,
              ),
            ),
        ],
      ),
    );
  }
}
