import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class NavigationAddressService {
  NavigationAddressService({http.Client? client}) : _client = client;
  final http.Client? _client;

  Future<http.Response> _get(Uri uri, {Map<String, String>? headers}) =>
      (_client == null ? http.get(uri, headers: headers) : _client.get(uri, headers: headers))
          .timeout(const Duration(seconds: 10));

  LatLng? _point(dynamic latitude, dynamic longitude) {
    final lat = double.tryParse('$latitude');
    final lon = double.tryParse('$longitude');
    if (lat == null || lon == null || !lat.isFinite || !lon.isFinite ||
        lat < -90 || lat > 90 || lon < -180 || lon > 180) {
      return null;
    }
    return LatLng(lat, lon);
  }

  Future<LatLng?> resolve(String address) async {
    if (address.trim().isEmpty) return null;
    final query = '${address.trim()}, Việt Nam';
    // Nominatim first on both web and native; Photon is fallback only.
    try {
      final response = await _get(Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'jsonv2', 'q': query, 'countrycodes': 'vn', 'limit': '1',
      }), headers: {
        if (!kIsWeb) 'User-Agent': 'VinExpress/1.0 (com.vinexpress.app)',
      });
      if (response.statusCode == 200) {
        final results = jsonDecode(utf8.decode(response.bodyBytes));
        if (results is List && results.isNotEmpty && results.first is Map) {
          final point = _point(results.first['lat'], results.first['lon']);
          if (point != null) return point;
        }
      }
    } catch (_) {
      // Keep navigation usable when the preferred provider is unavailable.
    }
    try {
      final response = await _get(Uri.https('photon.komoot.io', '/api/', {
        'q': query, 'limit': '1',
      }));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes));
        final features = body['features'];
        if (features is List && features.isNotEmpty) {
          final coordinates = features.first['geometry']['coordinates'];
          if (coordinates is List && coordinates.length >= 2) {
            return _point(coordinates[1], coordinates[0]);
          }
        }
      }
    } catch (_) {}
    return null;
  }
}
