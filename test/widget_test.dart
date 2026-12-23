import 'package:flutter_test/flutter_test.dart';
import 'package:mnr_flutter/main.dart';

void main() {
  testWidgets('Khởi động không cần Backend hoặc quyền thiết bị', (
    tester,
  ) async {
    await tester.pumpWidget(const MainApp());
    expect(find.text('Mini Meeting Room'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
