import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/constants/app_colors.dart';
import 'package:vinexpress/screens/transport/transport_incident_report_screen.dart';
import 'package:vinexpress/screens/transport/widgets/transport_driver_design.dart';

void main() {
  test('DriverUi formats weights, vehicle status, and initials', () {
    expect(DriverUi.formatWeight(2500), '2.5 tấn (2500 kg)');
    expect(DriverUi.formatWeight(800), '800 kg');
    expect(DriverUi.vehicleStatusLabel('SAN_SANG'), 'Sẵn sàng');
    expect(DriverUi.initials('Nguyễn Văn Hùng'), 'NH');
  });

  for (final width in [390.0, 1024.0]) {
    testWidgets('Driver design widgets render cleanly at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: AppColors.primary,
          ),
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: const [
                DriverHeroCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DriverLicensePlateBadge(plate: '51C-889.99'),
                      SizedBox(height: 8),
                      DriverStatusBadge(
                        label: 'Sẵn sàng',
                        color: AppColors.success,
                        showDot: true,
                        onDark: true,
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DriverMetricTile(
                        icon: Icons.route_rounded,
                        color: AppColors.primary,
                        value: '2',
                        label: 'Đang xử lý',
                      ),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: DriverMetricTile(
                        icon: Icons.inventory_2_rounded,
                        color: DriverUi.blue,
                        value: '18',
                        label: 'Kiện trên xe',
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                DriverEmptyState(
                  icon: Icons.route_outlined,
                  title: 'Chưa có chuyến xe',
                  subtitle: 'Kéo xuống để làm mới',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('51C-889.99'), findsOneWidget);
      expect(find.text('Đang xử lý'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('TransportIncidentReportScreen renders incident chips cleanly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: AppColors.primary),
        home: const TransportIncidentReportScreen(
          trip: {
            'id': 12,
            'ma_chuyen': 'CX-2026-001',
            'bien_so_xe': '51C-123.45',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CX-2026-001'), findsOneWidget);
    expect(find.text('Hỏng xe'), findsOneWidget);
    expect(find.text('Gửi Admin duyệt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
