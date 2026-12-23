import 'package:material_ui/material_ui.dart';

import '../../controller/schedule_controller.dart';
import '../components/app_button.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Tab Lịch: khung lịch tháng tương tác ở trạng thái trống, sẵn sàng nối nhóm Lịch hẹn.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  static const List<String> _weekdays = [
    'T2',
    'T3',
    'T4',
    'T5',
    'T6',
    'T7',
    'CN',
  ];

  late DateTime _displayedMonth;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final todayVn = ScheduleController.toVietnamTime(DateTime.now().toUtc());
    _selectedDate = DateTime(todayVn.year, todayVn.month, todayVn.day);
    _displayedMonth = DateTime(todayVn.year, todayVn.month, 1);
  }

  void _changeMonth(int delta) {
    setState(() {
      _displayedMonth = DateTime(
        _displayedMonth.year,
        _displayedMonth.month + delta,
        1,
      );
    });
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<DateTime> _buildCalendarDays(DateTime month) {
    final firstDay = DateTime(month.year, month.month, 1);
    final leadingDays = firstDay.weekday - DateTime.monday;
    final gridStart = firstDay.subtract(Duration(days: leadingDays));
    return List<DateTime>.generate(
      42,
      (index) =>
          DateTime(gridStart.year, gridStart.month, gridStart.day + index),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final days = _buildCalendarDays(_displayedMonth);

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
            'LỊCH HỌP',
            style: AppTextStyles.overline.copyWith(color: tokens.primary),
          ),
          const SizedBox(height: AppDimensions.space8),
          Text(
            'Lịch tháng',
            style: AppTextStyles.pageTitle.copyWith(color: tokens.textPrimary),
          ),
          const SizedBox(height: AppDimensions.space8),
          Text(
            'Theo dõi lịch và chuẩn bị cho các cuộc họp sắp tới.',
            style: AppTextStyles.body.copyWith(color: tokens.textSecondary),
          ),
          const SizedBox(height: AppDimensions.space16),
          Container(
            padding: const EdgeInsets.all(AppDimensions.space16),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusLarge),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    _MonthNavButton(
                      icon: Icons.chevron_left_rounded,
                      onTap: () => _changeMonth(-1),
                    ),
                    Expanded(
                      child: Text(
                        'Tháng ${_displayedMonth.month}, ${_displayedMonth.year}',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.sectionTitle.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    _MonthNavButton(
                      icon: Icons.chevron_right_rounded,
                      onTap: () => _changeMonth(1),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.space16),
                Row(
                  children: [
                    for (final dayName in _weekdays)
                      Expanded(
                        child: Center(
                          child: Text(
                            dayName,
                            style: AppTextStyles.caption.copyWith(
                              color: tokens.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppDimensions.space10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: days.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 4,
                    mainAxisExtent: 42,
                  ),
                  itemBuilder: (context, index) {
                    final date = days[index];
                    final inMonth = date.month == _displayedMonth.month;
                    final isSelected = _isSameDay(date, _selectedDate);

                    return InkWell(
                      onTap: () {
                        setState(() {
                          _selectedDate = date;
                          if (!inMonth) {
                            _displayedMonth = DateTime(
                              date.year,
                              date.month,
                              1,
                            );
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? tokens.primary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${date.day}',
                          style: AppTextStyles.body.copyWith(
                            fontSize: 13.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? Colors.white
                                : inMonth
                                ? tokens.textPrimary
                                : tokens.textSecondary.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space16),
          Container(
            padding: const EdgeInsets.all(AppDimensions.space16),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
              border: Border.all(color: tokens.border),
            ),
            child: Row(
              children: [
                Container(
                  width: AppDimensions.iconTileSize,
                  height: AppDimensions.iconTileSize,
                  decoration: BoxDecoration(
                    color: tokens.mintSoft,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusMedium,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.event_available_outlined,
                    color: tokens.primary,
                  ),
                ),
                const SizedBox(width: AppDimensions.space14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chưa có lịch họp',
                        style: AppTextStyles.cardTitle.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.space4),
                      Text(
                        'Ngày ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year} hiện đang trống.',
                        style: AppTextStyles.cardSubtitle.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space16),
          AppButton(
            label: 'Đặt lịch họp',
            onPressed: () => _showMessage(
              'Đặt lịch họp cho ngày ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year} (tính năng đang kết nối)',
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthNavButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _MonthNavButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: tokens.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: tokens.primary, size: 22),
        ),
      ),
    );
  }
}
