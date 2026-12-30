import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/warehouse/warehouse_staff_performance_screen.dart';
import 'package:vinexpress/services/warehouse_staff_performance_service.dart';

class _Service extends WarehouseStaffPerformanceService {
  final calls = <Map<String, dynamic>>[];
  bool fail = false;
  @override
  Future<WarehouseStaffPerformancePage> lookup({
    required int warehouseId,
    required DateTime from,
    required DateTime until,
    String? role,
    String query = '',
    int? employeeId,
    String? kind,
    int offset = 0,
  }) async {
    calls.add({
      'warehouse': warehouseId,
      'from': from,
      'until': until,
      'role': role,
      'query': query,
      'employee': employeeId,
      'kind': kind,
      'offset': offset,
    });
    if (fail) {
      throw const WarehouseStaffPerformanceException('Cần chạy SQL 32.');
    }
    final staff = [
      {
        'nhan_vien_id': 2,
        'ho_ten': 'Nhân viên lấy A',
        'so_dien_thoai': '0902',
        'vai_tro': 'NHAN_VIEN_LAY_HANG',
        'da_lay': 5,
      },
      {
        'nhan_vien_id': 3,
        'ho_ten': 'Nhân viên giao B',
        'so_dien_thoai': '0903',
        'vai_tro': 'NHAN_VIEN_GIAO_HANG',
        'da_giao': 7,
        'giao_that_bai': 2,
        'da_hoan': 1,
      },
    ];
    return WarehouseStaffPerformancePage(
      summary: {
        'so_nhan_vien': role == null ? 2 : 1,
        'da_lay': 5,
        'da_giao': 7,
        'giao_that_bai': 2,
        'da_hoan': 1,
      },
      items: employeeId == null
          ? staff.where((r) => role == null || r['vai_tro'] == role).toList()
          : [
              {
                'don_hang_id': 9,
                'ma_van_don': 'VEX_WAREHOUSE_RETURN',
                'loai': kind,
                'thoi_gian': '2026-01-01T01:00:00Z',
              },
            ],
      hasMore: false,
    );
  }
}

Widget _app(_Service service, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: WarehouseStaffPerformanceScreen(
        warehouseId: 4,
        warehouseName: 'Kho Từ Liêm',
        service: service,
        initialDate: DateTime(2026, 1, 1, 10),
      ),
    );
void main() {
  testWidgets('day/week/month send correct calendar ranges and role filters', (
    tester,
  ) async {
    final service = _Service();
    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();
    expect(service.calls.last['warehouse'], 4);
    expect(service.calls.last['from'], DateTime(2026, 1, 1));
    expect(service.calls.last['until'], DateTime(2026, 1, 2));
    await tester.tap(find.text('Tuần'));
    await tester.pumpAndSettle();
    expect(service.calls.last['from'], DateTime(2025, 12, 29));
    expect(service.calls.last['until'], DateTime(2026, 1, 5));
    await tester.tap(find.text('Tháng'));
    await tester.pumpAndSettle();
    expect(service.calls.last['from'], DateTime(2026, 1));
    expect(service.calls.last['until'], DateTime(2026, 2));
    await tester.tap(find.byTooltip('Kỳ trước'));
    await tester.pumpAndSettle();
    expect(service.calls.last['from'], DateTime(2025, 12));
    await tester.tap(find.text('Lấy hàng'));
    await tester.pumpAndSettle();
    expect(service.calls.last['role'], 'NHAN_VIEN_LAY_HANG');
    await tester.enterText(find.byType(TextField), '0902');
    await tester.tap(find.byTooltip('Tìm nhân viên'));
    await tester.pumpAndSettle();
    expect(service.calls.last['query'], '0902');
  });
  for (final width in [320.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'scoped staff metrics and detail period survive layout $width/$brightness',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 1100));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final service = _Service();
          await tester.pumpWidget(_app(service, brightness: brightness));
          await tester.pumpAndSettle();
          final button = find.byKey(const ValueKey('staff-3-DA_HOAN'));
          await tester.scrollUntilVisible(
            button,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(find.textContaining('0903'), findsOneWidget);
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(service.calls.last['warehouse'], 4);
          expect(service.calls.last['employee'], 3);
          expect(service.calls.last['kind'], 'DA_HOAN');
          expect(service.calls.last['from'], service.calls.first['from']);
          expect(service.calls.last['until'], service.calls.first['until']);
          expect(find.text('VEX_WAREHOUSE_RETURN'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('missing SQL is not displayed as zero results and retry works', (
    tester,
  ) async {
    final service = _Service()..fail = true;
    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();
    expect(find.text('Cần chạy SQL 32.'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    service.fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('5'), findsOneWidget);
  });
}
