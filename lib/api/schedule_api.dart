import '../config.dart';
import '../model/room.dart';
import '../model/schedule.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// Giao tiếp toàn bộ 7 lệnh lịch hẹn qua WSS theo `docs/api/schedule.md`.
class ScheduleApi {
  ScheduleApi({required this._signal});

  final SignalingClient _signal;

  /// `SCHEDULE_VIEW`: lấy bảng khung giờ (`slots`) và danh sách lịch hẹn (`meetings`).
  /// [date] theo ngày lịch Việt Nam dạng `yyyy-MM-dd` (tùy chọn).
  Future<ScheduleBoard> viewSchedule({String? date}) async {
    final body = await _signal.request('SCHEDULE_VIEW', <String, dynamic>{
      if (date != null && date.isNotEmpty) 'date': date,
    }, expected: 'SCHEDULE_VIEW');
    return _parse(() => ScheduleBoard.fromJson(body));
  }

  /// `SCHEDULE_BOOK`: đặt lịch họp mới. Server tự sinh PIN khi `requirePin == true`.
  Future<Schedule> bookSchedule({
    required String title,
    required DateTime startsAt,
    required bool requirePin,
    required String roomType,
    String? requestId,
  }) async {
    final normalizedTitle = _validateTitle(title);
    final body = await _signal.request(
      'SCHEDULE_BOOK',
      <String, dynamic>{
        'title': normalizedTitle,
        'startsAt': startsAt.toUtc().toIso8601String(),
        'requirePin': requirePin,
        'roomType': roomType,
      },
      id: _resolveRequestId(requestId),
      expected: 'SCHEDULE_BOOKED',
    );
    return _parse(
      () => Schedule.fromJson(body['meeting'] as Map<String, dynamic>),
    );
  }

  /// `SCHEDULE_EDIT`: sửa lịch họp còn `reserved`, chưa đến giờ và thuộc người tạo.
  Future<void> editSchedule({
    required String joinCode,
    required String title,
    required DateTime startsAt,
    String? roomType,
    String? requestId,
  }) async {
    final normalizedCode = _validateJoinCode(joinCode);
    final normalizedTitle = _validateTitle(title);
    await _signal.request(
      'SCHEDULE_EDIT',
      <String, dynamic>{
        'joinCode': normalizedCode,
        'title': normalizedTitle,
        'startsAt': startsAt.toUtc().toIso8601String(),
        if (roomType != null && roomType.isNotEmpty) 'roomType': roomType,
      },
      id: _resolveRequestId(requestId),
      expected: 'SCHEDULE_EDITED',
    );
  }

  /// `SCHEDULE_CANCEL`: hủy lịch họp theo `joinCode`.
  Future<void> cancelSchedule({
    required String joinCode,
    String? requestId,
  }) async {
    final normalizedCode = _validateJoinCode(joinCode);
    await _signal.request(
      'SCHEDULE_CANCEL',
      <String, dynamic>{'joinCode': normalizedCode},
      id: _resolveRequestId(requestId),
      expected: 'SCHEDULE_CANCELLED',
    );
  }

  /// `SCHEDULE_OPEN`: mở phòng trong cửa sổ `startsAt <= now < startsAt + openWindowMinutes`.
  Future<Room> openSchedule({
    required String joinCode,
    String pin = '',
    String? requestId,
  }) async {
    final normalizedCode = _validateJoinCode(joinCode);
    final body = await _signal.request(
      'SCHEDULE_OPEN',
      <String, dynamic>{
        'joinCode': normalizedCode,
        if (pin.isNotEmpty) 'pin': pin,
      },
      id: _resolveRequestId(requestId),
      expected: 'SCHEDULE_OPENED',
    );
    return _parse(() => Room.fromJson(body['room'] as Map<String, dynamic>));
  }

  /// `VIEW_ROOM_PIN`: lấy mã PIN của lịch hẹn (chuỗi rỗng nếu không đặt).
  Future<String> viewRoomPin({required String joinCode}) async {
    final normalizedCode = _validateJoinCode(joinCode);
    final body = await _signal.request(
      'VIEW_ROOM_PIN',
      <String, dynamic>{'joinCode': normalizedCode},
      id: newId(),
      expected: 'ROOM_PIN',
    );
    return _parse(() {
      final pin = body['pin'];
      if (pin == null) return '';
      if (pin is! String) throw const FormatException('Invalid pin');
      return pin;
    });
  }

  /// `RESET_SCHEDULE_PIN`: đặt lại mã PIN cho lịch họp đủ điều kiện.
  Future<void> resetSchedulePin({
    required String joinCode,
    String? requestId,
  }) async {
    final normalizedCode = _validateJoinCode(joinCode);
    await _signal.request(
      'RESET_SCHEDULE_PIN',
      <String, dynamic>{'joinCode': normalizedCode},
      id: _resolveRequestId(requestId),
      expected: 'SCHEDULE_PIN_RESET',
    );
  }

  static String _validateTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty || trimmed.length > 100) {
      throw const ApiException('VALIDATION_ERROR');
    }
    return trimmed;
  }

  static String _validateJoinCode(String joinCode) {
    final trimmed = joinCode.trim();
    if (trimmed.isEmpty) {
      throw const ApiException('INVALID_REQUEST');
    }
    return trimmed;
  }

  static String _resolveRequestId(String? requestId) {
    final id = requestId ?? newId();
    if (id.length < 16 || id.length > 64) {
      throw const ApiException('INVALID_REQUEST_ID');
    }
    return id;
  }

  static T _parse<T>(T Function() parser) {
    try {
      return parser();
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    }
  }
}
