import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/admin/widgets/admin_vip_charts.dart';
import 'package:vinexpress/screens/warehouse/widgets/warehouse_manager_charts.dart';
import 'package:vinexpress/screens/warehouse/widgets/warehouse_order_status_cards.dart';

List<Map<String, dynamic>> screenshotOrders() => [
  for (var i = 0; i < 10; i++) {'id': i, 'trang_thai': i.isEven ? 'CHO_LAY_HANG' : 'DEN_KHO_DICH'},
  for (var i = 10; i < 15; i++) {'id': i, 'trang_thai': 'DANG_GIAO_HANG'},
  for (var i = 15; i < 18; i++) {'id': i, 'trang_thai': 'DA_GIAO_HANG'},
  {'id': 18, 'trang_thai': 'GIAO_HANG_THAT_BAI'},
  {'id': 19, 'trang_thai': 'DA_HUY'},
  {'id': 0, 'trang_thai': 'CHO_LAY_HANG'}, // Duplicate must not inflate any group.
];

void main() {
  test('four KPI groups sum to the same 19 orders as donut, ignoring stale inventory', () {
    final data = screenshotOrders();
    final overview = warehouseOverviewFromOrders({
      'don_tai_kho': 9, 'don_cho_xu_ly': 99,
      'dang_van_chuyen': 99, 'da_giao': 99, 'hoan_giao_that_bai': 99,
    }, data);
    expect([
      overview['don_cho_xu_ly'], overview['dang_van_chuyen'],
      overview['da_giao'], overview['hoan_giao_that_bai'],
    ], [10, 5, 3, 1]);
    final counts = warehouseOrderStatusCounts(data);
    expect(counts.waiting + counts.processing + counts.delivering + counts.delivered + counts.failed, 19);
  });

  for (final width in [320.0, 700.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('four complete KPI labels agree with donut at $width/$brightness', (tester) async {
        tester.view.physicalSize = Size(width, 2200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var openedOrders = 0;
        final orders = screenshotOrders();
        final counts = warehouseOrderStatusCounts(orders);
        await tester.pumpWidget(MaterialApp(theme: ThemeData(brightness: brightness),
          home: Scaffold(body: SingleChildScrollView(child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              WarehouseOrderStatusCards(orders: orders, onOpenOrders: () => openedOrders++),
              AdminVipOrderStatusDonut(waiting: counts.waiting + counts.processing,
                delivering: counts.delivering, delivered: counts.delivered,
                failedOrCancelled: counts.failed),
            ]),
          )))));
        await tester.pumpAndSettle();
        final expected = {
          'Chờ lấy / Tại kho / Xử lý': 10,
          'Đang vận chuyển': 5,
          'Đã giao thành công': 3,
          'Hoàn / Giao thất bại': 1,
        };
        final heights = <double>[];
        for (final entry in expected.entries) {
          final card = find.byKey(ValueKey('warehouse-status-${entry.key}'));
          expect(find.descendant(of: card, matching: find.text(entry.key)), findsOneWidget);
          expect(find.descendant(of: card, matching: find.text('${entry.value}')), findsOneWidget);
          heights.add(tester.getSize(card).height);
        }
        expect(heights.every((h) => (h - heights.first).abs() < .1), isTrue);
        expect(find.text('Đang tại kho'), findsNothing);
        final donut = tester.widget<AdminVipOrderStatusDonut>(find.byType(AdminVipOrderStatusDonut));
        expect([donut.waiting, donut.delivering, donut.delivered, donut.failedOrCancelled], [10, 5, 3, 1]);
        await tester.tap(find.byKey(const ValueKey('warehouse-status-Hoàn / Giao thất bại')));
        expect(openedOrders, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
