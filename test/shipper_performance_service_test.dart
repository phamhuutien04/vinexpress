import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/services/shipper_performance_service.dart';

void main() {
  test(
    'summary/detail share RPC, UTC period, employee/category and pagination',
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
              'summary': {'da_giao': 11, 'da_hoan': 3},
              'items': [
                {'nhan_vien_id': 2, 'da_giao': 11, 'da_hoan': 3},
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
      final service = ShipperPerformanceService(client: client);
      final page = await service.lookup(
        from: DateTime.utc(2026, 1, 1),
        until: DateTime.utc(2026, 2, 1),
        query: ' A ',
        offset: 50,
      );
      expect(page.summary['da_giao'], 11);
      expect(page.summary['da_hoan'], 3);
      expect(page.hasMore, true);
      expect(
        requests.first.url.path,
        endsWith('admin_hieu_suat_shipper_chang_ngan'),
      );
      expect(jsonDecode(requests.first.body), containsPair('p_tu_khoa', 'A'));
      expect(
        jsonDecode(requests.first.body),
        containsPair('p_tu', '2026-01-01T00:00:00.000Z'),
      );
      expect(jsonDecode(requests.first.body), containsPair('p_offset', 50));
      await service.lookup(employeeId: 2, kind: 'DA_HOAN');
      expect(jsonDecode(requests.last.body), containsPair('p_nhan_vien_id', 2));
      expect(jsonDecode(requests.last.body), containsPair('p_loai', 'DA_HOAN'));
      expect(jsonDecode(requests.last.body), containsPair('p_tu', null));
    },
  );
  for (final code in ['PGRST202', '42501', 'P0001']) {
    test(
      'error $code is not replaced by zero-count statistics or unscoped table query',
      () async {
        var calls = 0;
        final client = SupabaseClient(
          'https://example.supabase.co',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((r) async {
            calls++;
            return http.Response(
              jsonEncode({'code': code, 'message': 'Ngày không hợp lệ'}),
              403,
              headers: {'content-type': 'application/json'},
              request: r,
            );
          }),
        );
        addTearDown(client.dispose);
        await expectLater(
          ShipperPerformanceService(client: client).lookup(),
          throwsA(
            isA<ShipperPerformanceException>().having(
              (e) => e.message,
              'friendly',
              contains(
                code == 'PGRST202'
                    ? 'SQL 31'
                    : code == '42501'
                    ? 'quyền'
                    : 'Ngày',
              ),
            ),
          ),
        );
        expect(calls, 1);
      },
    );
  }
}
