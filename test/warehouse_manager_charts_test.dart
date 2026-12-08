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
    expect(c.failed, 1);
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
