import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/services/operations_audit_service.dart';

void main() {
  test('lookup sends scoped filters and pagination, preserving original actor', () async {
    late Map<String, dynamic> params;
    final httpClient = MockClient((request) async {
      expect(request.url.path, '/rest/v1/rpc/tra_cuu_thao_tac_kho');
      params = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({'items': [
        {'event_id': 'seal-1', 'ten_nhan_vien': 'Nhân viên A', 'kho_id': 7},
      ], 'has_more': true}), 200, headers: {'content-type': 'application/json'}, request: request);
    });
    final client = SupabaseClient('https://example.supabase.co', 'test', httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false));
    addTearDown(client.dispose);
    final page = await OperationsAuditService(client: client).lookup(warehouseId: 7,
      query: ' SEAL-ABC ', kind: 'NIEM_PHONG', offset: 50,
      from: DateTime.utc(2026,12,28), until: DateTime.utc(2026,12,30));
    expect(params, containsPair('p_kho_id', 7));
    expect(params['p_tu_khoa'], 'SEAL-ABC');
    expect(params['p_loai'], 'NIEM_PHONG');
    expect(params['p_offset'], 50);
    expect(params['p_limit'], 50);
    expect(params['p_tu'], '2026-12-28T00:00:00.000Z');
    expect(params['p_den'], '2026-12-30T00:00:00.000Z');
    expect(page.items.single['ten_nhan_vien'], 'Nhân viên A');
    expect(page.hasMore, isTrue);
  });

  for (final code in ['PGRST202','42501','P0001']) {
    test('$code is an explicit failure, not an empty history or direct-table fallback', () async {
      var calls = 0;
      final httpClient = MockClient((request) async {
        calls++;
        return http.Response(jsonEncode({'code': code,
          'message': 'Kho không thuộc phạm vi quản lý', 'details': null, 'hint': null}),
          code == 'PGRST202' ? 404 : 403, headers: {'content-type': 'application/json'}, request: request);
      });
      final client = SupabaseClient('https://example.supabase.co', 'test', httpClient: httpClient,
        authOptions: const AuthClientOptions(autoRefreshToken: false));
      addTearDown(client.dispose);
      await expectLater(OperationsAuditService(client: client).lookup(warehouseId: 7),
        throwsA(isA<OperationsAuditException>().having((e) => e.message, 'message',
          contains(code == 'PGRST202' ? 'SQL 29' : code == '42501' ? 'quyền' : 'phạm vi'))));
      expect(calls, 1);
    });
  }
}
