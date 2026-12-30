import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/admin/widgets/shipper_movement_replay.dart';

final _points = List.generate(
  4,
  (i) => <String, dynamic>{
    'id': i + 1,
    'vi_do': 10.0 + i / 100,
    'kinh_do': 106.0,
    'nguon': i.isEven ? 'GPS_THIET_BI' : 'GIA_LAP',
    'trang_thai_don': i < 2
        ? 'CHO_LAY_HANG'
        : (i == 2 ? 'DA_LAY_HANG' : 'GIAO_HANG_THAT_BAI'),
    'thoi_gian': DateTime.utc(2026, 1, 1, 1, i).toIso8601String(),
  },
);
Widget _app({int count = 4}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: ShipperMovementReplay(
        points: _points.take(count).toList(),
        mapBuilder: (points, index) => Text(
          'marker-${points[index]['id']}',
          key: const ValueKey('selected-marker'),
        ),
      ),
    ),
  ),
);

void main() {
  for (final width in [320.0, 1280.0]) {
    testWidgets(
      'replay moves through stored samples, pauses and finishes at $width',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(_app());
        await tester.pumpAndSettle();
        expect(find.text('marker-4'), findsOneWidget);
        await tester.tap(find.text('Phát lại hành trình'));
        await tester.pump();
        expect(find.text('marker-1'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 800));
        expect(find.text('marker-2'), findsOneWidget);
        await tester.tap(find.text('Tạm dừng'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('marker-2'), findsOneWidget);
        await tester.tap(find.text('Phát lại hành trình'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1600));
        await tester.pumpAndSettle();
        expect(find.text('marker-4'), findsOneWidget);
        expect(find.text('Tạm dừng'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'slider seeks and changing playback speed keeps source samples unchanged',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('replay-slider')),
      );
      slider.onChanged!(1);
      await tester.pump();
      expect(find.text('marker-2'), findsOneWidget);
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('4×').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Phát lại hành trình'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('marker-3'), findsOneWidget);
      expect(_points[1]['nguon'], 'GIA_LAP');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
  testWidgets(
    'single point disables playback and new data updates the last selection',
    (tester) async {
      await tester.pumpWidget(_app(count: 1));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byWidgetPredicate((w) => w is FilledButton),
            )
            .onPressed,
        isNull,
      );
      expect(find.textContaining('Cần ít nhất 2 điểm'), findsOneWidget);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      expect(find.text('marker-4'), findsOneWidget);
    },
  );
}
