import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/services/warehouse_staff_performance_service.dart';

void main() {
  test(
    'warehouse scope, UTC period, role and detail filters are sent to same endpoint',
    () async {
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((r) async {
          requests.add(r);
          return http.Response(
            jsonEncode({
              'summary': {'da_lay': 5, 'da_giao': 7},
              'items': [
                {'nhan_vien_id': 2},
              ],
              'has_more': true,
            }),
            200,
            headers: {'content-type': 'application/json'},
            request: r,
          );
        }),
      );
      addTearDown(client.dispose);
      final service = WarehouseStaffPerformanceService(client: client);
      final page = await service.lookup(
        warehouseId: 4,
        from: DateTime.utc(2026, 1, 1),
        until: DateTime.utc(2026, 2, 1),
        role: 'NHAN_VIEN_LAY_HANG',
        query: ' 0902 ',
        offset: 50,
      );
      expect(page.summary['da_lay'], 5);
      expect(page.hasMore, true);
      expect(
        requests.first.url.path,
        endsWith('quan_ly_kho_hieu_suat_giao_nhan'),
      );
      final args = jsonDecode(requests.first.body);
      expect(args, containsPair('p_kho_id', 4));
      expect(args, containsPair('p_tu_khoa', '0902'));
      expect(args, containsPair('p_vai_tro', 'NHAN_VIEN_LAY_HANG'));
      expect(args, containsPair('p_tu', '2026-01-01T00:00:00.000Z'));
      expect(args, containsPair('p_offset', 50));
      await service.lookup(
        warehouseId: 4,
        from: DateTime.utc(2026, 1, 1),
        until: DateTime.utc(2026, 2, 1),
        employeeId: 2,
        kind: 'DA_HOAN',
      );
      expect(jsonDecode(requests.last.body), containsPair('p_nhan_vien_id', 2));
      expect(jsonDecode(requests.last.body), containsPair('p_loai', 'DA_HOAN'));
    },
  );
  for (final code in ['PGRST202', '42501', 'P0001']) {
    test(
      '$code is a visible failure, no zero-count or direct-table fallback',
      () async {
        var calls = 0;
        final client = SupabaseClient(
          'https://example.supabase.co',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((r) async {
            calls++;
            return http.Response(
              jsonEncode({
                'code': code,
                'message': 'Kho không thuộc phạm vi quản lý',
              }),
              403,
              headers: {'content-type': 'application/json'},
              request: r,
            );
          }),
        );
        addTearDown(client.dispose);
        await expectLater(
          WarehouseStaffPerformanceService(client: client).lookup(
            warehouseId: 4,
            from: DateTime.utc(2026),
            until: DateTime.utc(2026, 2),
          ),
          throwsA(
            isA<WarehouseStaffPerformanceException>().having(
              (e) => e.message,
              'message',
              contains(
                code == 'PGRST202'
                    ? 'SQL 32'
                    : code == '42501'
                    ? 'quyền'
                    : 'phạm vi',
              ),
            ),
          ),
        );
        expect(calls, 1);
      },
    );
  }
}
