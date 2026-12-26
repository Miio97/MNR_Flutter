import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../controller/recording_controller.dart';
import '../../main.dart';
import '../../model/recording.dart';
import '../../services/recording_service.dart';
import '../components/recording_card.dart';
import '../dialogs/recording_dialogs.dart';
import '../sheets/recording_actions_sheet.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'recording_player_screen.dart';

/// Tab Bản ghi: quản lý danh sách bản ghi cuộc họp trên thiết bị, tìm kiếm thời gian thực,
/// chọn video bên ngoài, phát video thực tế, xem chi tiết, chia sẻ và xóa an toàn.
class RecordingScreen extends StatefulWidget {
  const RecordingScreen({super.key, this.active = true, this.controller});

  final bool active;
  final RecordingController? controller;

  @override
  State<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends State<RecordingScreen> {
  final TextEditingController _searchController = TextEditingController();
  RecordingController? _ownedController;
  late RecordingController _controller;
  bool _initialized = false;
  bool _pickingVideo = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final resolved =
        widget.controller ??
        HomeScope.maybeOf(context)?.recording ??
        (_ownedController ??= RecordingController(
          session: SessionScope.of(context),
        ));
    if (!_initialized || !identical(_controller, resolved)) {
      _controller = resolved;
      _initialized = true;
      if (_searchController.text != _controller.query) {
        _searchController.text = _controller.query;
      }
      if (widget.active) {
        unawaited(_controller.activate());
      }
    }
  }

  @override
  void didUpdateWidget(RecordingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != null &&
        !identical(widget.controller, _controller)) {
      _controller = widget.controller!;
    }
    if (!oldWidget.active && widget.active) {
      unawaited(_controller.activate());
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _ownedController?.dispose();
    super.dispose();
  }

  void _showSnack(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  Rect? _shareOriginFromContext(BuildContext originContext) {
    final renderObject = originContext.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      final size = renderObject.size;
      if (size.width > 0 && size.height > 0) {
        return renderObject.localToGlobal(Offset.zero) & size;
      }
    }
    return null;
  }

  Future<void> _handlePickExternalVideo() async {
    if (_pickingVideo) return;
    setState(() => _pickingVideo = true);
    try {
      final picked = await _controller.pickExternalVideo();
      if (!mounted || picked == null) return;
      await _openPlayer(picked);
    } on RecordingException catch (e) {
      _showSnack(e.message);
    } catch (_) {
      _showSnack('Không thể mở video đã chọn.');
    } finally {
      if (mounted) {
        setState(() => _pickingVideo = false);
      }
    }
  }

