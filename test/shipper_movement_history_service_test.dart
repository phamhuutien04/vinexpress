import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/services/shipper_movement_history_service.dart';
import 'package:vinexpress/services/shipper_service.dart';

void main() {
  test('history uses admin RPCs, UTC filters and point cursor', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test',
      httpClient: MockClient((r) async {
        requests.add(r);
        return http.Response(
          jsonEncode({
            'items': [
              {'id': 42, 'nguon': 'GIA_LAP'},
            ],
            'has_more': true,
          }),
          200,
          headers: {'content-type': 'application/json'},
          request: r,
        );
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    final service = ShipperMovementHistoryService(client: client);
    final from = DateTime.utc(2026, 1, 1), until = DateTime.utc(2026, 1, 2);
    final page = await service.lookup(
      from: from,
      until: until,
      query: ' VEX123 ',
      offset: 30,
    );
    expect(page.hasMore, true);
    expect(page.items.single['nguon'], 'GIA_LAP');
    expect(
      requests.first.url.path,
      endsWith('admin_tra_cuu_hanh_trinh_shipper'),
    );
    expect(
      jsonDecode(requests.first.body),
      containsPair('p_tu_khoa', 'VEX123'),
    );
    expect(jsonDecode(requests.first.body), containsPair('p_offset', 30));
    await service.points(
      employeeId: 5,
      orderId: 8,
      from: from,
      until: until,
      afterId: 42,
    );
    final params = jsonDecode(requests.last.body);
    expect(params, containsPair('p_nhan_vien_id', 5));
    expect(params, containsPair('p_don_hang_id', 8));
    expect(params, containsPair('p_sau_id', 42));
    expect(params, containsPair('p_tu', '2026-01-01T00:00:00.000Z'));
  });
  for (final code in ['PGRST202', '42501']) {
    test('explicit error $code, no fallback to table', () async {
      var calls = 0;
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test',
        httpClient: MockClient((r) async {
          calls++;
          return http.Response(
            jsonEncode({'code': code, 'message': 'denied'}),
            403,
            headers: {'content-type': 'application/json'},
            request: r,
          );
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);
      await expectLater(
        ShipperMovementHistoryService(
          client: client,
        ).lookup(from: DateTime.utc(2026), until: DateTime.utc(2026, 1, 2)),
        throwsA(
          isA<MovementHistoryException>().having(
            (e) => e.message,
            'friendly',
            contains(code == 'PGRST202' ? 'SQL 30' : 'quyền'),
          ),
        ),
      );
      expect(calls, 1);
    });
  }
  for (final source in ['GPS_THIET_BI', 'GIA_LAP', 'GPS_MOCK']) {
    test('record source $source with order and accuracy', () async {
      late http.Request request;
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test',
        httpClient: MockClient((r) async {
          request = r;
          return http.Response('', 204, request: r);
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);
      await ShipperService(client: client).recordMovement(
        orderId: 9,
        latitude: 10,
        longitude: 106,
        accuracyMeters: 6,
        source: source,
      );
      expect(request.url.path, endsWith('ghi_nhan_di_chuyen_shipper'));
      expect(jsonDecode(request.body), containsPair('p_nguon', source));
      expect(jsonDecode(request.body), containsPair('p_don_hang_id', 9));
      expect(jsonDecode(request.body), containsPair('p_do_chinh_xac_met', 6));
    });
  }
}
