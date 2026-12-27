import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/services/admin_service.dart';
import 'package:vinexpress/widgets/violation_revocation_dialog.dart';
import 'package:vinexpress/widgets/violation_sheets.dart';

void main() {
  testWidgets('revocation requires a reason and returns it only after confirmation', (tester) async {
    String? reason;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () async => reason = await showDialog<String>(context: context,
        builder: (_) => const ViolationRevocationDialog(points: 3, employeeName: 'Test Shipper')),
      child: const Text('Gỡ'),
    )))));
    await tester.tap(find.text('Gỡ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận gỡ điểm'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập lý do gỡ điểm.'), findsOneWidget);
    expect(reason, isNull);
    await tester.enterText(find.byType(TextFormField), '  Khiếu nại hợp lệ  ');
    await tester.tap(find.text('Xác nhận gỡ điểm'));
    await tester.pumpAndSettle();
    expect(reason, 'Khiếu nại hợp lệ');
    expect(find.byType(ViolationRevocationDialog), findsNothing);
  });

  testWidgets('revoked history stays visible with audit and no second revoke button', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ViolationItemCard(
      item: const {'so_diem': 3, 'loai_vi_pham': 'KHAC', 'ly_do': 'Lý do vi phạm gốc',
        'da_go': true, 'nguoi_go': 'Test Admin', 'ngay_go': '2026-12-26T10:00:00Z', 'ly_do_go': 'Khiếu nại hợp lệ'},
      onDelete: () => fail('Must not revoke twice'),
    )))));
    expect(find.text('Đã gỡ'), findsOneWidget);
    expect(find.text('Lý do vi phạm gốc'), findsOneWidget);
    expect(find.textContaining('Gỡ bởi Test Admin'), findsOneWidget);
    expect(find.text('Lý do gỡ: Khiếu nại hợp lệ'), findsOneWidget);
    expect(find.byTooltip('Gỡ điểm vi phạm'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('service only calls audited revocation RPC', () async {
    final paths = <String>[];
    final client = SupabaseClient('https://example.test', 'test-key', httpClient: MockClient((request) async {
      paths.add(request.url.path);
      expect(jsonDecode(request.body), {'p_vi_pham_id': 42, 'p_ly_do': 'Khiếu nại hợp lệ'});
      return http.Response('', 204, request: request);
    }));
    addTearDown(client.dispose);
    await AdminService(client: client).revokeViolation(violationId: 42, reason: ' Khiếu nại hợp lệ ');
    expect(paths, ['/rest/v1/rpc/admin_go_diem_vi_pham']);
  });

  test('missing migration never falls back to destructive deletion', () async {
    final paths = <String>[];
    final client = SupabaseClient('https://example.test', 'test-key', httpClient: MockClient((request) async {
      paths.add(request.url.path);
      return http.Response(jsonEncode({'code': 'PGRST202', 'message': 'missing rpc'}), 404,
        headers: {'content-type': 'application/json'}, request: request);
    }));
    addTearDown(client.dispose);
    await expectLater(AdminService(client: client).revokeViolation(violationId: 42, reason: 'test reason'),
      throwsA(isA<AdminServiceException>()));
    expect(paths, ['/rest/v1/rpc/admin_go_diem_vi_pham']);
  });
}
