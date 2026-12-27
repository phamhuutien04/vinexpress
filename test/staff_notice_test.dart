import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/widgets/staff_notice.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('staff notice is readable and dismissible in $brightness', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const message = 'Bạn cần đến trong phạm vi 500 m của người gửi để chụp ảnh xác nhận trả kiện.';
      await tester.pumpWidget(MaterialApp(theme: ThemeData(brightness: brightness),
        home: Scaffold(body: Builder(builder: (context) => TextButton(
          onPressed: () => StaffNotice.show(context, message, error: true),
          child: const Text('Hiện thông báo'),
        ))),
      ));
      await tester.tap(find.text('Hiện thông báo'));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Đóng thông báo'));
      await tester.pumpAndSettle();
      expect(find.text(message), findsNothing);
    });
  }
}
