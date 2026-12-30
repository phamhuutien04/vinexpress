import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/utils/shipper_movement_replay_utils.dart';
import 'package:vinexpress/screens/admin/widgets/shipper_movement_replay.dart';

Map<String, dynamic> _point(int id, String state) => {
  'id': id,
  'vi_do': 10.0 + id / 100,
  'kinh_do': 106.0,
  'trang_thai_don': state,
  'nguon': 'GPS_THIET_BI',
  'thoi_gian': DateTime.utc(2026, 1, 1, 1, id).toIso8601String(),
};
Widget _screen(List<Map<String, dynamic>> points, {bool animated = false}) =>
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ShipperMovementReplay(
            points: points,
            mapBuilder: (p, i) => Text('point-${p[i]['id']}'),
            animatedMapBuilder: animated
                ? (p, value) => Text('progress-${value.toStringAsFixed(2)}')
                : null,
          ),
        ),
      ),
    );
void main() {
  test(
    'visual midpoint is smooth but never crosses gaps, sources or stages',
    () {
      final a = _point(1, 'CHO_LAY_HANG'), b = _point(2, 'CHO_LAY_HANG');
      final middle = movementReplayPoint([a, b], .5);
      expect(middle['vi_do'], closeTo(10.015, 1e-9));
      expect(a['vi_do'], 10.01);
      expect(
        movementReplayPoint([
          a,
          {...b, 'trang_thai_don': 'DA_LAY_HANG'},
        ], .5)['vi_do'],
        a['vi_do'],
      );
      expect(
        movementReplayPoint([
          a,
          {...b, 'nguon': 'GIA_LAP'},
        ], .5)['vi_do'],
        a['vi_do'],
      );
      expect(
        movementReplayPoint([
          a,
          {...b, 'thoi_gian': '2026-01-01T02:00:00Z'},
        ], .5)['vi_do'],
        a['vi_do'],
      );
      expect(movementPhase('GIAO_HANG_THAT_BAI'), 'Hoàn hàng');
    },
  );
  testWidgets(
    'return phase appears only when stored data includes return and filters correctly',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final points = [_point(1, 'CHO_LAY_HANG'), _point(2, 'DA_LAY_HANG')];
      await tester.pumpWidget(_screen(points));
      await tester.pumpAndSettle();
      expect(find.text('Lấy hàng (1)'), findsOneWidget);
      expect(find.text('Giao hàng (1)'), findsOneWidget);
      expect(find.textContaining('Hoàn hàng'), findsNothing);
      await tester.pumpWidget(
        _screen([...points, _point(3, 'GIAO_HANG_THAT_BAI')]),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hoàn hàng (1)'));
      await tester.pumpAndSettle();
      expect(find.text('point-3'), findsOneWidget);
      expect(find.textContaining('Điểm 1/1'), findsOneWidget);
      await tester.tap(find.text('Lấy hàng (1)'));
      await tester.pumpAndSettle();
      expect(find.text('point-1'), findsOneWidget);
    },
  );
  testWidgets(
    'animation emits fractional playhead values and pauses at the same position',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _screen([
          _point(1, 'CHO_LAY_HANG'),
          _point(2, 'CHO_LAY_HANG'),
        ], animated: true),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Phát lại hành trình'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('progress-0.50'), findsOneWidget);
      await tester.tap(find.text('Tạm dừng'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('progress-0.50'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
