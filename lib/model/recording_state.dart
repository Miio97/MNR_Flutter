/// Toàn bộ quyền và trạng thái ghi trong một phòng. Revision này độc lập
/// với revision danh sách thành viên và phiên chơi.
final class RecordingState {
  const RecordingState._({
    required this.revision,
    required this.catchUpEpoch,
    required this.requested,
    required this.allowed,
    required this.active,
    required this.paused,
  });

  final int revision;
  // Null on legacy or inconsistent snapshots. Never infer this from MP4 permissions.
  final int? catchUpEpoch;
  final Set<String> requested, allowed, active, paused;

  factory RecordingState.fromJson(Map<String, dynamic> json) {
    const invalid = FormatException('Invalid recording snapshot');
    final revision = json['revision'];
    if (revision is! int || revision < 0) throw invalid;

    Set<String> members(String key) {
      final raw = json[key];
      if (raw is! List) throw invalid;
      final ids = <String>{};
      for (final id in raw) {
        if (id is! String || id.isEmpty || id.length > 96 || !ids.add(id)) {
          throw invalid;
        }
      }
      return Set.unmodifiable(ids);
    }

    final active = members('active');
    final epoch = json['catchUpEpoch'];
    final paused = members('paused');
    if (active.any(paused.contains)) throw invalid;
    return RecordingState._(
      revision: revision,
      catchUpEpoch: epoch is int && epoch >= 0 && json['catchUp'] == epoch.isOdd
          ? epoch
          : null,
      requested: members('requested'),
      allowed: members('allowed'),
      active: active,
      paused: paused,
    );
  }
}
