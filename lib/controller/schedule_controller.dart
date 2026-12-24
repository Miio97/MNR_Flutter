import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/connection_state.dart';
import '../api/schedule_api.dart';
import '../model/room.dart';
import '../model/schedule.dart';
import '../services/session_service.dart';

/// Quản lý toàn bộ nghiệp vụ lịch hẹn cho cả Trang chủ và tab Lịch (theo `docs/api/schedule.md`).
final class ScheduleController extends ChangeNotifier {
  ScheduleController({
    required SessionService session,
    ScheduleApi? api,
    DateTime Function()? clock,
  }) : _session = session,
       _api = api ?? ScheduleApi(signal: session.signal),
       _clock = clock ?? (() => DateTime.now().toUtc()) {
    final todayVn = toVietnamTime(_clock());
    _selectedDate = DateTime(todayVn.year, todayVn.month, todayVn.day);
    _session.addListener(_onSessionChanged);
    _signalSub = _session.signal.states.listen(_onSignalStateChanged);
    _onSessionChanged();
  }

  static const Duration vietnamOffset = Duration(hours: 7);

  final SessionService _session;
  final ScheduleApi _api;
  final DateTime Function() _clock;
  late final StreamSubscription<ServerConnectionState> _signalSub;

  ScheduleBoard? _board;
  List<Schedule> _meetings = const [];
  Set<String> _meetingDates = const <String>{};
  final Map<String, ScheduleBoard> _boardsByDate = <String, ScheduleBoard>{};
  late DateTime _selectedDate;

  int? _activeUserId;
  int _generation = 0;
  bool _loading = false;
  bool _submitting = false;
  bool _disposed = false;
  ApiException? _error;

  ScheduleBoard? get board =>
      _boardsByDate[formatVietnamDate(_clock())] ?? _board;
  List<Schedule> get allMeetings => _meetings;
  DateTime get selectedDate => _selectedDate;
  String? get earliestDateString => _board?.earliestDate;
  DateTime? get earliestDate =>
      earliestDateString == null ? null : parseVietnamDate(earliestDateString!);
  int get openWindowMinutes => _board?.openWindowMinutes ?? 10;
  bool get loading => _loading;
  bool get submitting => _submitting;
  ApiException? get error => _error;
  bool get canQueryServer => _session.signedIn && _session.signal.connected;

  /// Chuyển mốc UTC sang thời gian hiển thị theo giờ Việt Nam (`Asia/Ho_Chi_Minh`, UTC+7).
  static DateTime toVietnamTime(DateTime utc) => utc.toUtc().add(vietnamOffset);

