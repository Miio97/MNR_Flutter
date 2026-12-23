import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/main.dart';
import 'package:mnr_flutter/ui/screens/schedule_screen.dart';

void main() {
  testWidgets(
    'Khởi động Trang chủ không mock data, điều hướng 5 tab và đổi giao diện',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MainApp());
      await tester.pumpAndSettle();

      // 1. Tab Trang chủ ở trạng thái chưa đăng nhập (không mock data, ẩn thẻ Cuộc họp sắp tới)
      expect(find.text('Khách'), findsOneWidget);
      expect(find.text('CUỘC HỌP SẮP TỚI'), findsNothing);
      expect(find.text('Phòng đang hoạt động'), findsOneWidget);
      expect(find.text('Chưa có phòng đang hoạt động'), findsOneWidget);
      expect(find.text('Trang chủ'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(find.text('Cuộc họp hôm nay'), findsOneWidget);
      expect(find.text('Chưa có cuộc họp nào hôm nay'), findsOneWidget);
      expect(find.text('Phòng gần đây'), findsOneWidget);
      expect(find.text('Chưa có phòng gần đây'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, 320));
      await tester.pumpAndSettle();

      // 2. Bấm nút Đặt lịch ở Trang chủ -> chuyển sang tab Lịch (trạng thái trống)
      await tester.tap(find.text('Đặt lịch'));
      await tester.pumpAndSettle();
      expect(find.text('LỊCH HỌP'), findsOneWidget);
      expect(find.text('Lịch tháng'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Đặt lịch họp'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ScheduleScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Đặt lịch họp'), findsOneWidget);

      // 3. Chuyển sang tab Bản ghi qua Convex Bottom Bar
      await tester.tap(find.byIcon(Icons.smart_display_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Danh sách bản ghi'), findsOneWidget);
      expect(find.text('Chưa có bản ghi nào'), findsOneWidget);

      // 4. Chuyển sang tab Khám phá (3 danh mục khớp docs/api/effect.md)
      await tester.tap(find.byIcon(Icons.auto_awesome_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Bộ lọc'), findsOneWidget);
      expect(find.text('Hình nền'), findsOneWidget);
      expect(find.text('Nhãn dán'), findsOneWidget);
      await tester.tap(find.text('Hình nền'));
      await tester.pumpAndSettle();
      expect(find.text('Hình nền ảo'), findsOneWidget);

      // 5. Chuyển sang tab Cài đặt và đổi sang chế độ Tối qua SettingsController
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Chưa đăng nhập'), findsOneWidget);
      await tester.tap(find.text('Giao diện'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tối'));
      await tester.pumpAndSettle();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.dark);
      expect(tester.takeException(), isNull);
    },
  );
}
