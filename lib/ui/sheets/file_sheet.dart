part of 'meeting_sheet.dart';

extension _FilePanel on _SheetState {
  _Body filePanel() {
    final busy = s.fileStates.containsValue(FileStatus.sending);
    final ids = selectedFiles
        .where((id) => s.fileStates[id] != FileStatus.simulated)
        .toSet();
    return (
      [
        InkWell(
          onTap: () {
            final file = s.addSample();
            change(() => selectedFiles.add(file.catalogKey));
            show('Đã chọn ${file.originalName}, không đọc tệp thật.');
          },
          child: Container(
            decoration: box(tint, 16, mint),
            padding: const EdgeInsets.all(16),
            child: Column(
              spacing: 8,
              children: [
                glyph('53138893', 26),
                label('Chọn tệp từ thiết bị', color: mint),
                label('Dùng tệp mẫu cục bộ', size: 12, color: muted),
              ],
            ),
          ),
        ),
        label('TỆP ĐÃ CHỌN', size: 12, color: muted),
        for (final f in s.files)
          fileItem(
            f,
            selected: ids.contains(f.catalogKey),
            status: s.fileStates[f.catalogKey],
            onTap: busy || s.fileStates[f.catalogKey] == FileStatus.simulated
                ? null
                : () => change(() {
                    if (!selectedFiles.remove(f.catalogKey)) {
                      selectedFiles.add(f.catalogKey);
                    }
                  }),
          ),
      ],
      primaryButton(
        busy ? 'Đang gửi mẫu…' : 'Gửi ${ids.length} tệp',
        busy || ids.isEmpty ? null : () => s.simulateFiles(ids),
        icon: '8dd23d1a',
      ),
    );
  }
}
