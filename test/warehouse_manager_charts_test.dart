import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/constants/app_colors.dart';
import 'package:vinexpress/screens/warehouse/widgets/warehouse_manager_charts.dart';

void main() {
  final orders = <Map<String, dynamic>>[
    {'ngay_tao': DateTime.now().toIso8601String(), 'phi_van_chuyen': 50000, 'trang_thai': 'DA_GIAO_HANG'},
    {'ngay_tao': DateTime.now().toIso8601String(), 'phi_van_chuyen': 30000, 'trang_thai': 'DEN_KHO_DICH'},
    {'ngay_tao': DateTime.now().toIso8601String(), 'phi_van_chuyen': 30000, 'trang_thai': 'DA_HUY'},
  ];
  final trips = <Map<String, dynamic>>[
    {'trang_thai': 'DANG_DI', 'kho_di_id': 1, 'kho_den_id': 2, 'so_kien': 12},
    {'trang_thai': 'DA_DEN', 'kho_di_id': 3, 'kho_den_id': 1, 'so_kien': 5},
    {'trang_thai': 'DA_HOAN_THANH', 'kho_di_id': 1, 'kho_den_id': 2, 'so_kien': 8},
  ];
  final employees = <Map<String, dynamic>>[
    {'vai_tro': 'NHAN_VIEN_KHO', 'trang_thai': 'HOAT_DONG'},
    {'vai_tro': 'VAN_CHUYEN', 'trang_thai': 'HOAT_DONG'},
    {'vai_tro': 'NHAN_VIEN_GIAO_HANG', 'trang_thai': 'TAM_KHOA'},
  ];

  test('warehouseOrderStatusCounts groups statuses', () {
    final c = warehouseOrderStatusCounts(orders);
    expect(c.delivered, 1);
    expect(c.processing, 1);
    expect(c.failed, 0); // Cancelled orders are excluded from operating totals.
  });

  test('warehouse KPIs override stale 15/0 with the same 12/2 as the donut', () {
    final data = <Map<String, dynamic>>[
      for (var i = 0; i < 5; i++) {'id': i, 'trang_thai': 'DA_GIAO_HANG'},
      for (var i = 5; i < 7; i++) {'id': i, 'trang_thai': 'DANG_GIAO_HANG'},
      for (var i = 7; i < 19; i++) {'id': i, 'trang_thai': i.isEven ? 'DEN_KHO_DICH' : 'CHO_LAY_HANG'},
      for (var i = 19; i < 22; i++) {'id': i, 'trang_thai': 'GIAO_HANG_THAT_BAI'},
    ];
    final overview = warehouseOverviewFromOrders({
      'don_cho_xu_ly': 15, 'dang_van_chuyen': 0, 'da_giao': 99,
      'don_tai_kho': 9, 'ten_kho': 'Kho đang chọn',
    }, data);
    final counts = warehouseOrderStatusCounts(data);
    expect(overview['don_cho_xu_ly'], 12);
    expect(overview['don_cho_xu_ly'], counts.waiting + counts.processing);
    expect(overview['dang_van_chuyen'], 2);
    expect(overview['dang_van_chuyen'], counts.delivering);
    expect(overview['da_giao'], counts.delivered);
    expect(overview['hoan_giao_that_bai'], counts.failed);
    expect(counts.waiting + counts.processing + counts.delivering + counts.delivered + counts.failed, 22);
    expect(overview['don_tai_kho'], 9); // Raw server value is retained, but not a KPI group.
    expect(overview['ten_kho'], 'Kho đang chọn');
  });

  test('warehouse partition excludes cancellation, preserves unknown and return states, deduplicates orders', () {
    final data = <Map<String, dynamic>>[
      {'id': 1, 'trang_thai': 'DEN_KHO_TRUNG_CHUYEN'},
      {'id': 1, 'trang_thai': 'DEN_KHO_TRUNG_CHUYEN'},
      {'id': 2, 'trang_thai': 'FUTURE_STATE'},
      {'id': 3, 'trang_thai': 'CHO_HOAN'},
      {'id': 4, 'trang_thai': 'DA_HUY'},
    ];
    final counts = warehouseOrderStatusCounts(data);
    expect(counts.processing, 2);
    expect(counts.failed, 1);
    expect(counts.waiting + counts.processing + counts.delivering + counts.delivered + counts.failed, 3);
    final empty = warehouseOverviewFromOrders({'don_cho_xu_ly': 100}, []);
    expect(empty['don_cho_xu_ly'], 0);
    expect(empty['dang_van_chuyen'], 0);
    expect(empty['da_giao'], 0);
    expect(empty['hoan_giao_that_bai'], 0);
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets('WarehouseAnalyticsSection renders at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true, colorSchemeSeed: AppColors.primary),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: WarehouseAnalyticsSection(
                warehouseId: 1,
                orders: orders,
                trips: trips,
                employees: employees,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Luồng chuyến xe'), findsOneWidget);
      expect(find.text('Cơ cấu nhân sự'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
