import 'package:material_ui/material_ui.dart';

import '../../api/api_exception.dart';
import '../../controller/schedule_controller.dart';
import '../../model/schedule.dart';
import '../components/app_button.dart';
import '../components/frosted_action_card.dart';
import '../components/room_type_selector.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';

/// Mở Frosted Glass Action Card đặt lịch họp mới (trả về `Schedule` nếu tạo thành công)
/// hoặc chỉnh sửa lịch hiện có (trả về `Schedule` đã cập nhật / bản mới).
Future<Schedule?> showScheduleFormCard({
  required BuildContext context,
  required ScheduleController controller,
  DateTime? initialDate,
  Schedule? editingSchedule,
}) {
  return showFrostedActionCard<Schedule>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _ScheduleFormCard(
      controller: controller,
      initialDate: initialDate,
      editingSchedule: editingSchedule,
    ),
  );
}

class _ScheduleFormCard extends StatefulWidget {
  final ScheduleController controller;
  final DateTime? initialDate;
  final Schedule? editingSchedule;

  const _ScheduleFormCard({
    required this.controller,
    this.initialDate,
    this.editingSchedule,
  });

  @override
  State<_ScheduleFormCard> createState() => _ScheduleFormCardState();
}

class _ScheduleFormCardState extends State<_ScheduleFormCard> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;

  late DateTime _selectedDate;
  late String _roomTypeCode;
  bool _requirePin = false;

  List<DateTime> _availableSlots = const [];
  DateTime? _selectedSlot;
  bool _loadingSlots = false;
  bool _submitting = false;
  String? _slotsError;
  String? _submitError;

  bool get _isEditing => widget.editingSchedule != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editingSchedule;
    _titleController = TextEditingController(text: editing?.title ?? '');
    _roomTypeCode = RoomTypeMeta.fromCode(editing?.roomType).code;

    if (editing != null) {
      final vnTime = ScheduleController.toVietnamTime(editing.startsAt);
      _selectedDate = DateTime(vnTime.year, vnTime.month, vnTime.day);
      _selectedSlot = editing.startsAt.toUtc();
      _requirePin = editing.hasPin;
    } else {
      final base =
          widget.initialDate ??
          widget.controller.earliestDate ??
          ScheduleController.toVietnamTime(DateTime.now().toUtc());
      _selectedDate = DateTime(base.year, base.month, base.day);
    }

    _seedCachedSlots();
    _loadSlotsFor(_selectedDate);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _seedCachedSlots() {
    final cached = widget.controller.slotsForDate(_selectedDate);
    _applySlots(cached);
  }

  void _applySlots(List<DateTime> serverSlots) {
    final combined = <DateTime>[...serverSlots];
    final editing = widget.editingSchedule;
    if (editing != null) {
      final editingDay = ScheduleController.formatVietnamDate(editing.startsAt);
      final currentDay = ScheduleController.formatCalendarDate(_selectedDate);
      if (editingDay == currentDay &&
          !combined.any((slot) => slot.isAtSameMomentAs(editing.startsAt))) {
        combined
          ..add(editing.startsAt.toUtc())
          ..sort((a, b) => a.compareTo(b));
      }
    }

    _availableSlots = List.unmodifiable(combined);
    if (_selectedSlot != null &&
        _availableSlots.any((s) => s.isAtSameMomentAs(_selectedSlot!))) {
      return;
    }
    _selectedSlot = _availableSlots.isNotEmpty ? _availableSlots.first : null;
  }

  Future<void> _loadSlotsFor(DateTime date) async {
    if (!widget.controller.canQueryServer) {
      setState(() {
        _loadingSlots = false;
        _slotsError = _availableSlots.isEmpty
            ? 'Chưa kết nối tới máy chủ để tải khung giờ trống.'
            : null;
      });
      return;
    }

    setState(() {
      _loadingSlots = true;
      _slotsError = null;
    });

    try {
      final board = await widget.controller.fetchBoardForDate(date);
      if (!mounted) return;
      final returnedDate = ScheduleController.parseVietnamDate(board.date);
      setState(() {
        if (returnedDate != null) {
          _selectedDate = returnedDate;
        }
        _applySlots(board.slots);
        _loadingSlots = false;
        _slotsError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingSlots = false;
        _slotsError = ScheduleController.messageForError(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingSlots = false;
        _slotsError = 'Không thể tải danh sách khung giờ cho ngày này.';
      });
    }
  }

  Future<void> _pickDate() async {
    if (_submitting) return;
    final todayVn = ScheduleController.toVietnamTime(DateTime.now().toUtc());
    final minDate =
        widget.controller.earliestDate ??
        DateTime(todayVn.year, todayVn.month, todayVn.day);
    final initial = _selectedDate.isBefore(minDate) ? minDate : _selectedDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: minDate,
      lastDate: DateTime(minDate.year + 2, 12, 31),
      helpText: 'Chọn ngày họp',
      cancelText: 'Hủy',
      confirmText: 'Chọn',
    );
    if (picked == null || !mounted) return;
    final normalized = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      _selectedDate = normalized;
      _selectedSlot = null;
      _submitError = null;
      _seedCachedSlots();
    });
    await _loadSlotsFor(normalized);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitError = null);

    if (!_formKey.currentState!.validate()) return;

    final startsAt = _selectedSlot;
    if (startsAt == null) {
      setState(() {
        _submitError = 'Vui lòng chọn khung giờ bắt đầu hợp lệ.';
      });
      return;
    }

    setState(() => _submitting = true);
    try {
      final title = _titleController.text.trim();
      if (_isEditing) {
        final original = widget.editingSchedule!;
        await widget.controller.editSchedule(
          joinCode: original.joinCode,
          title: title,
          startsAt: startsAt,
          roomType: _roomTypeCode,
        );
        if (!mounted) return;
        final updated = widget.controller.allMeetings.firstWhere(
          (item) => item.joinCode == original.joinCode,
          orElse: () => Schedule.fromJson({
            'joinCode': original.joinCode,
            'title': title,
            'startsAt': startsAt.toUtc().toIso8601String(),
            'reserved': original.reserved,
            'hasPin': original.hasPin,
            'roomType': _roomTypeCode,
          }),
        );
        Navigator.of(context).pop(updated);
      } else {
        final created = await widget.controller.bookSchedule(
          title: title,
          startsAt: startsAt,
          requirePin: _requirePin,
          roomType: _roomTypeCode,
        );
        if (!mounted) return;
        Navigator.of(context).pop(created);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = ScheduleController.messageForError(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = 'Không thể lưu lịch họp. Vui lòng thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fieldFill = isDark
        ? tokens.surfaceMuted.withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.85);

    return FrostedActionCard(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Tiêu đề + nút đóng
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
                      const SizedBox(height: AppDimensions.space6),
                      Text(
                        _isEditing ? 'Chỉnh sửa lịch họp' : 'Đặt lịch họp',
                        style: AppTextStyles.pageTitle.copyWith(
                          fontSize: 24,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.space4),
                      Text(
                        'Thiết lập thông tin và thời gian bắt đầu cuộc họp.',
                        style: AppTextStyles.cardSubtitle.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppDimensions.space8),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: fieldFill,
                    foregroundColor: tokens.textPrimary,
                    side: BorderSide(color: tokens.border),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 19),
                ),
              ],
            ),
            if (_submitError != null) ...[
              const SizedBox(height: AppDimensions.space14),
              _ErrorBanner(message: _submitError!),
            ],
            const SizedBox(height: AppDimensions.space16),
            // 1. Tên cuộc họp
            Text(
              'Tên cuộc họp',
              style: AppTextStyles.cardTitle.copyWith(
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: AppDimensions.space8),
            TextFormField(
              controller: _titleController,
              enabled: !_submitting,
              maxLength: 100,
              textInputAction: TextInputAction.done,
              style: AppTextStyles.body.copyWith(color: tokens.textPrimary),
              decoration: InputDecoration(
                hintText: 'Ví dụ: Họp kế hoạch sản phẩm',
                filled: true,
                fillColor: fieldFill,
                counterText: '',
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return 'Vui lòng nhập tên cuộc họp.';
                }
                if (trimmed.length > 100) {
                  return 'Tên cuộc họp tối đa 100 ký tự.';
                }
                return null;
              },
            ),
            const SizedBox(height: AppDimensions.space16),
            // 2. Ngày họp
            Text(
              'Ngày họp',
              style: AppTextStyles.cardTitle.copyWith(
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: AppDimensions.space8),
            Material(
              color: fieldFill,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
                side: BorderSide(color: tokens.border),
              ),
              child: InkWell(
                onTap: _submitting ? null : _pickDate,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.space16,
                    vertical: AppDimensions.space14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          ScheduleController.formatDisplayCalendarDate(
                            _selectedDate,
                          ),
                          style: AppTextStyles.body.copyWith(
                            color: tokens.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 19,
                        color: tokens.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppDimensions.space16),
            // 3. Loại cuộc họp (5 icon dùng chung cho tạo phòng)
            Text(
              'Loại cuộc họp',
              style: AppTextStyles.cardTitle.copyWith(
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: AppDimensions.space10),
            Container(
              padding: const EdgeInsets.all(AppDimensions.space12),
              decoration: BoxDecoration(
                color: fieldFill,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
                border: Border.all(color: tokens.border),
              ),
              child: RoomTypeSelector(
                selectedCode: _roomTypeCode,
                enabled: !_submitting,
                onSelected: (code) => setState(() => _roomTypeCode = code),
              ),
            ),
            const SizedBox(height: AppDimensions.space16),
            // 4. Thời gian bắt đầu (lấy theo mảng slots[] 15 phút từ server)
            Row(
              children: [
                Text(
                  'Thời gian bắt đầu',
                  style: AppTextStyles.cardTitle.copyWith(
                    color: tokens.textPrimary,
                  ),
                ),
                const Spacer(),
                if (_loadingSlots)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: tokens.primary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppDimensions.space8),
            _TimeSlotPicker(
              slots: _availableSlots,
              selectedSlot: _selectedSlot,
              loading: _loadingSlots,
              errorText: _slotsError,
              fillColor: fieldFill,
              enabled: !_submitting,
              onSelect: (slot) => setState(() {
                _selectedSlot = slot;
                _submitError = null;
              }),
              onRetry: () => _loadSlotsFor(_selectedDate),
            ),
            // 5. Tùy chọn có / không có mã PIN (chỉ hiện khi đặt mới)
            if (!_isEditing) ...[
              const SizedBox(height: AppDimensions.space16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.space14,
                  vertical: AppDimensions.space8,
                ),
                decoration: BoxDecoration(
                  color: fieldFill,
                  borderRadius: BorderRadius.circular(
                    AppDimensions.radiusMedium,
                  ),
                  border: Border.all(color: tokens.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: tokens.mintSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.pin_outlined,
                        size: 19,
                        color: tokens.primary,
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Yêu cầu mã PIN',
                            style: AppTextStyles.cardTitle.copyWith(
                              fontSize: 14,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _requirePin
                                ? 'Máy chủ sẽ tự sinh mã PIN cho cuộc họp'
                                : 'Không cần mã PIN khi tham gia',
                            style: AppTextStyles.caption.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _requirePin,
                      activeThumbColor: Colors.white,
                      activeTrackColor: tokens.primary,
                      onChanged: _submitting
                          ? null
                          : (value) => setState(() => _requirePin = value),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppDimensions.space20),
            AppButton(
              label: _isEditing ? 'Lưu thay đổi' : 'Tạo lịch họp',
              loading: _submitting,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeSlotPicker extends StatelessWidget {
  final List<DateTime> slots;
  final DateTime? selectedSlot;
  final bool loading;
  final String? errorText;
  final Color fillColor;
  final bool enabled;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onRetry;

  const _TimeSlotPicker({
    required this.slots,
    required this.selectedSlot,
    required this.loading,
    required this.errorText,
    required this.fillColor,
    required this.enabled,
    required this.onSelect,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);

    if (loading && slots.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppDimensions.space14),
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          border: Border.all(color: tokens.border),
        ),
        child: Text(
          'Đang tải khung giờ trống...',
          style: AppTextStyles.cardSubtitle.copyWith(
            color: tokens.textSecondary,
          ),
        ),
      );
    }

    if (slots.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppDimensions.space14),
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
          border: Border.all(color: tokens.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                errorText ?? 'Không còn khung giờ trống trong ngày này.',
                style: AppTextStyles.cardSubtitle.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
            ),
            TextButton(
              onPressed: enabled ? onRetry : null,
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    DateTime? matchedValue;
    if (selectedSlot != null) {
      for (final slot in slots) {
        if (slot.isAtSameMomentAs(selectedSlot!)) {
          matchedValue = slot;
          break;
        }
      }
    }

    return DropdownButtonFormField<DateTime>(
      key: ValueKey(
        'slot-combobox-${matchedValue?.toIso8601String() ?? 'none'}-${slots.length}',
      ),
      initialValue: matchedValue,
      isExpanded: true,
      menuMaxHeight: 240,
      dropdownColor: tokens.surface,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMedium),
      icon: Icon(
        Icons.keyboard_arrow_down_rounded,
        color: tokens.textSecondary,
      ),
      style: AppTextStyles.body.copyWith(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        filled: true,
        fillColor: fillColor,
        hintText: 'Chọn thời gian bắt đầu',
        prefixIcon: Icon(
          Icons.schedule_rounded,
          size: 19,
          color: tokens.textSecondary,
        ),
      ),
      items: [
        for (final slot in slots)
          DropdownMenuItem<DateTime>(
            value: slot,
            child: Text(
              ScheduleController.formatVietnamClock(slot),
              style: AppTextStyles.body.copyWith(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
      onChanged: enabled
          ? (value) {
              if (value != null) onSelect(value);
            }
          : null,
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppDimensions.radiusSmall),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: AppColors.error,
          ),
          const SizedBox(width: AppDimensions.space8),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.cardSubtitle.copyWith(
                color: AppColors.error,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
