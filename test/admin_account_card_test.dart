import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/admin/widgets/admin_account_card.dart';

void main() {
  for (final size in [const Size(320, 800), const Size(1280, 800)]) {
    testWidgets('admin identity and contacts fit $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(
        child: AdminAccountCard(name: 'Phạm Hữu Tiến', email: 'admin@vinexpress.test',
          phone: '0900000001', avatar: SizedBox(width: 64, height: 64)),
      ))));
      expect(find.text('Phạm Hữu Tiến'), findsOneWidget);
      expect(find.text('admin@vinexpress.test'), findsOneWidget);
      expect(find.text('0900000001'), findsOneWidget);
      expect(find.text('Quản trị hệ thống VinExpress'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
