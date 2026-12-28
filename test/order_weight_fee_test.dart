import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/services/order_service.dart';

void main() {
  setUp(OrderService.clearCache);

  for (final distance in [950.0, 30000.0, 30010.0]) {
    test('quote and creation share configured kg fee at $distance m', () async {
      final payloads = <Map<String, dynamic>>[];
      final client = MockClient((request) async {
        Object body;
        if (request.url.host == 'nominatim.openstreetmap.org') {
          body = [{'lat': '${10.77 + distance / 10000}', 'lon': '106.70'}];
        } else if (request.url.host == 'router.project-osrm.org') {
          body = {'routes': [{'distance': distance}]};
        } else if (request.url.path.endsWith('/lay_cau_hinh_phi_van_chuyen')) {
          body = {
            'phi_xe_may_moi_km': 5000,
            'phi_xe_tai': 30000,
            // Non-default value proves both vehicles read the same setting.
            'phi_moi_kg': 4200,
          };
        } else if (request.url.path.endsWith('/tao_don_hang_khach_hang')) {
          final params = jsonDecode(request.body) as Map<String, dynamic>;
          payloads.add(params);
          body = {'id': payloads.length, 'phi_van_chuyen': params['p_phi_van_chuyen']};
        } else {
          fail('Unexpected request: ${request.url}');
        }
        return http.Response(jsonEncode(body), 200,
          headers: {'content-type': 'application/json'}, request: request);
      });
      final supabase = SupabaseClient('https://example.supabase.co', 'test-key',
        httpClient: client,
        authOptions: const AuthClientOptions(autoRefreshToken: false));
      addTearDown(() async { await supabase.dispose(); client.close(); });
      final service = OrderService(client: supabase, httpClient: client,
        useDeviceGeocoder: false);
      final base = distance <= 30000 ? (distance / 1000 * 5000).round() : 30000;

      for (final weight in [0.5, 1.0, 1.9, 5.0, 100.0]) {
        final expected = base + (weight < 1 ? 0 : weight.floor()) * 4200;
        final quote = await service.calculateShippingQuote(
          senderAddress: 'Weight sender $distance',
          receiverAddress: 'Weight receiver $distance', weight: weight);
        expect(quote.shippingFee, expected);
        expect(quote.vehicle, distance <= 30000 ? 'XE_MAY' : 'XE_TAI');
        final order = await service.createOrder(
          senderName: 'Sender', senderPhone: '0900000001',
          senderAddress: 'Weight sender $distance', receiverName: 'Receiver',
          receiverPhone: '0900000002', receiverAddress: 'Weight receiver $distance',
          weight: weight, itemValue: 0, shippingFee: 1,
          cod: 20000, paymentMethod: 'VI');
        expect(payloads.last['p_can_nang'], weight);
        expect(payloads.last['p_phi_van_chuyen'], expected,
          reason: 'Recalculate instead of trusting a stale supplied quote');
        expect(order['phi_van_chuyen'], expected);
      }
    });
  }
}
