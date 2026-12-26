import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart' as native_geocoding;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';
import 'wallet_service.dart';

class OrderServiceException implements Exception {
  const OrderServiceException(this.message);
  final String message;
}

class OrderQuote {
  const OrderQuote({
    required this.distanceKm,
    required this.shippingFee,
    required this.vehicle,
  });

  final double distanceKm;
  final double shippingFee;
  final String vehicle;
}

class OrderService {
  OrderService({SupabaseClient? client, http.Client? httpClient, bool? useDeviceGeocoder})
      : _clientOverride = client,
        _httpClient = httpClient ?? _sharedHttpClient,
        _useDeviceGeocoder = useDeviceGeocoder ?? !kIsWeb;

  final SupabaseClient? _clientOverride;
  static final _sharedHttpClient = http.Client();
  final http.Client _httpClient;
  final bool _useDeviceGeocoder;
  static Future<void> _nominatimQueue = Future.value();
  static DateTime? _lastNominatimRequest;
  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  static const double directPricePerKm = 5000;
  static const double directDeliveryLimitKm = 30;
  static const double truckDefaultFee = 30000;
  static const double truckDefaultPricePerKg = 3000;

  static String? _cachedOrdersUid;
  static List<Map<String, dynamic>>? _cachedOrders;
  static DateTime? _cachedOrdersAt;
  static Future<List<Map<String, dynamic>>>? _inFlightOrders;

  static Map<String, dynamic>? _cachedFeeConfig;
  static DateTime? _cachedFeeConfigAt;
  static final Map<String, _Coordinates> _geocodeCache = {};
  static final Map<String, double> _routeDistanceCache = {};

  static const _ordersCacheTtl = Duration(seconds: 25);
  static const _feeConfigCacheTtl = Duration(minutes: 5);
  static const _diskOrdersPrefix = 'vinexpress_cached_orders_v1_';

  static List<Map<String, dynamic>>? get cachedCustomerOrders {
    final uid = SupabaseConfig.client.auth.currentUser?.id;
    if (uid == null || uid != _cachedOrdersUid) return null;
    return _cachedOrders;
  }

  /// Nạp nhanh danh sách đơn gần nhất từ bộ nhớ máy để Trang chủ hiện tức thì khi mở app.
  static Future<void> warmDiskCache(String uid) async {
    if (_cachedOrdersUid == uid && _cachedOrders != null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_diskOrdersPrefix$uid');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _cachedOrdersUid = uid;
        _cachedOrders = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
  }

  static Future<void> _saveDiskCache(
    String uid,
    List<Map<String, dynamic>> list,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final compact = list.take(30).toList();
      await prefs.setString('$_diskOrdersPrefix$uid', jsonEncode(compact));
    } catch (_) {}
  }

  static void invalidateOrdersCache() {
    _cachedOrders = null;
    _cachedOrdersAt = null;
    _inFlightOrders = null;
  }

  static void clearCache() {
    final oldUid = _cachedOrdersUid;
    _cachedOrdersUid = null;
    invalidateOrdersCache();
    _cachedFeeConfig = null;
    _cachedFeeConfigAt = null;
    if (oldUid != null) {
      SharedPreferences.getInstance().then((prefs) {
        prefs.remove('$_diskOrdersPrefix$oldUid');
      }).catchError((_) {});
    }
  }

