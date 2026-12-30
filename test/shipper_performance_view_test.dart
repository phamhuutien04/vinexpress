import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/admin/shipper_performance_screen.dart';
import 'package:vinexpress/services/shipper_performance_service.dart';

class _Service extends ShipperPerformanceService {
  final calls = <Map<String, dynamic>>[];
  bool fail = false;
  @override
  Future<ShipperPerformancePage> lookup({
    DateTime? from,
    DateTime? until,
    String query = '',
    int? employeeId,
    String? kind,
    int offset = 0,
  }) async {
    calls.add({
      'from': from,
      'until': until,
      'query': query,
      'employee': employeeId,
      'kind': kind,
      'offset': offset,
    });
    if (fail) throw const ShipperPerformanceException('Hãy chạy SQL 31.');
    return ShipperPerformancePage(
      summary: const {
        'so_shipper': 1,
        'da_giao': 11,
        'da_hoan': 3,
        'dang_hoan': 2,
        'dang_xu_ly': 4,
      },
      items: employeeId == null
          ? [
              {
                'nhan_vien_id': 2,
                'ho_ten': 'Shipper thử nghiệm',
                'so_dien_thoai': '0900000002',
                'trang_thai': 'HOAT_DONG',
                'da_giao': 11,
                'da_hoan': 3,
                'dang_hoan': 2,
                'dang_xu_ly': 4,
              },
            ]
          : [
              {
                'don_hang_id': 9,
                'ma_van_don': 'VEX_RETURN_9',
                'loai': kind,
                'thoi_gian': '2026-01-01T01:00:00Z',
              },
            ],
      hasMore: false,
    );
  }
}

void main() {
  for (final width in [320.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'delivered/returns stay separate and drill-down preserves filters at $width/$brightness',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 1100));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final service = _Service();
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: Scaffold(body: ShipperPerformanceView(service: service)),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('11'), findsOneWidget);
          expect(find.text('3'), findsOneWidget);
          final returnButton = find.byKey(const ValueKey('shipper-2-DA_HOAN'));
          await tester.scrollUntilVisible(
            returnButton,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(returnButton);
          await tester.pumpAndSettle();
          expect(find.textContaining('0900000002'), findsOneWidget);
          expect(find.textContaining('Shipper #'), findsNothing);
          await tester.tap(returnButton);
          await tester.pumpAndSettle();
          expect(service.calls.last['employee'], 2);
          expect(service.calls.last['kind'], 'DA_HOAN');
          expect(service.calls.last['from'], service.calls.first['from']);
          expect(service.calls.last['until'], service.calls.first['until']);
          expect(find.text('VEX_RETURN_9'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('all-time selection clears period and search is explicit', (
    tester,
  ) async {
    final service = _Service();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ShipperPerformanceView(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Toàn bộ thời gian'));
    await tester.pumpAndSettle();
    expect(service.calls.last['from'], isNull);
    expect(service.calls.last['until'], isNull);
    await tester.enterText(find.byType(TextField), 'Shipper A');
    await tester.tap(find.byTooltip('Tìm shipper'));
    await tester.pumpAndSettle();
    expect(service.calls.last['query'], 'Shipper A');
  });
  testWidgets('missing SQL is shown as an error, not zero deliveries', (
    tester,
  ) async {
    final service = _Service()..fail = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ShipperPerformanceView(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hãy chạy SQL 31.'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    service.fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('11'), findsOneWidget);
  });
}
