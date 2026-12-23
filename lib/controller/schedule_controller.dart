import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/connection_state.dart';
import '../api/schedule_api.dart';
import '../model/schedule.dart';
import '../services/session_service.dart';

/// Quản lý lịch hẹn ngày hôm nay (giờ Việt Nam) và cuộc họp sắp tới hiển thị trên Trang chủ.
final class ScheduleController extends ChangeNotifier {
  ScheduleController({
    required SessionService session,
    ScheduleApi? api,
    DateTime Function()? clock,
  }) : _session = session,
       _api = api ?? ScheduleApi(signal: session.signal),
       _clock = clock ?? (() => DateTime.now().toUtc()) {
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
  int? _activeUserId;
  int _generation = 0;
  bool _loading = false;
  bool _disposed = false;
  ApiException? _error;

  ScheduleBoard? get board => _board;
  int get openWindowMinutes => _board?.openWindowMinutes ?? 10;
  bool get loading => _loading;
  ApiException? get error => _error;

  /// Chuyển mốc UTC sang thời gian hiển thị theo giờ Việt Nam (`Asia/Ho_Chi_Minh`, UTC+7).
  static DateTime toVietnamTime(DateTime utc) => utc.toUtc().add(vietnamOffset);

  static String formatVietnamDate(DateTime utc) {
    final vn = toVietnamTime(utc);
    final y = vn.year.toString().padLeft(4, '0');
    final m = vn.month.toString().padLeft(2, '0');
    final d = vn.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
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

  /// Danh sách lịch họp thuộc ngày Việt Nam hiện tại (`board.date`), sắp xếp theo `startsAt`.
  List<Schedule> get todayMeetings {
    final currentBoard = _board;
    if (currentBoard == null) return const [];
    final targetDate = currentBoard.date;
    final filtered =
        currentBoard.meetings
            .where((item) => formatVietnamDate(item.startsAt) == targetDate)
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return List.unmodifiable(filtered);
  }

  /// Cuộc họp sắp tới gần nhất còn trong cửa sổ mở hoặc chưa bắt đầu.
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

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  void _onSessionChanged() {
    final userId = _session.user?.id;
    if (userId == _activeUserId) return;
    _activeUserId = userId;
    _generation++;
    _board = null;
    _loading = false;
    _error = null;
    _publish();
    if (userId != null && _session.signal.connected) {
      unawaited(refresh());
    }
  }

  void _onSignalStateChanged(ServerConnectionState state) {
    if (_disposed || !_session.signedIn) return;
    if (state == ServerConnectionState.connected) {
      unawaited(refresh());
    }
  }

  /// Tải bảng lịch hôm nay qua WSS `SCHEDULE_VIEW`.
  Future<void> refresh({String? date}) async {
    if (_disposed || !_session.signedIn || !_session.signal.connected) return;
    final generation = ++_generation;
    _loading = true;
    _error = null;
    _publish();

    try {
      final targetDate = date ?? formatVietnamDate(_clock());
      final result = await _api.viewSchedule(date: targetDate);
      if (_disposed || generation != _generation) return;
      _board = result;
      _error = null;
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

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    unawaited(_signalSub.cancel());
    super.dispose();
  }
}
