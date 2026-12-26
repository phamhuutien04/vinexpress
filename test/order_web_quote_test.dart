import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/services/order_service.dart';

http.Response jsonResponse(Object body, http.Request request, [int status = 200]) => http.Response(
  jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: request,
);

void main() {
  for (final distance in [30000.0, 30010.0]) {
    test('web quote at $distance meters uses direct providers and 30 km policy', () async {
      final requests = <http.Request>[];
      var lookups = 0;
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.host == 'photon.komoot.io') {
          lookups++;
          return jsonResponse({'features': [{
            'geometry': {'coordinates': [105.8 + lookups / 1000,
              21 + distance / 10000 + lookups / 1000]},
          }]}, request);
        }
        if (request.url.host == 'router.project-osrm.org') {
          return jsonResponse({'routes': [{'distance': distance}]}, request);
        }
        if (request.url.path == '/rest/v1/rpc/lay_cau_hinh_phi_van_chuyen') {
          return jsonResponse({'phi_xe_may_moi_km': 5000, 'phi_xe_tai': 30000, 'phi_moi_kg': 3000}, request);
        }
        fail('Unexpected request: ${request.url}');
      });
      final supabase = SupabaseClient('https://example.supabase.co', 'test-key',
        httpClient: client, authOptions: const AuthClientOptions(autoRefreshToken: false));
      addTearDown(() async { await supabase.dispose(); client.close(); });
      final service = OrderService(client: supabase, httpClient: client, useDeviceGeocoder: false);
      final quote = await service.calculateShippingQuote(
        senderAddress: 'Điểm gửi $distance', receiverAddress: 'Điểm nhận $distance', weight: 1,
      );
      expect(lookups, 2);
      expect(quote.vehicle, distance == 30000 ? 'XE_MAY' : 'XE_TAI');
      expect(quote.shippingFee, distance == 30000 ? 150000 : 33000);
      expect(requests.any((r) => r.url.path.contains('/functions/')), isFalse);
      final count = requests.length;
      await service.calculateShippingQuote(
        senderAddress: 'Điểm gửi $distance', receiverAddress: 'Điểm nhận $distance', weight: 1,
      );
      expect(requests.length, count, reason: 'Reuse successful geocoding, route and fee cache');
    });
  }

  test('provider failure reports a useful error and never creates an order', () async {
    var createCalls = 0;
    final client = MockClient((request) async {
      if (request.url.path.contains('tao_don_hang')) createCalls++;
      return jsonResponse({'error': 'Dịch vụ tìm địa chỉ đang gián đoạn.'}, request, 503);
    });
    final supabase = SupabaseClient('https://example.supabase.co', 'test-key',
      httpClient: client, authOptions: const AuthClientOptions(autoRefreshToken: false));
    addTearDown(() async { await supabase.dispose(); client.close(); });
    final service = OrderService(client: supabase, httpClient: client, useDeviceGeocoder: false);
    await expectLater(service.calculateShippingQuote(
      senderAddress: 'Điểm gửi lỗi dịch vụ', receiverAddress: 'Điểm nhận lỗi dịch vụ',
    ), throwsA(isA<OrderServiceException>().having(
      (e) => e.message, 'message', contains('Không tìm thấy tọa độ'))));
    expect(createCalls, 0);
  });
  test('Photon HTTP failure falls back directly to Nominatim without Edge Functions', () async {
    var fallbackCalls = 0;
    final client = MockClient((request) async {
      if (request.url.host == 'photon.komoot.io') return jsonResponse({}, request, 503);
      if (request.url.host == 'nominatim.openstreetmap.org') {
        fallbackCalls++;
        return jsonResponse([{'lat': '20.98', 'lon': '105.75'}], request);
      }
      if (request.url.host == 'router.project-osrm.org') {
        return jsonResponse({'routes': [{'distance': 12000}]}, request);
      }
      if (request.url.path.contains('/rpc/lay_cau_hinh_phi_van_chuyen')) {
        return jsonResponse({'phi_xe_may_moi_km': 5000}, request);
      }
      fail('Unexpected request: ${request.url}');
    });
    final supabase = SupabaseClient('https://example.supabase.co', 'test-key',
      httpClient: client, authOptions: const AuthClientOptions(autoRefreshToken: false));
    addTearDown(() async { await supabase.dispose(); client.close(); });
    final quote = await OrderService(client: supabase, httpClient: client,
      useDeviceGeocoder: false).calculateShippingQuote(
        senderAddress: 'Điểm gửi thử dự phòng', receiverAddress: 'Điểm nhận thử dự phòng',
      );
    expect(fallbackCalls, 2);
    expect(quote.distanceKm, 12);
    expect(quote.shippingFee, 60000);
  });
}