  /// Định dạng một ngày lịch (`year, month, day`) sang chuỗi `yyyy-MM-dd`.
  static String formatCalendarDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Phân tích chuỗi `yyyy-MM-dd` từ server thành `DateTime(year, month, day)`.
  static DateTime? parseVietnamDate(String value) {
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static String formatVietnamDate(DateTime utc) {
    return formatCalendarDate(toVietnamTime(utc));
  }

  static String formatVietnamClock(DateTime utc) {
    final vn = toVietnamTime(utc);
    final hh = vn.hour.toString().padLeft(2, '0');
    final mm = vn.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  static String formatVietnamDayMonth(DateTime utc) {
    final vn = toVietnamTime(utc);
    final dd = vn.day.toString().padLeft(2, '0');
    final mm = vn.month.toString().padLeft(2, '0');
    return '$dd/$mm';
  }

  static String formatVietnamFullDate(DateTime utc) {
    final vn = toVietnamTime(utc);
    final dd = vn.day.toString().padLeft(2, '0');
    final mm = vn.month.toString().padLeft(2, '0');
    final yyyy = vn.year.toString().padLeft(4, '0');
    return '$dd/$mm/$yyyy';
  }

  static String formatDisplayCalendarDate(DateTime date) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final yyyy = date.year.toString().padLeft(4, '0');
    return '$dd/$mm/$yyyy';
  }

  /// Ánh xạ mã lỗi lịch hẹn trong `docs/api/schedule.md` sang thông báo tiếng Việt rõ ràng.
  static String messageForError(Object error) {
    if (error is! ApiException) {
      return 'Không thể thực hiện thao tác lịch hẹn. Vui lòng thử lại.';
    }
    return switch (error.code) {
      'SCHEDULE_EMAIL_REQUIRED' =>
        'Tài khoản cần xác minh email trước khi đặt lịch họp.',
      'SCHEDULE_SLOT_UNAVAILABLE' =>
        'Khung giờ đã chọn không còn khả dụng. Vui lòng chọn khung giờ khác.',
      'SCHEDULE_TIME_CONFLICT' =>
        'Bạn đã có một cuộc họp khác trùng khung giờ này.',
      'SCHEDULE_TOO_EARLY' => 'Chưa đến thời điểm cho phép mở cuộc họp này.',
      'SCHEDULE_EXPIRED' => 'Đã quá cửa sổ thời gian mở cuộc họp này.',
      'SCHEDULE_ALREADY_OPENED' => 'Cuộc họp này đã được mở trước đó.',
      'WRONG_PIN' => 'Mã PIN không chính xác.',
      'PIN_ALREADY_SET' => 'Lịch họp này đã có mã PIN từ trước.',
      'SCHEDULE_SCHEMA_REQUIRED' =>
        'Hệ thống lịch hẹn chưa sẵn sàng. Vui lòng báo quản trị viên.',
      'VALIDATION_ERROR' =>
        'Tên cuộc họp phải từ 1 đến 100 ký tự và có khung giờ hợp lệ.',
      'AUTH_REQUIRED' || 'SESSION_INVALID' || 'SESSION_EXPIRED' =>
        'Phiên đăng nhập không hợp lệ. Vui lòng đăng nhập lại.',
      'CONNECTION_CLOSED' =>
        'Chưa kết nối tới máy chủ thời gian thực. Vui lòng thử lại.',
      'TIMEOUT' || 'NETWORK_ERROR' =>
        'Mất kết nối mạng hoặc quá thời gian phản hồi. Vui lòng thử lại.',
      _ =>
        error.message.isNotEmpty
            ? error.message
            : 'Không thể xử lý lịch hẹn (${error.code}).',
    };
  }

  /// Danh sách khung giờ (`slots`) đã tải của một ngày lịch Việt Nam `yyyy-MM-dd`.
  List<DateTime> slotsForDate(DateTime date) {
    return _boardsByDate[formatCalendarDate(date)]?.slots ?? const [];
  }

  /// Kiểm tra một ngày trên lịch tháng có lịch họp nào hay không (vẽ chấm xanh lá).
  bool hasMeetingsOnDate(DateTime date) {
    return _meetingDates.contains(formatCalendarDate(date));
  }

  /// Lấy toàn bộ lịch họp của một ngày lịch (`year, month, day`), sắp xếp theo `startsAt`.
  List<Schedule> meetingsOnDate(DateTime date) => meetingsForDate(date);

  List<Schedule> meetingsForDate(DateTime date) =>
      meetingsForDateKey(formatCalendarDate(date));

  List<Schedule> meetingsForDateKey(String dateKey) {
    return List.unmodifiable(
      _meetings.where((item) => formatVietnamDate(item.startsAt) == dateKey),
    );
  }

  /// Toàn bộ lịch họp của ngày đang được chọn trên lịch tháng.
  List<Schedule> get selectedDateMeetings => meetingsOnDate(_selectedDate);

  /// Danh sách lịch họp thuộc ngày hôm nay (theo giờ Việt Nam).
  List<Schedule> get todayMeetings =>
      meetingsForDateKey(formatVietnamDate(_clock()));

  /// Cuộc họp sắp tới gần nhất trong hôm nay còn chưa hết cửa sổ mở.
  Schedule? get upcomingMeeting {
    final nowUtc = _clock().toUtc();
    final window = Duration(minutes: openWindowMinutes);
    for (final meeting in todayMeetings) {
      if (nowUtc.isBefore(meeting.startsAt.add(window))) {
        return meeting;
      }
    }
    return null;
  }

  /// Chỉ cho phép sửa hoặc hủy khi lịch vẫn `reserved` và chưa tới giờ bắt đầu.
  bool canModify(Schedule schedule) {
    return schedule.reserved && _clock().toUtc().isBefore(schedule.startsAt);
  }

  /// Kiểm tra lịch có đang nằm trong cửa sổ mở lần đầu hay không.
  bool isInOpenWindow(Schedule schedule) {
    return schedule.isInOpenWindow(_clock().toUtc(), openWindowMinutes);
  }

  /// Nhãn đếm ngược / trạng thái mở cho một lịch hẹn theo thời gian thực.
  String statusLabelFor(Schedule schedule) {
    final nowUtc = _clock().toUtc();
    if (schedule.isInOpenWindow(nowUtc, openWindowMinutes)) {
      return 'Đang mở phòng';
    }
    final remaining = schedule.startsAt.difference(nowUtc);
    if (remaining.isNegative) {
      return 'Đã quá giờ mở';
    }
    if (remaining.inMinutes < 1) {
      return 'Sắp bắt đầu';
    }
    if (remaining.inMinutes < 60) {
      return 'Còn ${remaining.inMinutes} phút';
    }
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes % 60;
    return minutes == 0 ? 'Còn $hours giờ' : 'Còn ${hours}g ${minutes}p';
  }

  /// Chọn một ngày trên lịch tháng và đồng bộ bảng khung giờ của ngày đó.
  void selectDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    _selectedDate = normalized;
    _publish();
    if (canQueryServer) {
      unawaited(refresh(date: formatCalendarDate(normalized)));
    }
  }

