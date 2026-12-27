import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vinexpress/services/navigation_address_service.dart';

void main() {
  test('Nominatim success does not call Photon', () async {
    final calls = <String>[];
    final service = NavigationAddressService(client: MockClient((request) async {
      calls.add(request.url.host);
      return http.Response('[{"lat":"10.77","lon":"106.7"}]', 200);
    }));
    final point = await service.resolve('12 Nguyễn Huệ');
    expect(point?.latitude, 10.77);
    expect(calls, ['nominatim.openstreetmap.org']);
  });

  for (final first in [http.Response('[]', 200), http.Response('unavailable', 503)]) {
    test('Photon fallback after Nominatim response ${first.statusCode} ${first.body}', () async {
      final calls = <String>[];
      final service = NavigationAddressService(client: MockClient((request) async {
        calls.add(request.url.host);
        if (calls.length == 1) return first;
        return http.Response(jsonEncode({'features': [{'geometry': {'coordinates': [106.7, 10.77]}}]}), 200);
      }));
      final point = await service.resolve('12 Nguyễn Huệ');
      expect(point?.longitude, 106.7);
      expect(calls, ['nominatim.openstreetmap.org', 'photon.komoot.io']);
    });
  }
  test('empty address does not call either provider', () async {
    final service = NavigationAddressService(client: MockClient((_) async => throw StateError('Unexpected request')));
    expect(await service.resolve('  '), isNull);
  });
}
