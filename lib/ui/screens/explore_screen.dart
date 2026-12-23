import 'package:material_ui/material_ui.dart';

import '../components/app_button.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

enum _ExploreCategory {
  filter('Bộ lọc', 'Bộ lọc camera', 'Thử màu sắc trước khi bật camera.'),
  background(
    'Hình nền',
    'Hình nền ảo',
    'Chọn không gian phía sau trước khi vào phòng.',
  ),
  sticker(
    'Nhãn dán',
    'Nhãn dán tương tác',
    'Xem trước nhãn dán hiển thị trên khung hình.',
  );

  final String chipLabel;
  final String headline;
  final String subtitle;

  const _ExploreCategory(this.chipLabel, this.headline, this.subtitle);
}

/// Tab Khám phá: giữ khung 3 danh mục khớp `docs/api/effect.md` ở trạng thái trống,
/// sẵn sàng nối `EffectController` và `EffectService`.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  _ExploreCategory _selectedCategory = _ExploreCategory.filter;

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
            'KHÁM PHÁ',
            style: AppTextStyles.overline.copyWith(color: tokens.primary),
          ),
          const SizedBox(height: AppDimensions.space8),
          Text(
            _selectedCategory.headline,
            style: AppTextStyles.pageTitle.copyWith(color: tokens.textPrimary),
          ),
          const SizedBox(height: AppDimensions.space8),
          Text(
            _selectedCategory.subtitle,
            style: AppTextStyles.body.copyWith(color: tokens.textSecondary),
          ),
          const SizedBox(height: AppDimensions.space16),
          Row(
            children: [
              for (var i = 0; i < _ExploreCategory.values.length; i++) ...[
                Expanded(
                  child: _CategoryChip(
                    label: _ExploreCategory.values[i].chipLabel,
                    selected: _selectedCategory == _ExploreCategory.values[i],
                    onTap: () => setState(
                      () => _selectedCategory = _ExploreCategory.values[i],
                    ),
                  ),
                ),
                if (i < _ExploreCategory.values.length - 1)
                  const SizedBox(width: AppDimensions.space8),
              ],
            ],
          ),
          const SizedBox(height: AppDimensions.space16),
          Container(
            padding: const EdgeInsets.all(AppDimensions.space14),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              children: [
                Container(
                  height: 210,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: tokens.surfaceMuted,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusMedium,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.auto_awesome_outlined,
                        size: 36,
                        color: tokens.primary,
                      ),
                      const SizedBox(height: AppDimensions.space10),
                      Text(
                        'Chưa có dữ liệu hiệu ứng',
                        style: AppTextStyles.cardTitle.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.space4),
                      Text(
                        'Danh mục ${_selectedCategory.chipLabel.toLowerCase()} sẽ đồng bộ từ máy chủ.',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.cardSubtitle.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppDimensions.space12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'Xem trước',
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.cardTitle.copyWith(
                          color: tokens.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space8),
                    Flexible(
                      child: Text(
                        'Chỉ bạn nhìn thấy',
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.cardSubtitle.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space20),
          AppButton(label: 'Áp dụng', onPressed: null),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);

    return Material(
      color: selected ? tokens.mintSoft : tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        side: BorderSide(color: selected ? tokens.mintBorder : tokens.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.chip.copyWith(
                color: selected ? tokens.primary : tokens.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
