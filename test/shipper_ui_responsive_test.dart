import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/constants/app_colors.dart';
import 'package:vinexpress/screens/shipper/widgets/shipper_design.dart';
import 'package:vinexpress/widgets/shipper_income_chart.dart';

void main() {
  final sampleEntries = [
    {
      'ngay_giao_hang': '2026-04-12T08:30:00',
      'tien_shipper': 35000,
    },
    {
      'ngay_giao_hang': '2026-04-11T14:15:00',
      'tien_shipper': 42000,
    },
    {
      'ngay_giao_hang': '2026-04-09T10:00:00',
      'tien_shipper': 28000,
    },
  ];

  Widget buildShowcase({required Brightness brightness}) {
    final theme = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorSchemeSeed: AppColors.primary,
    );

    return MaterialApp(
      theme: theme,
      home: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) {
            return ListView(
              padding: ShipperUi.pagePadding(constraints.maxWidth),
              children: [
                ShipperConstrained(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ShipperHeroBackdrop(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            ShipperStatusPill(
                              label: 'ĐANG SẴN SÀNG NHẬN ĐƠN CHẶNG NGẮN',
                              color: Colors.white,
                              foregroundColor: Colors.white,
                              showDot: true,
                            ),
                            SizedBox(height: 12),
                            Text(
                              '1.250.000đ',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const ShipperSectionHeader(
                        title: 'Đơn gần bạn',
                        subtitle: 'Nhận đơn trong 30 giây trước khi chuyển shipper khác',
                        countLabel: '3 đơn mới',
                      ),
                      const SizedBox(height: 12),
                      const ShipperSurfaceCard(
                        child: ShipperRouteTimeline(
                          pickupTitle: 'Điểm lấy hàng • Quán Phở Gia Truyền',
                          pickupAddress: '123 Nguyễn Huệ, Quận 1, TP. Hồ Chí Minh',
                          dropoffTitle: 'Điểm giao hàng • Tòa nhà Bitexco',
                          dropoffAddress: '2 Hải Triều, Bến Nghé, Quận 1, TP. Hồ Chí Minh',
                        ),
                      ),
                      const SizedBox(height: 16),
                      ShipperIncomeChart(
                        entries: sampleEntries,
                        now: DateTime(2026, 4, 12, 16),
                      ),
                      const SizedBox(height: 16),
                      ShipperEmptyStateCard(
                        icon: Icons.radar_rounded,
                        title: 'Đang quét đơn hàng gần bạn',
                        message: 'Giữ ứng dụng hoạt động để nhận thông báo đơn mới.',
                        actionLabel: 'Làm mới',
                        onAction: () {},
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  for (final size in const [
    Size(320, 640),
    Size(390, 844),
    Size(1280, 800),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'Shipper Pass 1 UI renders without overflow at ${size.width.toInt()}x${size.height.toInt()} (${brightness.name})',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(buildShowcase(brightness: brightness));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Đơn gần bạn'), findsOneWidget);
          expect(find.text('Phân tích thu nhập'), findsOneWidget);
        },
      );
    }
  }
}
