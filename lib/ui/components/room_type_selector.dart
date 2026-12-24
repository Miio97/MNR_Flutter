import 'package:material_ui/material_ui.dart';

import '../../model/room.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Siêu dữ liệu 5 loại phòng chuẩn (`MEETING`, `PERSONAL`, `SOCIAL`, `CLASSROOM`, `WEBINAR`)
/// dùng chung cho Đặt lịch họp, Chi tiết lịch họp và Tạo phòng.
@immutable
final class RoomTypeMeta {
  final String code;
  final RoomType type;
  final String label;
  final IconData icon;
  final Color color;

  const RoomTypeMeta({
    required this.code,
    required this.type,
    required this.label,
    required this.icon,
    required this.color,
  });

  static const RoomTypeMeta meeting = RoomTypeMeta(
    code: 'MEETING',
    type: RoomType.meeting,
    label: 'Họp nhóm',
    icon: Icons.groups_outlined,
    color: Color(0xFF2B82C9),
  );

  static const RoomTypeMeta personal = RoomTypeMeta(
    code: 'PERSONAL',
    type: RoomType.personal,
    label: 'Cá nhân',
    icon: Icons.lock_person_outlined,
    color: Color(0xFF0E8565),
  );

  static const RoomTypeMeta social = RoomTypeMeta(
    code: 'SOCIAL',
    type: RoomType.social,
    label: 'Giải trí',
    icon: Icons.sports_esports_outlined,
    color: Color(0xFFD94D7A),
  );

  static const RoomTypeMeta classroom = RoomTypeMeta(
    code: 'CLASSROOM',
    type: RoomType.classroom,
    label: 'Lớp học',
    icon: Icons.school_outlined,
    color: Color(0xFF7B5CE0),
  );

  static const RoomTypeMeta webinar = RoomTypeMeta(
    code: 'WEBINAR',
    type: RoomType.webinar,
    label: 'Hội thảo',
    icon: Icons.slideshow_outlined,
    color: Color(0xFFD97706),
  );

  static const List<RoomTypeMeta> all = [
    meeting,
    personal,
    social,
    classroom,
    webinar,
  ];

  static RoomTypeMeta fromCode(String? code) {
    return switch (RoomType.fromCode(code)) {
      RoomType.personal => personal,
      RoomType.social => social,
      RoomType.classroom => classroom,
      RoomType.webinar => webinar,
      RoomType.meeting || RoomType.unknown => meeting,
    };
  }
}

/// Bộ chọn 5 loại cuộc họp / loại phòng dùng chung (tiêu đề đang chọn ở trên, 5 nút icon ở dưới).
class RoomTypeSelector extends StatelessWidget {
  final String selectedCode;
  final ValueChanged<String> onSelected;
  final bool enabled;

  const RoomTypeSelector({
    super.key,
    required this.selectedCode,
    required this.onSelected,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final selectedMeta = RoomTypeMeta.fromCode(selectedCode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(selectedMeta.icon, size: 20, color: selectedMeta.color),
            const SizedBox(width: AppDimensions.space8),
            Expanded(
              child: Text(
                selectedMeta.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.cardTitle.copyWith(
                  color: tokens.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.space12),
        Row(
          children: [
            for (var i = 0; i < RoomTypeMeta.all.length; i++) ...[
              Expanded(
                child: _RoomTypeIconOption(
                  meta: RoomTypeMeta.all[i],
                  selected: RoomTypeMeta.all[i].code == selectedMeta.code,
                  enabled: enabled,
                  onTap: () => onSelected(RoomTypeMeta.all[i].code),
                ),
              ),
              if (i < RoomTypeMeta.all.length - 1)
                const SizedBox(width: AppDimensions.space8),
            ],
          ],
        ),
      ],
    );
  }
}

class _RoomTypeIconOption extends StatelessWidget {
  final RoomTypeMeta meta;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _RoomTypeIconOption({
    required this.meta,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);

    return Tooltip(
      message: meta.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 46,
            decoration: BoxDecoration(
              color: selected ? tokens.mintSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
              border: Border.all(
                color: selected ? tokens.primary : Colors.transparent,
                width: 1.5,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              meta.icon,
              size: 24,
              color: enabled ? meta.color : meta.color.withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
    );
  }
}
