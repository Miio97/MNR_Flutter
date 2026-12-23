import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Tab Bản ghi: giữ khung giao diện ở trạng thái trống, sẵn sàng nối `RecordingController`.
class RecordingScreen extends StatefulWidget {
  const RecordingScreen({super.key});

  @override
  State<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends State<RecordingScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.screenPadding,
          AppDimensions.space16,
          AppDimensions.screenPadding,
          AppDimensions.scrollBottomInset,
        ),
        children: [
          Text(
            'BẢN GHI',
            style: AppTextStyles.overline.copyWith(color: tokens.primary),
          ),
          const SizedBox(height: AppDimensions.space8),
          Text(
            'Danh sách bản ghi',
            style: AppTextStyles.pageTitle.copyWith(color: tokens.textPrimary),
          ),
          const SizedBox(height: AppDimensions.space8),
          Text(
            'Xem lại và chia sẻ những cuộc họp đã ghi hình.',
            style: AppTextStyles.body.copyWith(color: tokens.textSecondary),
          ),
          const SizedBox(height: AppDimensions.space20),
          Text(
            'Tìm bản ghi',
            style: AppTextStyles.cardTitle.copyWith(color: tokens.textPrimary),
          ),
          const SizedBox(height: AppDimensions.space10),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            style: AppTextStyles.body.copyWith(color: tokens.textPrimary),
            decoration: InputDecoration(
              hintText: 'Tìm theo tên cuộc họp',
              prefixIcon: Icon(
                Icons.search_rounded,
                color: tokens.textSecondary,
              ),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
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
          Container(
            padding: const EdgeInsets.all(AppDimensions.space24),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.video_library_outlined,
                  size: 36,
                  color: tokens.primary,
                ),
                const SizedBox(height: AppDimensions.space10),
                Text(
                  'Chưa có bản ghi nào',
                  style: AppTextStyles.cardTitle.copyWith(
                    color: tokens.textPrimary,
                  ),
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
          ),
        ],
      ),
    );
  }
}
