import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/shared/operations_audit_screen.dart';
import 'package:vinexpress/services/operations_audit_service.dart';

Map<String, dynamic> event(String id, {String actor = 'Nhân viên A'}) => {
  'event_id': id, 'loai': 'NIEM_PHONG', 'hanh_dong': 'Đóng seal xe',
  'ten_nhan_vien': actor, 'nhan_vien_id': 12, 'thoi_gian': '2026-12-29T10:00:00Z',
  'ten_kho': 'Kho trung tâm Sài Gòn', 'kho_id': 7,
  'ma_van_don': 'VEX123', 'ma_chuyen': 'CX123', 'bien_so_xe': '29C12345',
  'ma_niem_phong': 'SEAL123', 'ghi_chu': 'Thông tin bàn giao đã ghi nhận',
};

class _Service extends OperationsAuditService {
  final calls = <Map<String,dynamic>>[];
  Future<OperationsAuditPage> Function(Map<String,dynamic>)? respond;
  @override
  Future<OperationsAuditPage> lookup({int? warehouseId, String query = '', String? kind,
    DateTime? from, DateTime? until, int offset = 0}) async {
    final args = {'warehouseId': warehouseId, 'query': query, 'kind': kind, 'offset': offset};
    calls.add(args);
    if (respond != null) return respond!(args);
    return OperationsAuditPage(items: [event('seal-1')], hasMore: false);
  }
}

void main() {
  for (final width in [320.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('audit shows actor, parcel, trip, seal at $width/$brightness', (tester) async {
        tester.view.physicalSize = Size(width, 1800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final service = _Service();
        await tester.pumpWidget(MaterialApp(theme: ThemeData(brightness: brightness), home: Scaffold(
          body: OperationsAuditView(warehouseId: 7, warehouseName: 'Kho Sài Gòn', service: service))));
        await tester.pumpAndSettle();
        expect(find.text('Nhân viên A · NV #12'), findsOneWidget);
        expect(find.text('Kiện: VEX123'), findsOneWidget);
        expect(find.text('Chuyến: CX123'), findsOneWidget);
        expect(find.text('Xe: 29C12345'), findsOneWidget);
        expect(find.text('Mã seal: SEAL123'), findsOneWidget);
        expect(service.calls.single['warehouseId'], 7);
        await tester.enterText(find.byType(TextField), 'CX123');
        await tester.pump(const Duration(milliseconds: 401));
        await tester.pumpAndSettle();
        expect(service.calls.last['query'], 'CX123');
        expect(service.calls.last['warehouseId'], 7);
        await tester.tap(find.text('Tất cả thao tác'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mở niêm phong xe').last);
        await tester.pumpAndSettle();
        expect(service.calls.last['kind'], 'MO_NIEM_PHONG');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('admin global scope loads more and keeps earlier records', (tester) async {
    final service = _Service()..respond = (args) async => args['offset'] == 0
      ? OperationsAuditPage(items: [event('one')], hasMore: true)
      : OperationsAuditPage(items: [event('two', actor: 'Nhân viên B')], hasMore: false);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OperationsAuditView(service: service))));
    await tester.pumpAndSettle();
    expect(find.text('Phạm vi: toàn hệ thống'), findsOneWidget);
    await tester.ensureVisible(find.text('Tải thêm thao tác'));
    await tester.tap(find.text('Tải thêm thao tác'));
    await tester.pumpAndSettle();
    expect(service.calls.last['warehouseId'], isNull);
    expect(service.calls.last['offset'], 1);
    expect(find.text('Đã tải 2 thao tác'), findsOneWidget);
    expect(find.text('Nhân viên A · NV #12'), findsOneWidget);
    expect(find.text('Nhân viên B · NV #12'), findsOneWidget);
  });

  testWidgets('permission or migration failure is not displayed as no history', (tester) async {
    var failed = true;
    final service = _Service()..respond = (_) async {
      if (failed) throw const OperationsAuditException('Cần chạy SQL 29');
      return const OperationsAuditPage(items: [], hasMore: false);
    };
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OperationsAuditView(service: service))));
    await tester.pumpAndSettle();
    expect(find.text('Cần chạy SQL 29'), findsOneWidget);
    expect(find.text('Không có thao tác phù hợp với bộ lọc.'), findsNothing);
    failed = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Không có thao tác phù hợp với bộ lọc.'), findsOneWidget);
  });

  testWidgets('late search result cannot overwrite newer filter result', (tester) async {
    final pending = Completer<OperationsAuditPage>();
    final service = _Service()..respond = (args) async => args['query'] == 'old'
      ? pending.future : OperationsAuditPage(items: [event('new', actor: 'Kết quả mới')], hasMore: false);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OperationsAuditView(service: service))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'old');
    await tester.pump(const Duration(milliseconds: 401));
    await tester.enterText(find.byType(TextField), 'new');
    await tester.pump(const Duration(milliseconds: 401));
    await tester.pumpAndSettle();
    pending.complete(OperationsAuditPage(items: [event('old', actor: 'Kết quả cũ')], hasMore: false));
    await tester.pumpAndSettle();
    expect(find.text('Kết quả mới · NV #12'), findsOneWidget);
    expect(find.text('Kết quả cũ · NV #12'), findsNothing);
  });
}
