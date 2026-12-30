import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mnr_flutter/controller/board_controller.dart';
import 'package:mnr_flutter/controller/file_controller.dart';
import 'package:mnr_flutter/model/board_stroke.dart';
import 'package:mnr_flutter/ui/components/board_controls.dart';
import 'package:mnr_flutter/ui/components/board_painter.dart';
import 'package:mnr_flutter/ui/components/board_text_editor.dart';
import 'package:mnr_flutter/ui/components/board_viewport.dart';
import 'package:mnr_flutter/ui/overlays/whiteboard_overlay.dart';

void main() {
  late BoardController board;
  late FileController files;
  final viewport = find.byType(BoardViewport);

  Future<void> open(WidgetTester t, {bool screen = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    board = BoardController(null, screen: screen);
    files = FileController();
    addTearDown(() {
      t.view.resetDevicePixelRatio();
      t.view.resetPhysicalSize();
      board.dispose();
      files.dispose();
    });
    await t.pumpWidget(
      MaterialApp(
        home: WhiteboardOverlay(board: board, files: files),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> press(WidgetTester t, String name) async {
    await t.tap(find.byTooltip(name));
    await t.pumpAndSettle();
  }

  Future<void> select(WidgetTester t, String menu, String option) async {
    await press(t, menu);
    await t.tap(find.text(option));
    await t.pumpAndSettle();
  }

  testWidgets('Con trỏ laser tự ẩn mà không tạo nét', (t) async {
    await open(t);
    await select(t,'Tùy chọn bảng','Con trỏ laser');
    await t.tapAt(t.getCenter(viewport));
    await t.pump();
    expect(board.presence.value,contains(''));
    expect(board.strokes,isEmpty);
    await t.pump(const Duration(milliseconds:700));
    expect(board.presence.value,isEmpty);
  });

  testWidgets('Kéo và đổi kích thước ảnh giữ ID nét và ID tệp', (t) async {
    await open(t);
    final item = BoardStroke.local(
      'IMAGE',
      [const Offset(.42, .42), const Offset(.58, .58)],
      Colors.black,
      2,
      text: '27',
    );
    await board.add(item);
    await t.pumpAndSettle();
    await select(t, 'Tùy chọn bảng', 'Chọn đối tượng');
    await t.dragFrom(t.getCenter(viewport), const Offset(-22, -17));
    await t.pumpAndSettle();
    final moved = board.strokes.single;
    expect(moved.points.first.dx, lessThan(.42));
    expect(moved.points.last.dx - moved.points.first.dx, closeTo(.16, .001));
    final handle = find.descendant(
      of: viewport,
      matching: find.byIcon(Icons.open_in_full),
    );
    await t.dragFrom(t.getCenter(handle), const Offset(28, 22));
    await t.pumpAndSettle();
    final resized = board.strokes.single;
    expect(resized.id, item.id);
    expect(resized.text, '27');
    expect(resized.points.first, moved.points.first);
    expect(resized.points.last.dx, greaterThan(moved.points.last.dx));
    expect(resized.points.last.dy, greaterThan(moved.points.last.dy));
  });

  testWidgets('Bảng màu nổi đổi màu, độ dày và giữ lựa chọn khi xoay', (
    t,
  ) async {
    await open(t);
    expect(find.text('100%'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is CustomPaint && w.painter is BoardGrid),
      findsOneWidget,
    );
    await press(t, 'Màu #2189ef');
    await press(t, '10 px');
    await press(t, 'Bút');
    expect(find.byType(BoardPalette), findsNothing);
    await press(t, 'Bút');
    expect(find.byType(BoardPalette), findsOneWidget);
    expect(board.strokes, isEmpty);
    await t.drag(viewport, const Offset(30, 20));
    await t.pumpAndSettle();
    final path = board.strokes.single.points;
    t.view.physicalSize = const Size(800, 360);
    await t.pumpAndSettle();
    expect(find.byType(BoardPalette), findsNothing);
    await t.drag(viewport, const Offset(50, 20));
    await t.pumpAndSettle();
    expect(board.strokes.first.points, path);
    expect(board.strokes, hasLength(2));
    for (final stroke in board.strokes) {
      expect(stroke.color, const Color(0xff2189ef));
      expect(stroke.width, 10);
    }
    await press(t, 'Bút');
    expect(find.text('Màu và độ dày'), findsOneWidget);
  });

  testWidgets('Chú thích màn hình không phủ lưới lên nội dung chia sẻ', (
    t,
  ) async {
    await open(t, screen: true);
    expect(find.text('Lớp chú thích'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is CustomPaint && w.painter is BoardGrid),
      findsNothing,
    );
    await t.drag(viewport, const Offset(30, 30));
    await t.pumpAndSettle();
    expect(board.strokes.single.kind, 'PEN');
    await press(t, 'Tùy chọn bảng');
    expect(find.text('Xuất ảnh PNG'), findsNothing);
  });

  testWidgets('Xuất đủ bảng 16∶9 với nền trắng và không có lưới', (t) async {
    final items = [
      for (final p in [const Offset(.02, .02), const Offset(.98, .98)])
        BoardStroke.local('PEN', [p], Colors.black, 10),
    ];
    await t.runAsync(() async {
      final image = await BoardPainter(items, const {}).exportImage();
      addTearDown(image.dispose);
      expect(image.width, 1600);
      expect(image.height, 900);
      final data = (await image.toByteData())!;
      expect(data.getUint32((18 * 1600 + 32) * 4), 0x000000ff);
      expect(data.getUint32((882 * 1600 + 1568) * 4), 0x000000ff);
      final middle = data.buffer.asUint32List(400 * 1600 * 4, 100 * 1600);
      expect(middle.every((pixel) => pixel == 0xffffffff), isTrue);
    });
  });

  testWidgets('Nhập chữ tại chỗ, kéo khung, sửa và hủy trên cùng một nét', (
    t,
  ) async {
    await open(t);
    await press(t, 'Văn bản');
    final center = t.getCenter(viewport);
    final size = t.getSize(viewport);
    await t.tapAt(center);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(BoardTextEditor), findsOneWidget);
    expect(t.getSize(find.byType(TextField)).width, lessThan(size.width));
    await t.enterText(find.byType(TextField), 'Chào');
    await t.pump();
    await t.drag(find.byTooltip('Di chuyển chữ'), const Offset(-45, 32));
    await t.pumpAndSettle();
    expect(board.strokes, isEmpty);
    await press(t, 'Lưu chữ');
    final first = board.strokes.single;
    expect(first.text, 'Chào');
    expect(
      first.points.single.dx,
      closeTo(.5 - 45 / (size.height * 16 / 9), .001),
    );
    expect(first.points.single.dy, closeTo(.5 + 32 / size.height, .001));
    final tap = center + const Offset(-42, 36);
    await t.tapAt(tap);
    await t.pumpAndSettle();
    expect(find.text('Chào'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Bỏ qua');
    await t.pump();
    await press(t, 'Hủy chỉnh sửa');
    expect(board.strokes.single.text, 'Chào');
    await t.tapAt(tap);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Chữ mới');
    await t.pump();
    await press(t, 'Lưu chữ');
    expect(board.strokes.single.id, first.id);
    expect(board.strokes.single.text, 'Chữ mới');
    await t.dragFrom(tap, const Offset(40, -48));
    await t.pumpAndSettle();
    expect(find.byType(BoardTextEditor), findsNothing);
    expect(board.strokes.single.id, first.id);
    expect(
      board.strokes.single.points.single.dy,
      closeTo(.5 - 16 / size.height, .001),
    );
  });

  testWidgets('Khung chữ giữ nội dung khi xoay và tránh bàn phím', (t) async {
    await open(t);
    await press(t, 'Văn bản');
    await t.tapAt(t.getCenter(viewport));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Họp');
    t.view.physicalSize = const Size(640, 320);
    t.view.viewInsets = const FakeViewPadding(bottom: 180);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(find.text('Họp'), findsOneWidget);
    expect(
      t.getBottomRight(find.byTooltip('Lưu chữ')).dy,
      lessThanOrEqualTo(140),
    );
    await press(t, 'Lưu chữ');
    expect(board.strokes.single.text, 'Họp');
    expect(board.strokes.single.points.single, const Offset(.5, .5));
    expect(t.takeException(), isNull);
  });

  testWidgets('Kéo sát mép khi vừa bảng vẫn giữ chữ trong khung', (t) async {
    await open(t);
    await select(t, 'Thu phóng', 'Vừa bảng');
    await press(t, 'Văn bản');
    await t.tapAt(t.getCenter(viewport));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'ABC');
    await t.pump();
    await t.drag(find.byTooltip('Di chuyển chữ'), const Offset(240, 155));
    await t.pumpAndSettle();
    await press(t, 'Lưu chữ');
    final point = board.strokes.single.points.single;
    expect(point.dx, inExclusiveRange(.5, 1));
    expect(point.dy, inExclusiveRange(.5, 1));
    await t.tapAt(t.getCenter(viewport));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '   ');
    await t.pump();
    await press(t, 'Lưu chữ');
    expect(find.byType(BoardTextEditor), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(BoardTextEditor), findsNothing);
    expect(board.strokes, hasLength(1));
  });

  testWidgets('Chụm hai ngón hủy nét, kéo và thu phóng giữ đúng tọa độ', (
    t,
  ) async {
    await open(t);
    final center = t.getCenter(viewport);
    final size = t.getSize(viewport);
    await t.tapAt(center + Offset(0, size.height / 4));
    await t.pumpAndSettle();
    expect(board.strokes.single.points.first.dy, closeTo(.75, .001));
    await select(t, 'Thu phóng', 'Vừa bảng');
    final fitPercent = size.width * 9 / 16 / size.height * 100;
    expect(find.text('${fitPercent.round()}%'), findsOneWidget);
    await t.tapAt(center - const Offset(0, 140));
    expect(board.strokes, hasLength(1));
    final left = await t.startGesture(
      center - const Offset(40, 0),
      pointer: 11,
    );
    final right = await t.startGesture(
      center + const Offset(40, 0),
      pointer: 12,
    );
    await left.moveBy(const Offset(-40, 0));
    await right.moveBy(const Offset(40, 0));
    await t.pump();
    await left.up();
    await right.up();
    await t.pumpAndSettle();
    expect(find.text('${(fitPercent * 2).round()}%'), findsOneWidget);
    expect(board.strokes, hasLength(1));
    await t.tapAt(center + const Offset(64, 0));
    await t.pumpAndSettle();
    expect(board.strokes.last.points.first.dx, closeTo(.6, .001));
    await press(t, 'Kéo');
    await t.dragFrom(center, const Offset(-64, 0));
    await t.pumpAndSettle();
    expect(board.strokes, hasLength(2));
    await press(t, 'Bút');
    await t.tapAt(center);
    await t.pumpAndSettle();
    expect(board.strokes.last.points.first.dx, closeTo(.6, .001));
    await select(t, 'Thu phóng', 'Lấp đầy');
    expect(find.text('100%'), findsOneWidget);
    await t.tapAt(center);
    await t.pumpAndSettle();
    expect(board.strokes.last.points.first.dx, closeTo(.5, .001));
  });

  testWidgets(
    'Xoay ngang đặt công cụ bên trái và dành toàn bộ chiều cao cho bảng',
    (t) async {
      await open(t);
      final pen = find.byTooltip('Bút');
      expect(
        t.getCenter(pen).dy,
        closeTo(t.getBottomLeft(viewport).dy - 40, 2),
      );
      expect(find.byType(BoardPalette), findsOneWidget);
      expect(find.textContaining('nét'), findsNothing);
      for (final size in [
        const Size(844, 390),
        const Size(520, 280),
        const Size(640, 320),
      ]) {
        t.view.physicalSize = size;
        await t.pumpAndSettle();
        final bounds = t.getRect(viewport);
        expect(bounds.bottom, size.height);
        expect(bounds.left, 0);
        expect(bounds.right, size.width);
        expect(find.byType(BoardPalette), findsNothing);
        for (final name in ['Bút', 'Kéo', 'Hình học', 'Văn bản', 'Tẩy']) {
          final rect = t.getRect(find.byTooltip(name));
          expect(rect.left, greaterThan(bounds.left));
          expect(rect.right, lessThan(bounds.left + 132));
          expect(rect.top, greaterThan(bounds.top));
          expect(rect.bottom, lessThanOrEqualTo(bounds.bottom));
        }
        expect(find.textContaining('100%'), findsOneWidget);
        await t.tapAt(bounds.center);
        await t.pumpAndSettle();
        expect(board.strokes.last.points.first.dx, closeTo(.5, .001));
        expect(board.strokes.last.points.first.dy, closeTo(.5, .001));
        expect(t.takeException(), isNull);
      }
      t.view.physicalSize = const Size(768, 1024);
      await t.pumpAndSettle();
      expect(
        t.getCenter(pen).dy,
        closeTo(t.getBottomLeft(viewport).dy - 40, 2),
      );
      expect(find.byType(BoardPalette), findsOneWidget);
    },
  );

  testWidgets(
    'Thanh công cụ tránh vùng khuyết trên màn hình ngang có chữ lớn',
    (t) async {
      await open(t);
      t.view.physicalSize = const Size(844, 390);
      t.view.padding = const FakeViewPadding(left: 40, top: 24, bottom: 16);
      t.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(t.view.resetPadding);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.byTooltip('Bút')).dx, greaterThanOrEqualTo(40));
      expect(t.getBottomRight(viewport).dy, 374);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Bảng ngang, toàn màn hình, vẽ hình và tẩy một phần', (t) async {
    await open(t);
    await press(t, 'Hình học');
    await t.tap(find.text('Chữ nhật'));
    await t.pumpAndSettle();
    await select(t, 'Tùy chọn bảng', 'Màu và độ dày');
    await t.tap(find.text('Tô màu'));
    await t.tap(find.text('10 px'));
    await t.tap(find.text('Xong'));
    await t.pumpAndSettle();
    await t.drag(viewport, const Offset(50, 36));
    await t.pumpAndSettle();
    final rect = board.strokes.single;
    expect(rect.kind, 'RECT');
    expect(rect.width, 10);
    expect(rect.fill, isTrue);
    t.view.physicalSize = const Size(640, 320);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await press(t, 'Tẩy');
    await t.tap(find.text('Tẩy một phần'));
    await t.pumpAndSettle();
    await select(t, 'Thu phóng', 'Toàn màn hình');
    expect(t.getSize(viewport), const Size(640, 320));
    await t.drag(viewport, const Offset(30, 16));
    await t.pumpAndSettle();
    expect(board.strokes.last.eraser, isTrue);
    expect(board.strokes.last.kind, 'PEN');
    await press(t, 'Thoát toàn màn hình');
    await press(t, 'Hoàn tác');
    expect(board.strokes.single.id, rect.id);
    await press(t, 'Làm lại');
    expect(board.strokes.last.eraser, isTrue);
    expect(board.strokes.first.points, rect.points);
    await press(t, 'Hoàn tác');
    await press(t, 'Hoàn tác');
    await press(t, 'Làm lại');
    expect(board.strokes.single.fill, isTrue);
    expect(board.strokes.single.id, isNot(rect.id));
    await press(t, 'Bút');
    await t.tapAt(t.getCenter(viewport));
    await t.pumpAndSettle();
    expect(board.canRedo, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Dùng hai ngón khi đang xóa nét hoặc viết chữ không làm thay đổi bảng',
    (t) async {
      await open(t);
      final center = t.getCenter(viewport);
      await board.add(
        BoardStroke.local('PEN', [const Offset(.5, .5)], Colors.blue, 5),
      );
      await t.pumpAndSettle();
      await press(t, 'Tẩy');
      await t.tap(find.text('Xóa nét'));
      await t.pumpAndSettle();
      for (final text in [false, true]) {
        if (text) await press(t, 'Văn bản');
        final a = await t.startGesture(center, pointer: 1);
        final b = await t.startGesture(
          center + const Offset(50, 0),
          pointer: 2,
        );
        await a.up();
        await b.up();
        await t.pumpAndSettle();
        expect(board.strokes, hasLength(1));
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(BoardTextEditor), findsNothing);
      }
      await press(t, 'Tẩy');
      await t.tap(find.text('Xóa nét'));
      await t.pumpAndSettle();
      await t.tapAt(center);
      await t.pumpAndSettle();
      expect(board.strokes, isEmpty);
    },
  );
}
