import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/services/order_service.dart';

void main() {
  setUp(OrderService.clearCache);
  for (final failure in [false, true]) {
    test(
      'fresh quote ${failure ? 'refuses cached price on RPC failure' : 'uses new configuration and explicit current GPS'}',
      () async {
        var configCalls = 0;
        final roadRequests = <String>[];
        final geocodeQueries = <String>[];
        final client = MockClient((request) async {
          Object body;
          var status = 200;
          if (request.url.path.endsWith('/lay_cau_hinh_phi_van_chuyen')) {
            configCalls++;
            if (configCalls > 1 && failure) {
              status = 503;
              body = {'code': 'SERVICE_UNAVAILABLE', 'message': 'test'};
            } else {
              body = {
                'phi_xe_may_moi_km': configCalls == 1 ? 5000 : 4000,
                'phi_moi_kg': configCalls == 1 ? 3000 : 2000,
                'phi_xe_tai': 30000,
              };
            }
          } else if (request.url.host == 'nominatim.openstreetmap.org') {
            geocodeQueries.add(request.url.queryParameters['q'] ?? '');
            body = [
              {'lat': '10.81', 'lon': '106.73'},
            ];
          } else if (request.url.host == 'router.project-osrm.org') {
            roadRequests.add(request.url.path);
            body = {
              'routes': [
                {'distance': 12000},
              ],
            };
          } else {
            fail('Unexpected request: ${request.url}');
          }
          return http.Response(
            jsonEncode(body),
            status,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        });
        final supabase = SupabaseClient(
          'https://example.supabase.co',
          'test',
          httpClient: client,
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        );
        addTearDown(supabase.dispose);
        final service = OrderService(
          client: supabase,
          httpClient: client,
          useDeviceGeocoder: false,
        );
        final old = await service.calculateShippingQuote(
          senderAddress: 'Do not geocode saved/profile origin',
          receiverAddress: 'Fresh destination $failure',
          weight: 2,
          senderLatitude: 10.77123,
          senderLongitude: 106.70123,
        );
        expect(old.shippingFee, 66000);
        final next = service.calculateFreshShippingQuote(
          senderAddress: 'Vị trí hiện tại',
          receiverAddress: 'Fresh destination $failure',
          weight: 2,
          senderLatitude: 10.78123,
          senderLongitude: 106.71123,
        );
        if (failure) {
          await expectLater(next, throwsA(isA<OrderServiceException>()));
        } else {
          expect((await next).shippingFee, 52000);
          expect(roadRequests.last, contains('106.71123,10.78123'));
        }
        expect(configCalls, 2);
        expect(
          geocodeQueries.any(
            (q) => q.contains('profile') || q.contains('hiện tại'),
          ),
          isFalse,
        );
      },
    );
  }
}