  /// Áp dụng dữ liệu `ScheduleBoard` vào state (dùng cho kết quả server và kiểm thử).
  void applyBoard(ScheduleBoard result) {
    if (_disposed) return;
    _board = result;
    _boardsByDate[result.date] = result;
    // Giữ các ngày đã tải nếu phản hồi chỉ chứa lịch của ngày đang xem.
    final refreshedDates = {
      result.date,
      ...result.meetings.map((item) => formatVietnamDate(item.startsAt)),
    };
    final codes = result.meetings.map((item) => item.joinCode).toSet();
    _setMeetings([
      for (final item in _meetings)
        if (_boardsByDate.containsKey(formatVietnamDate(item.startsAt)) &&
            !refreshedDates.contains(formatVietnamDate(item.startsAt)) &&
            !codes.contains(item.joinCode))
          item,
      ...result.meetings,
    ]);
    _error = null;
    _publish();
  }

  void _setMeetings(List<Schedule> items) {
    final sorted = List<Schedule>.from(items)
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    _meetings = List.unmodifiable(sorted);
    _meetingDates = Set<String>.unmodifiable(
      sorted.map((item) => formatVietnamDate(item.startsAt)),
    );
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _onSessionChanged() {
    final userId = _session.user?.id;
    if (userId == _activeUserId) return;
    _activeUserId = userId;
    _generation++;
    _board = null;
    _meetings = const [];
    _meetingDates = const <String>{};
    _boardsByDate.clear();
    _loading = false;
    _submitting = false;
    _error = null;
    final todayVn = toVietnamTime(_clock());
    _selectedDate = DateTime(todayVn.year, todayVn.month, todayVn.day);
    _publish();
    if (userId != null && _session.signal.connected) {
      unawaited(refresh());
    }
  }

  void _onSignalStateChanged(ServerConnectionState state) {
    if (_disposed || !_session.signedIn) return;
    if (state == ServerConnectionState.connected) {
      unawaited(refresh(date: formatCalendarDate(_selectedDate)));
    }
  }

  /// Tải bảng lịch theo ngày Việt Nam `yyyy-MM-dd` (mặc định là ngày đang chọn).
  Future<void> refresh({String? date}) async {
    if (_disposed || !canQueryServer) return;
    final generation = ++_generation;
    _loading = true;
    _error = null;
    _publish();

    try {
      final targetDate = date ?? formatCalendarDate(_selectedDate);
      final result = await _api.viewSchedule(date: targetDate);
      if (_disposed || generation != _generation) return;
      applyBoard(result);
    } on ApiException catch (e) {
      if (_disposed || generation != _generation) return;
      _error = e;
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _error = const ApiException('INVALID_RESPONSE');
    } finally {
      if (!_disposed && generation == _generation) {
        _loading = false;
        _publish();
      }
    }
  }

  /// Tải trực tiếp `ScheduleBoard` cho form đặt/sửa lịch để lấy đúng `slots[]` và `earliestDate`.
  Future<ScheduleBoard> fetchBoardForDate(DateTime date) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    if (!canQueryServer) throw const ApiException('CONNECTION_CLOSED');
    final generation = _generation;
    final result = await _api.viewSchedule(date: formatCalendarDate(date));
    if (!_disposed && generation == _generation) {
      applyBoard(result);
    }
    return result;
  }

