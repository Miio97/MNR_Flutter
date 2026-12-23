import '../model/schedule.dart';
import 'api_exception.dart';
import 'signaling_client.dart';

/// Truy vấn bảng lịch hẹn theo ngày Việt Nam qua WSS (`SCHEDULE_VIEW`).
final class ScheduleApi {
  ScheduleApi({required this._signal});

  final SignalingClient _signal;

  /// Gửi `SCHEDULE_VIEW` với ngày tùy chọn dạng `yyyy-MM-dd` (giờ Việt Nam).
  Future<ScheduleBoard> viewSchedule({String? date}) async {
    final body = await _signal.request('SCHEDULE_VIEW', <String, dynamic>{
      if (date != null && date.isNotEmpty) 'date': date,
    }, expected: 'SCHEDULE_VIEW');
    try {
      return ScheduleBoard.fromJson(body);
    } on FormatException {
      throw const ApiException('INVALID_RESPONSE');
    } on TypeError {
      throw const ApiException('INVALID_RESPONSE');
    }
  }
}
