import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/widgets/delivery_map_scaffold.dart';

void main() {
  for (final size in [const Size(320, 800), const Size(1200, 800)]) {
    testWidgets('return navigation layout at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var external = 0;
      var recentered = 0;
      await tester.pumpWidget(MaterialApp(home: DeliveryMapScaffold(
        code: 'VEX784B801AB0F',
        map: const ColoredBox(key: Key('map'), color: Colors.grey),
        panel: const Material(child: SingleChildScrollView(child: Column(children: [
          Text('Đang giao hoàn tới người gửi'),
          SizedBox(height: 600),
          Text('Chụp ảnh và xác nhận đã trả'),
        ]))),
        onExternalMap: () => external++,
        onRecenter: () => recentered++,
      )));
      expect(find.text('● Đang giao hoàn'), findsOneWidget);
      await tester.tap(find.byTooltip('Google Maps'));
      await tester.tap(find.byTooltip('Về vị trí hiện tại'));
      expect(external, 1);
      expect(recentered, 1);
      if (size.width < 820) {
        expect(tester.getRect(find.byKey(const Key('map'))).height, greaterThan(600));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
