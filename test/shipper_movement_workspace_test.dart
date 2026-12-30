import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/admin/shipper_movement_history_screen.dart';
import 'package:vinexpress/services/shipper_movement_history_service.dart';

final _points = List.generate(
  5,
  (i) => <String, dynamic>{
    'id': i + 1,
    'vi_do': 10.979 - i * .001,
    'kinh_do': 106.675 + i * .0001,
    'nguon': i == 0 || i == 4 ? 'GPS_THIET_BI' : 'GIA_LAP',
    'do_chinh_xac_met': i == 0 ? 13.0 : null,
    'trang_thai_don': i < 2
        ? 'CHO_LAY_HANG'
        : i < 4
        ? 'DA_LAY_HANG'
        : 'GIAO_HANG_THAT_BAI',
    'thoi_gian': DateTime.utc(2026, 12, 30, 4, i).toIso8601String(),
  },
);

class _Service extends ShipperMovementHistoryService {
  @override
  Future<MovementHistoryPage> points({
    required int employeeId,
    required int orderId,
    required DateTime from,
    required DateTime until,
    int afterId = 0,
  }) async => MovementHistoryPage(afterId == 0 ? _points : [], false);
}

class _MapPreview extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFEAF0E8),
    );
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 20;
    for (var x = 40.0; x < size.width; x += 100) {
      canvas.drawLine(Offset(x, 0), Offset(x + 45, size.height), road);
    }
    for (var y = 60.0; y < size.height; y += 100) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y + 30), road);
    }
    final path = Path()
      ..moveTo(size.width * .55, size.height * .23)
      ..lineTo(size.width * .50, size.height * .4)
      ..lineTo(size.width * .58, size.height * .60);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF00BFA5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
  }

  @override
  bool shouldRepaint(covariant _MapPreview oldDelegate) => false;
}

void main() {
  setUpAll(() async {
    await (FontLoader(
      'NotoSans',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
  });
  for (final width in [320.0, 390.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'HTML workspace layout, timeline seek and phase filter at $width/$brightness',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 1000));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final capture = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                fontFamily: 'NotoSans',
                brightness: brightness,
                useMaterial3: true,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xFF006B54),
                  brightness: brightness,
                ),
              ),
              home: RepaintBoundary(
                key: capture,
                child: ShipperMovementDetailScreen(
                  journey: const {
                    'ma_van_don': 'VEX463B497454FB',
                    'ho_ten': 'Phạm Hữu Tiến',
                    'nhan_vien_id': 2,
                    'don_hang_id': 9,
                  },
                  from: DateTime.utc(2026, 12, 30),
                  until: DateTime.utc(2026, 12, 31),
                  service: _Service(),
                  mapBuilder: (p) => Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(painter: _MapPreview()),
                      ),
                      Center(child: Text('Bản đồ điểm ${p.last['id']}')),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('journey-context-header')),
            findsOneWidget,
          );
          expect(find.text('Nhật ký tọa độ'), findsOneWidget);
          final timeline = find.byKey(const ValueKey('journey-timeline-panel'));
          final map = find.text('Bản đồ điểm 5');
          if (width >= 1000) {
            expect(
              tester.getTopLeft(timeline).dx,
              greaterThan(tester.getTopLeft(map).dx),
            );
          } else {
            expect(
              tester.getTopLeft(timeline).dy,
              greaterThan(tester.getTopLeft(map).dy),
            );
          }
          await tester.ensureVisible(
            find.byKey(const ValueKey('journey-point-2')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('journey-point-2')));
          await tester.pumpAndSettle();
          expect(find.text('Bản đồ điểm 2'), findsOneWidget);
          if (const bool.fromEnvironment('CAPTURE_MOVEMENT_UI') &&
              brightness == Brightness.light &&
              (width == 1280 || width == 390)) {
            for (final scroll in tester.stateList<ScrollableState>(
              find.byType(Scrollable),
            )) {
              scroll.position.jumpTo(0);
            }
            await tester.pumpAndSettle();
            final boundary =
                capture.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                'build/movement_workspace_${width.toInt()}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        },
      );
    }
  }
}
