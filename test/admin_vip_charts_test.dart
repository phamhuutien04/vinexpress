import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/constants/app_colors.dart';
import 'package:vinexpress/screens/admin/widgets/admin_design.dart';
import 'package:vinexpress/screens/admin/widgets/admin_vip_charts.dart';

void main() {
  final fixedNow = DateTime(2026, 4, 20, 14, 0);

  final sampleOrders = <Map<String, dynamic>>[
    {
      'ngay_tao': '2026-04-20T09:00:00',
      'phi_van_chuyen': 120000,
      'trang_thai': 'DA_GIAO_HANG',
    },
    {
      'ngay_tao': '2026-04-19T11:30:00',
      'phi_van_chuyen': 80000,
      'trang_thai': 'DANG_GIAO_HANG',
    },
    {
      'ngay_tao': '2026-04-17T08:00:00',
      'phi_van_chuyen': 50000,
      'trang_thai': 'DA_HUY', // Must be excluded
    },
    {
      'ngay_tao': '2026-04-11T10:00:00', // Previous 7-day window
      'phi_van_chuyen': 100000,
      'trang_thai': 'DA_GIAO_HANG',
    },
    {
      'ngay_tao': '2026-02-15T10:00:00',
      'phi_van_chuyen': 250000,
      'trang_thai': 'DA_GIAO_HANG',
    },
  ];

  final sampleRatings = <Map<String, dynamic>>[
    {'diem_danh_gia': 5},
    {'diem_danh_gia': 5},
    {'diem_danh_gia': 4},
    {'diem_danh_gia': 3},
  ];

  final sampleEmployees = <Map<String, dynamic>>[
    {'vai_tro': 'SHIPPER'},
    {'vai_tro': 'SHIPPER'},
    {'vai_tro': 'VAN_CHUYEN'},
    {'vai_tro': 'QUAN_LY_KHO'},
    {'vai_tro': 'NHAN_VIEN_GIAO_HANG'},
  ];

  final sampleWarehouses = <Map<String, dynamic>>[
    {'cap_kho': 1},
    {'cap_kho': 2},
    {'cap_kho': 2},
  ];

  test('buildAdminChartSeries computes 7-day totals, excludes cancelled, and compares prior window', () {
    final series = buildAdminChartSeries(
      sampleOrders,
      range: AdminChartRange.days7,
      now: fixedNow,
    );

    expect(series.buckets.length, 7);
    expect(series.totalOrders, 2);
    expect(series.totalDelivered, 1);
    expect(series.totalRevenue, 200000);
    expect(series.previousOrders, 1);
    expect(series.previousRevenue, 100000);
    expect(series.revenueGrowthPercent, closeTo(100.0, 0.01));
    expect(series.ordersGrowthPercent, closeTo(100.0, 0.01));
  });

  test('buildAdminChartSeries supports 30-day and 12-month buckets', () {
    final monthSeries = buildAdminChartSeries(
      sampleOrders,
      range: AdminChartRange.days30,
      now: fixedNow,
    );
    expect(monthSeries.buckets.length, 10);
    expect(monthSeries.totalOrders, 3);

    final yearSeries = buildAdminChartSeries(
      sampleOrders,
      range: AdminChartRange.months12,
      now: fixedNow,
    );
    expect(yearSeries.buckets.length, 12);
    expect(yearSeries.totalOrders, 4);
    expect(yearSeries.totalRevenue, 550000);
  });

  testWidgets('AdminVipRevenueOrderChart switches ranges and metrics cleanly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: AppColors.primary),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: AdminVipRevenueOrderChart(
              orders: sampleOrders,
              now: fixedNow,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Biểu đồ Doanh thu & Sản lượng'), findsOneWidget);
    expect(find.textContaining('200.000đ'), findsOneWidget);

    await tester.tap(find.text('12 tháng'));
    await tester.pumpAndSettle();
    expect(find.textContaining('550.000đ'), findsOneWidget);

    await tester.tap(find.text('Sản lượng'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminVipOrderStatusDonut updates center callout on row tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: AppColors.primary),
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: AdminVipOrderStatusDonut(
              waiting: 2,
              delivering: 3,
              delivered: 5,
              failedOrCancelled: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10'), findsOneWidget);
    expect(find.text('Tổng đơn'), findsOneWidget);

    await tester.tap(find.text('Đã giao thành công'));
    await tester.pumpAndSettle();

    expect(find.text('50.0%'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [
    Size(360, 740),
    Size(768, 1024),
    Size(1280, 800),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'Admin VIP dashboard components render without overflow at ${size.width.toInt()}x${size.height.toInt()} (${brightness.name})',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                useMaterial3: true,
                brightness: brightness,
                colorSchemeSeed: AppColors.primary,
              ),
              home: Scaffold(
                body: ListView(
                  padding: AdminUi.pagePadding(size.width),
                  children: [
                    AdminConstrained(
                      child: Column(
                        children: [
                          AdminKpiCard(
                            label: 'Tổng đơn hàng',
                            value: '1.248',
                            icon: Icons.inventory_2_rounded,
                            color: AppColors.primary,
                            trendLabel: '+18% tuần này',
                            trendPositive: true,
                            sparkline: const [12, 18, 15, 22, 26, 21, 32],
                            onTap: () {},
                          ),
                          const SizedBox(height: 16),
                          AdminVipRevenueOrderChart(
                            orders: sampleOrders,
                            now: fixedNow,
                          ),
                          const SizedBox(height: 16),
                          const AdminVipOrderStatusDonut(
                            waiting: 4,
                            delivering: 6,
                            delivered: 28,
                            failedOrCancelled: 2,
                          ),
                          const SizedBox(height: 16),
                          AdminVipServiceRatingChart(ratings: sampleRatings),
                          const SizedBox(height: 16),
                          AdminVipNetworkCapacityChart(
                            employees: sampleEmployees,
                            warehouses: sampleWarehouses,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Biểu đồ Doanh thu & Sản lượng'), findsOneWidget);
          expect(find.text('Cơ cấu Trạng thái Đơn'), findsOneWidget);
          expect(find.text('Chất lượng Dịch vụ'), findsOneWidget);
          expect(find.text('Năng lực Nhân sự & Mạng lưới Kho'), findsOneWidget);
        },
      );
    }
  }
}
