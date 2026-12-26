import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../model/recording.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Thẻ hiển thị một bản ghi cuộc họp với ảnh thu nhỏ thực tế, thông tin thời lượng/dung lượng,
/// nút phát nhanh và nút ba chấm mở bảng thao tác.
class RecordingCard extends StatelessWidget {
  const RecordingCard({
    super.key,
    required this.recording,
    required this.onPlay,
    required this.onMore,
  });

  final RecordingModel recording;
  final VoidCallback onPlay;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final compact = MediaQuery.sizeOf(context).width < 360;
    final thumbWidth = compact ? 84.0 : 104.0;
    final thumbHeight = compact ? 64.0 : 74.0;

    final statusWarning = recording.isMissing
        ? 'File đã bị di chuyển hoặc không còn tồn tại'
        : recording.isCorrupted
        ? 'Video bị lỗi hoặc không được hỗ trợ'
        : null;

    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        side: BorderSide(
          color: statusWarning != null
              ? AppColors.error.withValues(alpha: 0.45)
              : tokens.border,
        ),
      ),
      child: InkWell(
        key: ValueKey<String>('recording-card-${recording.id}'),
        onTap: onPlay,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        child: Padding(
          padding: EdgeInsets.all(
            compact ? AppDimensions.space12 : AppDimensions.space14,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _RecordingThumbnail(
                    recording: recording,
                    width: thumbWidth,
                    height: thumbHeight,
                    onTap: onPlay,
                  ),
                  SizedBox(
                    width: compact
                        ? AppDimensions.space10
                        : AppDimensions.space12,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (recording.isExternal) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.blueSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Từ thiết bị',
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 11,
                                color: tokens.blueIcon,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        Text(
                          recording.meetingName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.cardTitle.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppDimensions.space4),
                        Text(
                          recording.formattedDateTime,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.cardSubtitle.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppDimensions.space6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _MetaChip(
                              icon: Icons.schedule_rounded,
                              label: recording.formattedDuration,
                            ),
                            _MetaChip(
                              icon: Icons.sd_storage_outlined,
                              label: recording.formattedFileSize,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppDimensions.space4),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: ValueKey<String>('recording-play-${recording.id}'),
                        tooltip: 'Phát video',
                        visualDensity: compact
                            ? VisualDensity.compact
                            : VisualDensity.standard,
                        onPressed: onPlay,
                        icon: Icon(
                          recording.isPlayable
                              ? Icons.play_circle_fill_rounded
                              : Icons.error_outline_rounded,
                          color: recording.isPlayable
                              ? tokens.primary
                              : AppColors.error,
                          size: compact ? 26 : 30,
                        ),
                      ),
                      IconButton(
                        key: ValueKey<String>('recording-more-${recording.id}'),
                        tooltip: 'Thao tác khác',
                        visualDensity: compact
                            ? VisualDensity.compact
                            : VisualDensity.standard,
                        onPressed: onMore,
                        icon: Icon(
                          Icons.more_vert_rounded,
                          color: tokens.textSecondary,
                          size: 21,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (statusWarning != null) ...[
                const SizedBox(height: AppDimensions.space10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.space10,
                    vertical: AppDimensions.space6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusSmall,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: AppDimensions.space6),
                      Expanded(
                        child: Text(
                          statusWarning,
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordingThumbnail extends StatelessWidget {
  const _RecordingThumbnail({
    required this.recording,
    required this.width,
    required this.height,
    required this.onTap,
  });

  final RecordingModel recording;
  final double width;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final thumbPath = recording.thumbnailPath;
    final hasThumb =
        !recording.isMissing &&
        !recording.isCorrupted &&
        thumbPath != null &&
        thumbPath.isNotEmpty;

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimensions.radiusSmall),
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasThumb)
                Image.file(
                  File(thumbPath),
                  fit: BoxFit.cover,
                  cacheWidth: 320,
                  errorBuilder: (context, _, _) =>
                      _DefaultThumbPlaceholder(recording: recording),
                )
              else
                _DefaultThumbPlaceholder(recording: recording),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.04),
                      Colors.black.withValues(alpha: 0.38),
                    ],
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    recording.isPlayable
                        ? Icons.play_arrow_rounded
                        : Icons.broken_image_outlined,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
              if (recording.duration > Duration.zero)
                Positioned(
                  right: 5,
                  bottom: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.primaryDark.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      recording.formattedDuration,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 10.5,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DefaultThumbPlaceholder extends StatelessWidget {
  const _DefaultThumbPlaceholder({required this.recording});

  final RecordingModel recording;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isBroken = recording.isMissing || recording.isCorrupted;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isBroken
              ? [tokens.surfaceMuted, AppColors.error.withValues(alpha: 0.14)]
              : [tokens.featuredGradientStart, tokens.featuredGradientEnd],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        recording.isMissing
            ? Icons.folder_off_outlined
            : recording.isCorrupted
            ? Icons.videocam_off_outlined
            : Icons.videocam_rounded,
        size: 26,
        color: isBroken ? AppColors.error : Colors.white.withValues(alpha: 0.7),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.surfaceMuted,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: tokens.primary),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              fontSize: 11.5,
              color: tokens.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
