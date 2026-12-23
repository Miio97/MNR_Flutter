/// Lịch hẹn do Java cấp. Không có giờ kết thúc hoặc PIN thô.
final class Schedule {
  final String joinCode;
  final String title;
  final DateTime startsAt;
  final bool reserved;
  final bool hasPin;
  final String? roomType;

  Schedule.fromJson(Map<String, dynamic> json)
    : joinCode = json['joinCode'] as String,
      title = json['title'] as String,
      startsAt = DateTime.parse(json['startsAt'] as String).toUtc(),
      reserved = json['reserved'] as bool,
      hasPin = json['hasPin'] as bool,
      roomType = json['roomType'] as String?;

  Map<String, dynamic> toJson() => {
    'joinCode': joinCode,
    'title': title,
    'startsAt': startsAt.toIso8601String(),
    'reserved': reserved,
    'hasPin': hasPin,
    'roomType': ?roomType,
  };

  /// Cửa sổ thời gian mở theo lịch, server vẫn quyết định quyền mở.
  bool isInOpenWindow(DateTime now, int openWindowMinutes) =>
      !now.isBefore(startsAt) &&
      now.isBefore(startsAt.add(Duration(minutes: openWindowMinutes)));
}

/// SCHEDULE_VIEW. Giữ ngày lịch theo Asia/Ho_Chi_Minh, các thời điểm ở UTC.
final class ScheduleBoard {
  final String date;
  final String earliestDate;
  final int openWindowMinutes;
  final List<DateTime> slots;
  final List<Schedule> meetings;

  ScheduleBoard.fromJson(Map<String, dynamic> json)
    : date = json['date'] as String,
      earliestDate = json['earliestDate'] as String,
      openWindowMinutes = switch (json['openWindowMinutes']) {
        final int minutes when minutes > 0 => minutes,
        _ => 10, // Tương thích ScheduledMeeting.Board trong cache cũ.
      },
      slots = List.unmodifiable(
        (json['slots'] as List).cast<String>().map(
          (value) => DateTime.parse(value).toUtc(),
        ),
      ),
      meetings = List.unmodifiable(
        (json['meetings'] as List).cast<Map<String, dynamic>>().map(
          Schedule.fromJson,
        ),
      );

  Map<String, dynamic> toJson() => {
    'date': date,
    'earliestDate': earliestDate,
    'openWindowMinutes': openWindowMinutes,
    'slots': slots.map((slot) => slot.toIso8601String()).toList(),
    'meetings': meetings.map((meeting) => meeting.toJson()).toList(),
  };
}