  Future<void> _openPlayer(RecordingModel item) async {
    final verified = await _controller.verifyBeforeAction(item);
    if (!mounted) return;
    if (verified.isMissing) {
      _showSnack('File đã bị di chuyển hoặc không còn tồn tại.');
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RecordingPlayerScreen(
          recording: verified,
          onShare: (btnContext) => _handleShare(verified, btnContext),
          onMetadataResolved: (duration, width, height) {
            unawaited(
              _controller.updateResolvedPlaybackInfo(
                verified,
                duration: duration,
                width: width,
                height: height,
              ),
            );
          },
          onPlaybackError: () {
            unawaited(_controller.markVideoCorrupted(verified));
          },
        ),
      ),
    );
  }

  Future<void> _handleDetails(RecordingModel item) async {
    final verified = await _controller.verifyBeforeAction(item);
    if (!mounted) return;
    await showRecordingDetailsDialog(
      context: context,
      recording: verified,
      onPlay: verified.isPlayable ? () => _openPlayer(verified) : null,
    );
  }

  Future<void> _handleShare(
    RecordingModel item, [
    BuildContext? originContext,
  ]) async {
    try {
      final outcome = await _controller.shareRecording(
        item,
        sharePositionOrigin: originContext != null
            ? _shareOriginFromContext(originContext)
            : null,
      );
      if (!mounted) return;
      if (outcome == RecordingShareOutcome.shared) {
        _showSnack('Đã chia sẻ bản ghi "${item.meetingName}".');
      }
    } on RecordingException catch (e) {
      _showSnack(e.message);
    } catch (_) {
      _showSnack('Không thể chia sẻ bản ghi này.');
    }
  }

  Future<void> _handleDelete(RecordingModel item) async {
    if (!item.canDelete) {
      _showSnack('Không thể xóa tệp video gốc được mở từ bên ngoài thư viện.');
      return;
    }
    final confirmed = await showDeleteRecordingConfirmDialog(
      context: context,
      recording: item,
    );
    if (!confirmed || !mounted) return;

    try {
      await _controller.deleteRecording(item);
      if (!mounted) return;
      _showSnack(
        'Đã chuyển "${item.meetingName}" vào thùng rác.',
        action: SnackBarAction(
          label: 'Khôi phục',
          textColor: AppColors.mint,
          onPressed: () {
            unawaited(_controller.restoreDeletedRecording(item.id));
          },
        ),
      );
    } on RecordingException catch (e) {
      _showSnack(e.message);
    } catch (_) {
      _showSnack('Không thể xóa bản ghi. Dữ liệu vẫn được giữ nguyên.');
    }
  }

  Future<void> _openMoreSheet(RecordingModel item) async {
    final action = await showRecordingActionsSheet(
      context: context,
      recording: item,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case RecordingMenuAction.play:
        await _openPlayer(item);
      case RecordingMenuAction.details:
        await _handleDetails(item);
      case RecordingMenuAction.share:
        await _handleShare(item, context);
      case RecordingMenuAction.delete:
        await _handleDelete(item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_searchController.text != _controller.query) {
            _searchController.value = TextEditingValue(
              text: _controller.query,
              selection: TextSelection.collapsed(
                offset: _controller.query.length,
              ),
            );
          }

          final total = _controller.totalCount;
          final filtered = _controller.filteredRecordings;
          final groups = _controller.groupedRecordings;
          final errorMessage = _controller.errorMessage;
          final countSummary = _controller.hasActiveQuery && total > 0
              ? 'Tìm thấy ${filtered.length}/$total bản ghi'
              : '$total bản ghi';

          return RefreshIndicator(
            color: tokens.primary,
            onRefresh: _controller.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.screenPadding,
                AppDimensions.space16,
                AppDimensions.screenPadding,
                AppDimensions.scrollBottomInset,
              ),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'BẢN GHI',
                            style: AppTextStyles.overline.copyWith(
                              color: tokens.primary,
                            ),
                          ),
                          const SizedBox(height: AppDimensions.space8),
                          Text(
                            'Danh sách bản ghi',
                            style: AppTextStyles.pageTitle.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space10),
                    _PickVideoButton(
                      busy: _pickingVideo,
                      onTap: _handlePickExternalVideo,
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.space8),
                Text(
                  'Xem lại và chia sẻ những cuộc họp đã ghi hình.',
                  style: AppTextStyles.body.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: AppDimensions.space20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tìm bản ghi',
                        style: AppTextStyles.cardTitle.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    Container(
                      key: const Key('recording-total-count'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.mintSoft,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusFull,
                        ),
                      ),
                      child: Text(
                        countSummary,
                        style: AppTextStyles.caption.copyWith(
                          color: tokens.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.space10),
                TextField(
                  key: const Key('recording-search-field'),
                  controller: _searchController,
                  onChanged: _controller.setQuery,
                  style: AppTextStyles.body.copyWith(color: tokens.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Tìm theo tên cuộc họp, tên file hoặc ngày',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: tokens.textSecondary,
                    ),
                    suffixIcon: _controller.query.isNotEmpty
                        ? IconButton(
                            key: const Key('recording-search-clear'),
                            tooltip: 'Xóa từ khóa',
                            onPressed: () {
                              _searchController.clear();
                              _controller.clearQuery();
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: tokens.textSecondary,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: AppDimensions.space16),
                if (_controller.loading && _controller.isLibraryEmpty)
                  const _RecordingLoadingCard()
                else if (errorMessage != null && _controller.isLibraryEmpty)
                  _RecordingErrorCard(
                    message: errorMessage,
                    onRetry: _controller.refresh,
                  )
                else if (_controller.hasNoSearchResults)
                  _RecordingNoSearchResultCard(
                    query: _controller.query,
                    onClear: () {
                      _searchController.clear();
                      _controller.clearQuery();
                    },
                  )
                else if (_controller.isLibraryEmpty)
                  const _RecordingEmptyCard()
                else ...[
                  if (errorMessage != null) ...[
                    _RecordingErrorBanner(
                      message: errorMessage,
                      onRetry: _controller.refresh,
                    ),
                    const SizedBox(height: AppDimensions.space12),
                  ],
                  for (var g = 0; g < groups.length; g++) ...[
                    if (g > 0) const SizedBox(height: AppDimensions.space16),
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: AppDimensions.space10,
                      ),
                      child: Row(
                        children: [
                          Text(
                            groups[g].title,
                            style: AppTextStyles.sectionTitle.copyWith(
                              fontSize: 16,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(width: AppDimensions.space8),
                          Text(
                            '(${groups[g].items.length})',
                            style: AppTextStyles.caption.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (var i = 0; i < groups[g].items.length; i++) ...[
                      RecordingCard(
                        recording: groups[g].items[i],
                        onPlay: () => _openPlayer(groups[g].items[i]),
                        onMore: () => _openMoreSheet(groups[g].items[i]),
                      ),
                      if (i < groups[g].items.length - 1)
                        const SizedBox(height: AppDimensions.cardGap),
                    ],
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PickVideoButton extends StatelessWidget {
  const _PickVideoButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        side: BorderSide(color: tokens.border),
      ),
      child: InkWell(
        key: const Key('recording-pick-video-button'),
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: tokens.primary,
                  ),
                )
              else
                Icon(
                  Icons.video_file_outlined,
                  size: 19,
                  color: tokens.primary,
                ),
              const SizedBox(width: 6),
              Text(
                'Chọn video',
                style: AppTextStyles.chip.copyWith(color: tokens.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordingLoadingCard extends StatelessWidget {
  const _RecordingLoadingCard();

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space24),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.3,
              color: tokens.primary,
            ),
          ),
          const SizedBox(width: AppDimensions.space12),
          Flexible(
            child: Text(
              'Đang tải danh sách bản ghi...',
              style: AppTextStyles.body.copyWith(color: tokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Giữ nguyên câu chữ trạng thái trống hiện tại để tương thích với các kiểm thử đã có.
class _RecordingEmptyCard extends StatelessWidget {
  const _RecordingEmptyCard();

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space24),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        children: [
          Icon(Icons.video_library_outlined, size: 36, color: tokens.primary),
          const SizedBox(height: AppDimensions.space10),
          Text(
            'Chưa có bản ghi nào',
            style: AppTextStyles.cardTitle.copyWith(color: tokens.textPrimary),
          ),
          const SizedBox(height: AppDimensions.space4),
          Text(
            'Các cuộc họp đã ghi hình trên thiết bị sẽ hiển thị tại đây.',
            textAlign: TextAlign.center,
            style: AppTextStyles.cardSubtitle.copyWith(
              color: tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordingNoSearchResultCard extends StatelessWidget {
  const _RecordingNoSearchResultCard({
    required this.query,
    required this.onClear,
  });

  final String query;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space24),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        children: [
          Icon(
            Icons.manage_search_rounded,
            size: 36,
            color: tokens.textSecondary,
          ),
          const SizedBox(height: AppDimensions.space10),
          Text(
            'Không tìm thấy kết quả phù hợp',
            textAlign: TextAlign.center,
            style: AppTextStyles.cardTitle.copyWith(color: tokens.textPrimary),
          ),
          const SizedBox(height: AppDimensions.space4),
          Text(
            'Không có bản ghi nào khớp với "$query". Hãy thử tìm theo tên cuộc họp, tên tệp hoặc ngày ghi hình.',
            textAlign: TextAlign.center,
            style: AppTextStyles.cardSubtitle.copyWith(
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: AppDimensions.space14),
          OutlinedButton.icon(
            onPressed: onClear,
            icon: const Icon(Icons.clear_rounded, size: 18),
            label: const Text('Xóa từ khóa'),
          ),
        ],
      ),
    );
  }
}

class _RecordingErrorCard extends StatelessWidget {
  const _RecordingErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space24),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.45)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 36,
            color: AppColors.error,
          ),
          const SizedBox(height: AppDimensions.space10),
          Text(
            'Không thể đọc dữ liệu',
            style: AppTextStyles.cardTitle.copyWith(color: tokens.textPrimary),
          ),
          const SizedBox(height: AppDimensions.space4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.cardSubtitle.copyWith(
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: AppDimensions.space14),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }
}

class _RecordingErrorBanner extends StatelessWidget {
  const _RecordingErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space12,
        vertical: AppDimensions.space10,
      ),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: AppColors.error,
          ),
          const SizedBox(width: AppDimensions.space8),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.caption.copyWith(color: AppColors.error),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Thử lại')),
        ],
      ),
    );
  }
}
