import 'package:material_ui/material_ui.dart';

import '../../controller/schedule_controller.dart';
import '../../main.dart';
import '../../model/schedule.dart';
import '../components/app_button.dart';
import '../components/room_type_selector.dart';
import '../components/schedule_card.dart';
import '../dialogs/schedule_detail_dialog.dart';
import '../dialogs/schedule_form_dialog.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'meeting_entry.dart';

/// Tab Lịch: lịch tháng có chấm xanh lá đánh dấu ngày có lịch, xem toàn bộ lịch theo ngày,
/// nút Đặt lịch góc trên bên phải + nút Đặt lịch họp phía dưới mở Frosted Glass Action Card.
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
  bool _monthInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_monthInitialized) {
      final selected = HomeScope.of(context).schedule.selectedDate;
      _displayedMonth = DateTime(selected.year, selected.month, 1);
      _monthInitialized = true;
    }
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
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingDays = firstDay.weekday - DateTime.monday;
    final totalCells = ((leadingDays + daysInMonth) / 7).ceil() * 7;
    final gridStart = firstDay.subtract(Duration(days: leadingDays));
    return List<DateTime>.generate(
      totalCells,
      (index) =>
          DateTime(gridStart.year, gridStart.month, gridStart.day + index),
    );
  }

  Future<void> _openBookSchedule(ScheduleController controller) async {
    final created = await showScheduleFormCard(
      context: context,
      controller: controller,
      initialDate: controller.selectedDate,
    );
    if (created == null || !mounted) return;
    final vnDay = ScheduleController.toVietnamTime(created.startsAt);
    setState(() {
      _displayedMonth = DateTime(vnDay.year, vnDay.month, 1);
    });
    await showScheduleDetailCard(
      context: context,
      controller: controller,
      schedule: created,
    );
  }

  Future<void> _openDetail(
    ScheduleController controller,
    Schedule schedule,
  ) async {
    await showScheduleDetailCard(
      context: context,
      controller: controller,
      schedule: schedule,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final controller = HomeScope.of(context).schedule;

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final selectedDate = controller.selectedDate;
          final days = _buildCalendarDays(_displayedMonth);
          final daySchedules = controller.meetingsForDate(selectedDate);

          return RefreshIndicator(
            color: tokens.primary,
            onRefresh: () => controller.refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.screenPadding,
                AppDimensions.space16,
                AppDimensions.screenPadding,
                AppDimensions.scrollBottomInset,
              ),
              children: [
                // Tiêu đề + nút đặt lịch góc trên bên phải
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LỊCH HỌP',
                            style: AppTextStyles.overline.copyWith(
                              color: tokens.primary,
                            ),
                          ),
                          const SizedBox(height: AppDimensions.space8),
                          Text(
                            'Lịch tháng',
                            style: AppTextStyles.pageTitle.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space10),
                    _TopBookButton(onTap: () => _openBookSchedule(controller)),
                  ],
                ),
                const SizedBox(height: AppDimensions.space8),
                Text(
                  'Theo dõi lịch và chuẩn bị cho các cuộc họp sắp tới.',
                  style: AppTextStyles.body.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: AppDimensions.space16),
                // Thẻ lịch tháng có chấm xanh lá dưới từng ngày có lịch
                Container(
                  padding: const EdgeInsets.all(AppDimensions.space16),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusLarge,
                    ),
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
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: days.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                              mainAxisSpacing: 6,
                              crossAxisSpacing: 4,
                              mainAxisExtent: 44,
                            ),
                        itemBuilder: (context, index) {
                          final date = days[index];
                          final inMonth = date.month == _displayedMonth.month;
                          final isSelected = _isSameDay(date, selectedDate);
                          final hasMeetings = controller.hasMeetingsOnDate(
                            date,
                          );

                          return InkWell(
                            onTap: () {
                              controller.selectDate(date);
                              if (!inMonth) {
                                setState(() {
                                  _displayedMonth = DateTime(
                                    date.year,
                                    date.month,
                                    1,
                                  );
                                });
                              }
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
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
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
                                          : tokens.textSecondary.withValues(
                                              alpha: 0.45,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  if (hasMeetings)
                                    Container(
                                      key: ValueKey(
                                        'schedule-dot-${ScheduleController.formatCalendarDate(date)}',
                                      ),
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isSelected
                                            ? Colors.white
                                            : tokens.primary,
                                      ),
                                    )
                                  else
                                    const SizedBox(height: 5),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppDimensions.space16),
                // Danh sách tất cả lịch họp của ngày đang chọn
                if (controller.loading && daySchedules.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.space16,
                      vertical: AppDimensions.space20,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusCard,
                      ),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: tokens.primary,
                          ),
                        ),
                        const SizedBox(width: AppDimensions.space12),
                        Text(
                          'Đang tải lịch họp...',
                          style: AppTextStyles.cardSubtitle.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (daySchedules.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(AppDimensions.space16),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusCard,
                      ),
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
                                'Ngày ${ScheduleController.formatDisplayCalendarDate(selectedDate)} hiện đang trống.',
                                style: AppTextStyles.cardSubtitle.copyWith(
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (var i = 0; i < daySchedules.length; i++) ...[
                    Row(
                      children: [
                        Expanded(
                          child: ScheduleCard(
                            schedule: daySchedules[i],
                            icon: RoomTypeMeta.fromCode(
                              daySchedules[i].roomType,
                            ).icon,
                            onTap: () =>
                                _openDetail(controller, daySchedules[i]),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Xem trước camera',
                          icon: const Icon(Icons.videocam_outlined),
                          onPressed: () => openMeetingLobby(
                            context,
                            schedule: daySchedules[i],
                          ),
                        ),
                      ],
                    ),
                    if (i < daySchedules.length - 1)
                      const SizedBox(height: AppDimensions.cardGap),
                  ],
                const SizedBox(height: AppDimensions.space16),
                AppButton(
                  label: 'Đặt lịch họp',
                  onPressed: () => _openBookSchedule(controller),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TopBookButton extends StatelessWidget {
  final VoidCallback onTap;

  const _TopBookButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    return Tooltip(
      message: 'Đặt lịch họp',
      child: Material(
        color: tokens.mintSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          side: BorderSide(color: tokens.mintBorder),
        ),
        child: InkWell(
          key: const Key('schedule-top-book-button'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, size: 19, color: tokens.primary),
                const SizedBox(width: 4),
                Text(
                  'Đặt lịch',
                  style: AppTextStyles.chip.copyWith(
                    fontSize: 13,
                    color: tokens.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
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
