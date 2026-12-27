import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/services/customer_auth_service.dart';
import 'package:vinexpress/widgets/app_snack_bar.dart';

void main() {
  setUp(() => CustomerAuthService.currentEmployee = null);
  tearDown(() {
    AppNotice.dismissTop();
    CustomerAuthService.currentEmployee = null;
  });

  Future<void> openNotice(WidgetTester tester, {bool error = false}) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () => AppNotice.show(context, AppSnackBar(content: const Text('Đã cập nhật ảnh đại diện'), error: error)),
      child: const Text('Hiện'),
    )))));
    await tester.tap(find.text('Hiện'));
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(320, 800), const Size(1280, 800)]) {
    testWidgets('admin notification is top-center at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      CustomerAuthService.currentEmployee = {'vai_tro': 'ADMIN'};
      await openNotice(tester);
      final rect = tester.getRect(find.text('Đã cập nhật ảnh đại diện'));
      expect(rect.top, lessThan(100));
      final card = tester.getRect(find.byWidgetPredicate((widget) =>
        widget is DecoratedBox && widget.decoration is BoxDecoration &&
        (widget.decoration as BoxDecoration).borderRadius == BorderRadius.circular(16),
      ).last);
      expect(card.center.dx, closeTo(size.width / 2, 1));
      expect(find.byType(SnackBar), findsNothing);
      await tester.tap(find.byTooltip('Đóng thông báo'));
      await tester.pump();
      expect(find.text('Đã cập nhật ảnh đại diện'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('admin error automatically disappears after 6 seconds', (tester) async {
    CustomerAuthService.currentEmployee = {'vai_tro': 'ADMIN'};
    await openNotice(tester, error: true);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Đã cập nhật ảnh đại diện'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Đã cập nhật ảnh đại diện'), findsNothing);
  });

  testWidgets('other staff still use bottom notifications', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    CustomerAuthService.currentEmployee = {'vai_tro': 'NHAN_VIEN_GIAO_HANG'};
    await openNotice(tester);
    expect(tester.getTopLeft(find.text('Đã cập nhật ảnh đại diện')).dy, greaterThan(600));
    await tester.tap(find.byTooltip('Đóng thông báo'));
    await tester.pumpAndSettle();
  });
}
