import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/admin/shipper_movement_history_screen.dart';
import 'package:vinexpress/services/shipper_movement_history_service.dart';

final _journey = <String, dynamic>{
  'nhan_vien_id': 2,
  'don_hang_id': 9,
  'ho_ten': 'Shipper thử nghiệm',
  'ma_van_don': 'VEX123456',
  'bat_dau': '2026-01-01T01:00:00Z',
  'ket_thuc': '2026-01-01T01:30:00Z',
  'so_diem_gps': 20,
  'so_diem_gia_lap': 5,
};
Map<String, dynamic> point(
  int id, {
  String source = 'GPS_THIET_BI',
  String stage = 'DA_LAY_HANG',
  int seconds = 0,
}) => {
  'id': id,
  'vi_do': 10.0 + id / 1000,
  'kinh_do': 106.0,
  'nguon': source,
  'trang_thai_don': stage,
  'do_chinh_xac_met': 5,
  'thoi_gian': DateTime.utc(2026, 1, 1, 1, 0, seconds).toIso8601String(),
};

class _Service extends ShipperMovementHistoryService {
  final calls = <Map<String, dynamic>>[];
  bool fail = false;
  @override
  Future<MovementHistoryPage> lookup({
    required DateTime from,
    required DateTime until,
    String query = '',
    int offset = 0,
  }) async {
    calls.add({'query': query, 'offset': offset, 'from': from, 'until': until});
    if (fail) throw const MovementHistoryException('Cần chạy SQL 30.');
    return MovementHistoryPage([_journey], false);
  }

  @override
  Future<MovementHistoryPage> points({
    required int employeeId,
    required int orderId,
    required DateTime from,
    required DateTime until,
    int afterId = 0,
  }) async {
    calls.add({'employee': employeeId, 'order': orderId, 'afterId': afterId});
    return afterId == 0
        ? MovementHistoryPage([point(41, source: 'GIA_LAP')], true)
        : MovementHistoryPage([point(42, seconds: 6)], false);
  }
}

void main() {
  testWidgets(
    'admin refreshes automatically without applying unsubmitted search',
    (tester) async {
      final service = _Service();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ShipperMovementHistoryView(
              service: service,
              refreshInterval: const Duration(seconds: 1),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final initial = service.calls.length;
      await tester.enterText(find.byType(TextField), 'Chưa bấm tìm');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(service.calls.length, greaterThan(initial));
      expect(service.calls.last['query'], '');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
  test('segments never bridge source, stage, bad coordinates or GPS gap', () {
    final segments = movementSegments([
      point(1),
      point(2, seconds: 10),
      point(3, source: 'GIA_LAP', seconds: 20),
      point(4, stage: 'GIAO_HANG_THAT_BAI', seconds: 30),
      point(5, stage: 'GIAO_HANG_THAT_BAI', seconds: 400),
      {...point(6), 'vi_do': double.nan},
      point(7, seconds: 410),
    ]);
    expect(segments.map((s) => s.length), [2, 1, 1, 1, 1]);
    expect(movementSourceLabel('GPS_MOCK'), contains('mô phỏng'));
  });
  for (final width in [320.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'history filters by name and shows source counts at $width/$brightness',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 1000));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final service = _Service();
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: Scaffold(
                body: ShipperMovementHistoryView(
                  service: service,
                  refreshInterval: Duration.zero,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.textContaining('VEX123456'), findsOneWidget);
          expect(find.textContaining('20 điểm thiết bị'), findsOneWidget);
          await tester.enterText(find.byType(TextField), 'Shipper A');
          await tester.tap(find.byTooltip('Tìm hành trình'));
          await tester.pumpAndSettle();
          expect(service.calls.last['query'], 'Shipper A');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'point detail keeps source warning and continues after last point id',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final service = _Service();
      await tester.pumpWidget(
        MaterialApp(
          home: ShipperMovementDetailScreen(
            journey: _journey,
            from: DateTime.utc(2026),
            until: DateTime.utc(2026, 1, 2),
            service: service,
            mapBuilder: (_) => const ColoredBox(color: Colors.teal),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nhật ký tọa độ'), findsOneWidget);
      await tester.ensureVisible(
        find.textContaining('Chưa tải hết hành trình'),
      );
      expect(find.textContaining('Chưa tải hết hành trình'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('journey-load-more')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-load-more')));
      await tester.pumpAndSettle();
      expect(service.calls.last, containsPair('afterId', 41));
      expect(service.calls.last, containsPair('employee', 2));
      expect(service.calls.last, containsPair('order', 9));
      expect(find.textContaining('Đã tải 2 điểm'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('migration error is explicit and retry is available', (
    tester,
  ) async {
    final service = _Service()..fail = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShipperMovementHistoryView(
            service: service,
            refreshInterval: Duration.zero,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cần chạy SQL 30.'), findsOneWidget);
    expect(find.textContaining('Chưa có lịch sử'), findsNothing);
    service.fail = false;
    await tester.tap(find.byTooltip('Làm mới hành trình'));
    await tester.pumpAndSettle();
    expect(find.textContaining('VEX123456'), findsOneWidget);
  });
}
