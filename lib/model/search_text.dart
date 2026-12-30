/// Search Vietnamese names and messages with or without tone marks.
String searchText(String value) {
  const groups = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  final result = StringBuffer();
  for (final char in value.trim().toLowerCase().split('')) {
    if (char.codeUnitAt(0) < 128) {
      result.write(char);
      continue;
    }
    if (char.codeUnitAt(0) >= 0x300 && char.codeUnitAt(0) <= 0x36f) continue;
    result.write(
      groups.keys.firstWhere(
        (key) => groups[key]!.contains(char),
        orElse: () => char,
      ),
    );
  }
  return result.toString();
}
