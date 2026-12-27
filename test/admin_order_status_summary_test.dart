import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/core/utils/admin_order_status_summary.dart';
import 'package:vinexpress/screens/admin/widgets/admin_design.dart';
import 'package:vinexpress/screens/admin/widgets/admin_vip_charts.dart';
import 'package:vinexpress/services/admin_service.dart';

List<Map<String, dynamic>> sampleOrders() => [
  for (var i = 0; i < 27; i++) {'id': i, 'trang_thai': 'DA_GIAO_HANG'},
  for (var i = 27; i < 30; i++) {'id': i, 'trang_thai': 'DANG_GIAO_HANG'},
  {'id': 30, 'trang_thai': 'CHO_LAY_HANG'},
  for (var i = 31; i < 49; i++) {'id': i, 'trang_thai': 'GIAO_HANG_THAT_BAI'},
  {'id': 49, 'trang_thai': 'DEN_KHO_TRUNG_CHUYEN'},
  {'id': 50, 'trang_thai': 'DEN_KHO_DICH'},
  {'id': 51, 'trang_thai': 'CHO_XAC_NHAN'},
  {'id': 52, 'trang_thai': 'DA_HUY'},
];

void main() {
  test('52 valid orders appear in exactly one group, including warehouse states', () {
    final summary = AdminOrderStatusSummary.fromOrders(sampleOrders());
    expect(summary.total, 52);
    expect(summary.waiting, 4);
    expect(summary.delivering, 3);
    expect(summary.delivered, 27);
    expect(summary.failed, 18);
  });
  test('unknown states are retained, returns are failures, duplicate IDs counted once', () {
    final summary = AdminOrderStatusSummary.fromOrders([
      {'id': 1, 'trang_thai': 'FUTURE_STATE'},
      {'id': 1, 'trang_thai': 'FUTURE_STATE'},
      {'id': 2, 'trang_thai': null},
      {'id': 3, 'trang_thai': 'HOAN_HANG'},
      {'id': 4, 'trang_thai': 'HOAN_THANH'},
      {'id': 5, 'trang_thai': 'DA_HUY'},
    ]);
    expect(summary.total, 4);
    expect(summary.waiting, 2);
    expect(summary.failed, 1);
    expect(summary.delivered, 1);
    expect(AdminOrderStatusSummary.fromOrders([]).total, 0);
  });
  testWidgets('total KPI and unselected donut show the same 52', (tester) async {
    final summary = AdminOrderStatusSummary.fromOrders(sampleOrders());
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Column(children: [
      AdminKpiCard(label: 'Tổng đơn hàng', value: '${summary.total}', icon: Icons.inventory_2_outlined, color: Colors.teal),
      AdminVipOrderStatusDonut(waiting: summary.waiting, delivering: summary.delivering,
        delivered: summary.delivered, failedOrCancelled: summary.failed),
    ])))));
    await tester.pumpAndSettle();
    expect(find.text('52'), findsNWidgets(2));
    expect(find.text('Hoàn / Giao thất bại'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('all order pages load beyond the server single-response limit', () async {
    final offsets = <int>[];
    final client = SupabaseClient('https://example.test', 'test-key', httpClient: MockClient((request) async {
      final offset = int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0;
      offsets.add(offset);
      final count = offset < 1000 ? 500 : 3;
      return http.Response(jsonEncode([
        for (var i = 0; i < count; i++) {'id': offset + i, 'trang_thai': 'CHO_LAY_HANG'},
      ]), 200, request: request, headers: {'content-type': 'application/json'});
    }));
    addTearDown(client.dispose);
    final orders = await AdminService(client: client).getOrders();
    expect(offsets, [0, 500, 1000]);
    expect(orders.length, 1003);
    expect(AdminOrderStatusSummary.fromOrders(orders).total, 1003);
  });
}
