import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/widgets/return_delivery_card.dart';

void main() {
  testWidgets('return card shows sender and opens existing return navigation', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var opened = 0;
    var called = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReturnDeliveryCard(
      code: 'VEX784B801AB0F', senderName: 'Nguyễn Văn An', phone: '0900000001',
      address: '23, Phường Sài Gòn, Thành phố Hồ Chí Minh',
      onOpen: () => opened++, onCall: () => called++,
    ))));
    expect(find.text('Đang giao hoàn'), findsOneWidget);
    expect(find.text('0đ'), findsOneWidget);
    expect(find.textContaining('Kho nhận hàng:'), findsOneWidget);
    expect(find.text('Người gửi: Nguyễn Văn An'), findsOneWidget);
    expect(find.text('0900000001'), findsOneWidget);
    expect(find.text('Không thu COD khi trả kiện'), findsOneWidget);
    expect(find.textContaining('Phí ship'), findsNothing);
    await tester.tap(find.text('Chỉ đường'));
    await tester.tap(find.text('Chỉ đường & giao hoàn'));
    await tester.tap(find.byIcon(Icons.phone_outlined).last);
    expect(opened, 2);
    expect(called, 1);
    expect(tester.takeException(), isNull);
  });
}