  /// Đặt lịch họp mới (`SCHEDULE_BOOK`), cập nhật ngày đang chọn và tải lại bảng lịch.
  Future<Schedule> bookSchedule({
    required String title,
    required DateTime startsAt,
    required bool requirePin,
    required String roomType,
    String? requestId,
  }) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    _submitting = true;
    _error = null;
    _publish();

    try {
      final created = await _api.bookSchedule(
        title: title,
        startsAt: startsAt,
        requirePin: requirePin,
        roomType: roomType,
        requestId: requestId,
      );
      if (_disposed) return created;
      // Cập nhật lạc quan ngay vào danh sách, sau đó đồng bộ lại từ server.
      final updated = [
        ..._meetings.where((item) => item.joinCode != created.joinCode),
        created,
      ];
      _setMeetings(updated);
      final vnDay = toVietnamTime(created.startsAt);
      _selectedDate = DateTime(vnDay.year, vnDay.month, vnDay.day);
      _publish();
      await refresh(date: formatCalendarDate(_selectedDate));
      return created;
    } on ApiException catch (e) {
      _error = e;
      rethrow;
    } finally {
      if (!_disposed) {
        _submitting = false;
        _publish();
      }
    }
  }

  /// Sửa lịch họp (`SCHEDULE_EDIT`) và tải lại bảng lịch.
  Future<void> editSchedule({
    required String joinCode,
    required String title,
    required DateTime startsAt,
    String? roomType,
    String? requestId,
  }) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    _submitting = true;
    _error = null;
    _publish();

    try {
      await _api.editSchedule(
        joinCode: joinCode,
        title: title,
        startsAt: startsAt,
        roomType: roomType,
        requestId: requestId,
      );
      if (_disposed) return;
      final vnDay = toVietnamTime(startsAt);
      _selectedDate = DateTime(vnDay.year, vnDay.month, vnDay.day);
      await refresh(date: formatCalendarDate(_selectedDate));
    } on ApiException catch (e) {
      _error = e;
      rethrow;
    } finally {
      if (!_disposed) {
        _submitting = false;
        _publish();
      }
    }
  }

  /// Hủy lịch họp (`SCHEDULE_CANCEL`) và tải lại bảng lịch.
  Future<void> cancelSchedule({
    required String joinCode,
    String? requestId,
  }) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    _submitting = true;
    _error = null;
    _publish();

    try {
      await _api.cancelSchedule(joinCode: joinCode, requestId: requestId);
      if (_disposed) return;
      _setMeetings(
        _meetings.where((item) => item.joinCode != joinCode).toList(),
      );
      _publish();
      await refresh(date: formatCalendarDate(_selectedDate));
    } on ApiException catch (e) {
      _error = e;
      rethrow;
    } finally {
      if (!_disposed) {
        _submitting = false;
        _publish();
      }
    }
  }

  /// Lấy mã PIN của lịch hẹn qua WSS `VIEW_ROOM_PIN`.
  Future<String> viewRoomPin(String joinCode) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    return _api.viewRoomPin(joinCode: joinCode);
  }

  /// Đặt lại mã PIN cho lịch họp đủ điều kiện (`RESET_SCHEDULE_PIN`).
  Future<void> resetSchedulePin(String joinCode, {String? requestId}) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    await _api.resetSchedulePin(joinCode: joinCode, requestId: requestId);
    await refresh(date: formatCalendarDate(_selectedDate));
  }

  /// Mở phòng họp đã đặt lịch (`SCHEDULE_OPEN`).
  Future<Room> openSchedule({
    required String joinCode,
    String pin = '',
    String? requestId,
  }) async {
    if (_disposed) throw const ApiException('CONNECTION_CLOSED');
    return _api.openSchedule(
      joinCode: joinCode,
      pin: pin,
      requestId: requestId,
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    unawaited(_signalSub.cancel());
    super.dispose();
  }
}