  Future<List<Map<String, dynamic>>> getAvailableVouchers() async {
    try {
      final data = await _client.rpc('khach_hang_danh_sach_voucher');
      return List<Map<String, dynamic>>.from(
        (data as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } catch (_) {
      return const [];
    }
  }

  Future<Map<String, dynamic>> previewVoucher({
    required String code,
    required double shippingFee,
  }) async {
    try {
      final data = await _client.rpc(
        'kiem_tra_voucher',
        params: {
          'p_ma_voucher': code.trim().toUpperCase(),
          'p_phi_van_chuyen': shippingFee,
        },
      );
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      throw OrderServiceException(error.message);
    }
  }

  Future<Map<String, dynamic>> applyVoucherToOrder({
    required int orderId,
    required String code,
  }) async {
    try {
      final data = await _client.rpc(
        'ap_dung_voucher_don_hang',
        params: {
          'p_don_hang_id': orderId,
          'p_ma_voucher': code.trim().toUpperCase(),
        },
      );
      invalidateOrdersCache();
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      throw OrderServiceException(error.message);
    }
  }

  Future<List<Map<String, dynamic>>> getCustomerOrders({
    bool forceRefresh = false,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (_clientOverride == null && !forceRefresh && uid != null) {
      if (_cachedOrdersUid == uid &&
          _cachedOrders != null &&
          _cachedOrdersAt != null &&
          DateTime.now().difference(_cachedOrdersAt!) < _ordersCacheTtl) {
        return _cachedOrders!;
      }
      if (_inFlightOrders != null && _cachedOrdersUid == uid) {
        return _inFlightOrders!;
      }
    }

    Future<List<Map<String, dynamic>>> run() async {
      try {
        final data = await _client.rpc('don_hang_cua_khach_hang');
        final list = List<Map<String, dynamic>>.from(data as List);
        if (_clientOverride == null && uid != null) {
          _cachedOrdersUid = uid;
          _cachedOrders = list;
          _cachedOrdersAt = DateTime.now();
          _saveDiskCache(uid, list);
        }
        return list;
      } on PostgrestException catch (error) {
        throw OrderServiceException(error.message);
      } finally {
        if (_clientOverride == null) {
          _inFlightOrders = null;
        }
      }
    }

    final future = run();
    if (_clientOverride == null && uid != null) {
      _cachedOrdersUid = uid;
      _inFlightOrders = future;
    }
    return future;
  }

  Future<Map<String, dynamic>> getCustomerOrderTracking(int orderId) async {
    try {
      final data = await _client.rpc(
        'theo_doi_don_hang_khach_hang',
        params: {'p_don_hang_id': orderId},
      );
      final tracking = data is List && data.isNotEmpty
          ? Map<String, dynamic>.from(data.first as Map)
          : Map<String, dynamic>.from(data as Map);
      if (!tracking.containsKey('tracking_mode')) {
        throw const OrderServiceException(
          'Theo dõi đơn qua kho và xe tải chưa được cập nhật trên Supabase. '
          'Hãy chạy file patch_customer_long_distance_tracking.sql.',
        );
      }
      await _enrichHistoryEvidence(orderId, tracking);
      return tracking;
    } on OrderServiceException {
      rethrow;
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' ||
          error.message.contains('theo_doi_don_hang_khach_hang')) {
        throw const OrderServiceException(
          'Chức năng theo dõi chưa được cài trên Supabase. '
          'Hãy chạy file patch_customer_long_distance_tracking.sql.',
        );
      }
      throw OrderServiceException(error.message);
    }
  }

  Future<void> _enrichHistoryEvidence(
    int orderId,
    Map<String, dynamic> tracking,
  ) async {
    final rawList = tracking['lich_su'];
    if (rawList is! List || rawList.isEmpty) return;
    final items = rawList
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final alreadyHasEvidence = items.any(
      (item) => '${item['minh_chung'] ?? ''}'.trim().isNotEmpty,
    );
    if (alreadyHasEvidence) {
      tracking['lich_su'] = items;
      return;
    }
    try {
      final rows = await _client
          .from('nhat_ky_don_hang')
          .select('hanh_dong, trang_thai_moi, ghi_chu, minh_chung, thoi_gian')
          .eq('don_hang_id', orderId)
          .order('thoi_gian', ascending: false);
      final logs = List<Map<String, dynamic>>.from(rows as List);
      for (final item in items) {
        final ts = '${item['thoi_gian'] ?? ''}';
        final action = '${item['hanh_dong'] ?? ''}';
        final matched = logs.cast<Map<String, dynamic>?>().firstWhere(
          (log) =>
              log != null &&
              '${log['minh_chung'] ?? ''}'.trim().isNotEmpty &&
              ('${log['thoi_gian'] ?? ''}' == ts ||
                  '${log['hanh_dong'] ?? ''}' == action),
          orElse: () => null,
        );
        if (matched != null) {
          item['minh_chung'] = matched['minh_chung'];
        }
      }
      tracking['lich_su'] = items;
    } catch (_) {
      // Bỏ qua nếu RLS chưa cho phép đọc trực tiếp bảng nhat_ky_don_hang;
      // migration 20261210000000_customer_tracking_include_minh_chung.sql sẽ trả trực tiếp qua RPC.
    }
  }

  Future<void> cancelCustomerOrder({
    required int orderId,
    String? reason,
  }) async {
    try {
      await _client.rpc(
        'huy_don_hang_khach_hang',
        params: {'p_don_hang_id': orderId, 'p_ly_do': reason?.trim()},
      );
      invalidateOrdersCache();
      WalletService.invalidateCache();
    } on PostgrestException catch (error) {
      throw OrderServiceException(error.message);
    }
  }

  Future<void> rateDeliveredOrder({
    required int orderId,
    required int stars,
    String? comment,
  }) async {
    try {
      await _client.rpc(
        'danh_gia_shipper_don_hang',
        params: {
          'p_don_hang_id': orderId,
          'p_diem': stars,
          'p_binh_luan': comment?.trim(),
        },
      );
      invalidateOrdersCache();
    } on PostgrestException catch (error) {
      throw OrderServiceException(error.message);
    }
  }

  Future<OrderQuote> calculateShippingQuote({
    required String senderAddress,
    required String receiverAddress,
    double weight = 0,
    double? senderLatitude,
    double? senderLongitude,
  }) async {
    final route = await _calculateRoute(
      senderAddress,
      receiverAddress,
      senderCoordinates: senderLatitude != null && senderLongitude != null
          ? _Coordinates(latitude: senderLatitude, longitude: senderLongitude)
          : null,
    );
    final direct = route.distanceKm <= directDeliveryLimitKm;
    final fee = await _shippingFee(route.distanceKm, weight: weight);
    return OrderQuote(
      distanceKm: route.distanceKm,
      shippingFee: fee,
      vehicle: direct ? 'XE_MAY' : 'XE_TAI',
    );
  }

  Future<Map<String, dynamic>> createOrder({
    required String senderName,
    required String senderPhone,
    required String senderAddress,
    required String receiverName,
    required String receiverPhone,
    required String receiverAddress,
    required double weight,
    required double itemValue,
    required double shippingFee,
    required double cod,
    required String paymentMethod,
    double? senderLatitude,
    double? senderLongitude,
    String? note,
  }) async {
    try {
      final route = await _calculateRoute(
        senderAddress,
        receiverAddress,
        senderCoordinates: senderLatitude != null && senderLongitude != null
            ? _Coordinates(latitude: senderLatitude, longitude: senderLongitude)
            : null,
      );
      final calculatedShippingFee = await _shippingFee(
        route.distanceKm,
        weight: weight,
      );
      final data = await _client
          .rpc(
            'tao_don_hang_khach_hang',
            params: {
              'p_nguoi_gui_ten': senderName.trim(),
              'p_nguoi_gui_dia_chi': senderAddress.trim(),
              'p_nguoi_gui_sdt': _normalizePhone(senderPhone),
              'p_nguoi_nhan_ten': receiverName.trim(),
              'p_nguoi_nhan_dia_chi': receiverAddress.trim(),
              'p_nguoi_nhan_sdt': _normalizePhone(receiverPhone),
              'p_can_nang': weight,
              'p_gia_tri_hang': itemValue,
              'p_phi_van_chuyen': calculatedShippingFee,
              'p_cod': cod,
              'p_phuong_thuc_thanh_toan': paymentMethod,
              'p_khoang_cach_km': route.distanceKm,
              'p_nguoi_gui_vi_do': route.sender.latitude,
              'p_nguoi_gui_kinh_do': route.sender.longitude,
              'p_nguoi_nhan_vi_do': route.receiver.latitude,
              'p_nguoi_nhan_kinh_do': route.receiver.longitude,
              'p_ghi_chu': note?.trim(),
            },
          )
          .single();
      invalidateOrdersCache();
      WalletService.invalidateCache();
      final order = Map<String, dynamic>.from(data);
      order.addAll({
        'nguoi_gui_ten': senderName.trim(),
        'nguoi_gui_dia_chi': senderAddress.trim(),
        'nguoi_gui_sdt': _normalizePhone(senderPhone),
        'nguoi_nhan_ten': receiverName.trim(),
        'nguoi_nhan_dia_chi': receiverAddress.trim(),
        'nguoi_nhan_sdt': _normalizePhone(receiverPhone),
        'can_nang': weight,
        'gia_tri_hang': itemValue,
        'phi_van_chuyen':
            (order['phi_van_chuyen'] as num?)?.toDouble() ??
            calculatedShippingFee,
        'cod': cod,
        'phuong_thuc_thanh_toan': paymentMethod,
        'ghi_chu': note?.trim(),
      });
      return order;
    } on OrderServiceException {
      rethrow;
    } on PostgrestException catch (error) {
      throw OrderServiceException(error.message);
    } catch (_) {
      throw const OrderServiceException(
        'Không thể kết nối máy chủ. Vui lòng thử lại.',
      );
    }
  }

  String _normalizePhone(String phone) =>
      phone.replaceAll(RegExp(r'[^0-9+]'), '');

  Future<Map<String, dynamic>> _getShippingFeeConfigCached() async {
    if (_cachedFeeConfig != null &&
        _cachedFeeConfigAt != null &&
        DateTime.now().difference(_cachedFeeConfigAt!) < _feeConfigCacheTtl) {
      return _cachedFeeConfig!;
    }
    try {
      final data = await _client.rpc('lay_cau_hinh_phi_van_chuyen');
      final config = Map<String, dynamic>.from(data as Map);
      _cachedFeeConfig = config;
      _cachedFeeConfigAt = DateTime.now();
      return config;
    } on PostgrestException {
      return const {};
    }
  }

  Future<double> _directShippingFee(double distanceKm) async {
    final config = await _getShippingFeeConfigCached();
    var pricePerKm =
        (config['phi_xe_may_moi_km'] as num?)?.toDouble() ?? directPricePerKm;
    if (config.isEmpty) {
      try {
        final data = await _client.rpc('lay_phi_van_chuyen_xe_may').single();
        pricePerKm = (data['phi_van_chuyen'] as num).toDouble();
      } on PostgrestException {
        // Dùng mức mặc định trong lúc database chưa chạy migration cấu hình phí.
      }
    }
    return (distanceKm * pricePerKm).roundToDouble();
  }

  Future<double> _shippingFee(double distanceKm, {double weight = 0}) async {
    if (distanceKm > directDeliveryLimitKm) {
      final config = await _getShippingFeeConfigCached();
      final baseFee =
          (config['phi_xe_tai'] as num?)?.toDouble() ?? truckDefaultFee;
      final pricePerKg =
          (config['phi_moi_kg'] as num?)?.toDouble() ?? truckDefaultPricePerKg;
      final chargedKilograms = weight < 1 ? 0 : weight.floor();
      return baseFee + chargedKilograms * pricePerKg;
    }
    return _directShippingFee(distanceKm);
  }

  Future<_DeliveryRoute> _calculateRoute(
    String senderAddress,
    String receiverAddress, {
    _Coordinates? senderCoordinates,
  }) async {
    final results = await Future.wait([
      senderCoordinates != null
          ? Future.value(senderCoordinates)
          : _coordinatesForAddress(senderAddress),
      _coordinatesForAddress(receiverAddress),
    ]);
    final sender = results[0];
    final receiver = results[1];
    final meters = await _roadDistanceMeters(sender, receiver);
    final distanceKm = double.parse((meters / 1000).toStringAsFixed(2));
    return _DeliveryRoute(
      distanceKm: distanceKm,
      sender: sender,
      receiver: receiver,
    );
  }

  Future<double> _roadDistanceMeters(
    _Coordinates sender,
    _Coordinates receiver,
  ) async {
    final cacheKey =
        '${sender.latitude.toStringAsFixed(4)},${sender.longitude.toStringAsFixed(4)}>'
        '${receiver.latitude.toStringAsFixed(4)},${receiver.longitude.toStringAsFixed(4)}';
    final cached = _routeDistanceCache[cacheKey];
    if (cached != null) return cached;

    final path =
        '/route/v1/driving/${sender.longitude},${sender.latitude};'
        '${receiver.longitude},${receiver.latitude}';
    final uri = Uri.https('router.project-osrm.org', path, {
      'overview': 'false',
      'alternatives': 'false',
    });
    late http.Response response;
    try {
      response = await _httpClient.get(uri).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const OrderServiceException('Không kết nối được dịch vụ tính quãng đường. Hãy thử lại.');
    }
    if (response.statusCode != 200) {
      throw const OrderServiceException(
        'Không thể tính quãng đường giao hàng.',
      );
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    final routes = (data as Map<String, dynamic>)['routes'] as List?;
    if (routes == null || routes.isEmpty) {
      throw const OrderServiceException(
        'Không tìm thấy tuyến đường giữa hai địa chỉ.',
      );
    }
    final meters = (routes.first['distance'] as num).toDouble();
    if (_routeDistanceCache.length > 60) _routeDistanceCache.clear();
    _routeDistanceCache[cacheKey] = meters;
    return meters;
  }

  Future<_Coordinates> _coordinatesForAddress(String address) async {
    final normalizedKey = address.trim().toLowerCase();
    final cached = _geocodeCache[normalizedKey];
    if (cached != null) return cached;
    final resolved = await _resolveCoordinatesForAddress(address);
    if (_geocodeCache.length > 80) _geocodeCache.clear();
    _geocodeCache[normalizedKey] = resolved;
    return resolved;
  }

  Future<_Coordinates> _resolveCoordinatesForAddress(String address) async {
    // Shared mobile/web pipeline. Only native platforms have a device geocoder;
    // both can attempt the same direct Photon and Nominatim provider requests.
    final queries = <String>[
      address.trim(),
      _administrativeAddress(address),
    ].where((value) => value.isNotEmpty).toSet();

    for (final query in queries) {
      // Android/iOS dùng geocoder của thiết bị trước. Dịch vụ này thường có
      // dữ liệu địa chỉ Việt Nam mới hơn nguồn OpenStreetMap.
      final deviceCoordinates = await _coordinatesFromDeviceGeocoder(query);
      if (deviceCoordinates != null) return deviceCoordinates;

      try {
        final uri = Uri.https('photon.komoot.io', '/api/', {
          'q': '$query, Việt Nam',
          'limit': '1',
        });
        final response = await _httpClient
            .get(uri)
            .timeout(const Duration(seconds: 15));
        if (response.statusCode != 200) throw const FormatException();
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is! Map || decoded['features'] is! List) throw const FormatException();
        final features = decoded['features'] as List;
        if (features.isEmpty) throw const FormatException();
        final feature = Map<String, dynamic>.from(features.first as Map);
        final geometry = Map<String, dynamic>.from(
          feature['geometry'] as Map? ?? const {},
        );
        final coordinates = geometry['coordinates'];
        if (coordinates is! List || coordinates.length < 2) throw const FormatException();
        final longitude = (coordinates[0] as num?)?.toDouble();
        final latitude = (coordinates[1] as num?)?.toDouble();
        if (latitude != null && longitude != null &&
            latitude.isFinite && longitude.isFinite &&
            latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180) {
          return _Coordinates(latitude: latitude, longitude: longitude);
        }
      } catch (_) {
        // Thử truy vấn địa chỉ rút gọn tiếp theo.
      }

      // Do not skip this fallback when Photon returns an HTTP error or no result.
      final fallback = await _coordinatesFromNominatim(query);
      if (fallback != null) return fallback;
    }

    throw OrderServiceException(
      'Không tìm thấy tọa độ của địa chỉ: $address. '
      'Vui lòng chọn lại Tỉnh/Thành và Phường/Xã.',
    );
  }

  Future<_Coordinates?> _coordinatesFromDeviceGeocoder(String query) async {
    if (!_useDeviceGeocoder) return null;
    try {
      final results = await native_geocoding
          .locationFromAddress('$query, Việt Nam')
          .timeout(const Duration(seconds: 10));
      if (results.isEmpty) return null;
      return _Coordinates(
        latitude: results.first.latitude,
        longitude: results.first.longitude,
      );
    } catch (_) {
      return null;
    }
  }

  Future<_Coordinates?> _coordinatesFromNominatim(String query) async {
    final previous = _nominatimQueue;
    final finished = Completer<void>();
    _nominatimQueue = finished.future;
    await previous;
    try {
      final last = _lastNominatimRequest;
      if (last != null) {
        final remaining = 1100 - DateTime.now().difference(last).inMilliseconds;
        if (remaining > 0) await Future<void>.delayed(Duration(milliseconds: remaining));
      }
      _lastNominatimRequest = DateTime.now();
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': '$query, Việt Nam',
        'format': 'jsonv2',
        'limit': '1',
        'countrycodes': 'vn',
        'addressdetails': '0',
      });
      final response = await _httpClient
          .get(
            uri,
            headers: {
              if (!kIsWeb) 'User-Agent': 'VinExpress/1.0 (https://vinexpress.click)',
              'Accept-Language': 'vi',
            },
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List || decoded.isEmpty || decoded.first is! Map) {
        return null;
      }
      final result = Map<String, dynamic>.from(decoded.first as Map);
      final latitude = double.tryParse('${result['lat'] ?? ''}');
      final longitude = double.tryParse('${result['lon'] ?? ''}');
      if (latitude == null || longitude == null ||
          !latitude.isFinite || !longitude.isFinite ||
          latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
        return null;
      }
      return _Coordinates(latitude: latitude, longitude: longitude);
    } catch (_) {
      return null;
    } finally {
      finished.complete();
    }
  }

  String _administrativeAddress(String address) {
    final parts = address
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length <= 2) return address.trim();
    return parts.sublist(parts.length - 2).join(', ');
  }
}

class _Coordinates {
  const _Coordinates({required this.latitude, required this.longitude});
  final double latitude;
  final double longitude;
}

class _DeliveryRoute {
  const _DeliveryRoute({
    required this.distanceKm,
    required this.sender,
    required this.receiver,
  });
  final double distanceKm;
  final _Coordinates sender;
  final _Coordinates receiver;
}
