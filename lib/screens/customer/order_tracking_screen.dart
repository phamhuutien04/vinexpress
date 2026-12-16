import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../core/constants/app_colors.dart';
import '../../services/order_service.dart';
import '../../widgets/evidence_image_dialog.dart';
import '../../widgets/vietnam_island_markers.dart';
import 'widgets/customer_design.dart';

class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  final _service = OrderService();
  final _mapController = MapController();
  final Map<String, LatLng?> _geocodeCache = {};
  Timer? _timer;
  Map<String, dynamic>? _tracking;
  LatLng? _currentPoint;
  LatLng? _destinationPoint;
  List<LatLng> _route = const [];
  double? _distanceKm;
  int? _etaMinutes;
  String? _routeSignature;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final tracking = await _service.getCustomerOrderTracking(widget.orderId);
      final current = await _trackingPoint(
        tracking,
        latKey: 'vi_tri_vi_do',
        lngKey: 'vi_tri_kinh_do',
        addressKey: 'vi_tri_dia_chi',
      );
      final destination = await _trackingPoint(
        tracking,
        latKey: 'diem_den_vi_do',
        lngKey: 'diem_den_kinh_do',
        addressKey: 'diem_den_dia_chi',
      );
      if (!mounted) return;
      setState(() {
        _tracking = tracking;
        _currentPoint = current;
        _destinationPoint = destination;
        _loading = false;
        _error = null;
      });
      await _updateRoute(current, destination);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error is OrderServiceException
            ? error.message
            : 'Không thể cập nhật hành trình đơn hàng.';
      });
    } finally {
      _refreshing = false;
    }
  }

  Future<LatLng?> _trackingPoint(
    Map<String, dynamic> data, {
    required String latKey,
    required String lngKey,
    required String addressKey,
  }) async {
    final lat = (data[latKey] as num?)?.toDouble();
    final lng = (data[lngKey] as num?)?.toDouble();
    if (lat != null && lng != null) return LatLng(lat, lng);
    final address = '${data[addressKey] ?? ''}'.trim();
    return address.isEmpty ? null : _geocode(address);
  }

  Future<LatLng?> _geocode(String address) async {
    if (_geocodeCache.containsKey(address)) return _geocodeCache[address];
    try {
      final response = await http
          .get(
            Uri.https('photon.komoot.io', '/api/', {
              'q': '$address, Việt Nam',
              'limit': '1',
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      final features = (json as Map<String, dynamic>)['features'] as List?;
      if (features == null || features.isEmpty) return null;
      final geometry = Map<String, dynamic>.from(
        (features.first as Map)['geometry'] as Map,
      );
      final pair = geometry['coordinates'] as List;
      final point = LatLng(
        (pair[1] as num).toDouble(),
        (pair[0] as num).toDouble(),
      );
      final result = _isInVietnam(point) ? point : null;
      _geocodeCache[address] = result;
      return result;
    } catch (_) {
      return null;
    }
  }

  bool _isInVietnam(LatLng point) =>
      point.latitude >= 8 &&
      point.latitude <= 24 &&
      point.longitude >= 102 &&
      point.longitude <= 110;

  Future<void> _updateRoute(LatLng? from, LatLng? to) async {
    if (from == null || to == null) {
      if (!mounted) return;
      setState(() {
        _route = const [];
        _distanceKm = null;
        _etaMinutes = null;
      });
      return;
    }
    final signature =
        '${from.latitude.toStringAsFixed(3)},${from.longitude.toStringAsFixed(3)};'
        '${to.latitude.toStringAsFixed(3)},${to.longitude.toStringAsFixed(3)}';
    if (_routeSignature != signature) {
      await _loadRoadRoute(from, to);
      _routeSignature = signature;
    }
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: [from, to, ..._route],
          padding: const EdgeInsets.fromLTRB(42, 55, 42, 55),
          maxZoom: 16,
        ),
      );
    });
  }

  Future<void> _loadRoadRoute(LatLng from, LatLng to) async {
    try {
      final points = _vietnamRoadPoints(from, to);
      final coordinates = points
          .map((point) => '${point.longitude},${point.latitude}')
          .join(';');
      final response = await http
          .get(
            Uri.https(
              'router.project-osrm.org',
              '/route/v1/driving/$coordinates',
              {'overview': 'full', 'geometries': 'geojson'},
            ),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return;
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      final routes = (json as Map<String, dynamic>)['routes'] as List?;
      if (routes == null || routes.isEmpty) return;
      final route = Map<String, dynamic>.from(routes.first as Map);
      final geometry = Map<String, dynamic>.from(route['geometry'] as Map);
      _route = (geometry['coordinates'] as List).map((value) {
        final pair = value as List;
        return LatLng((pair[1] as num).toDouble(), (pair[0] as num).toDouble());
      }).toList();
      _distanceKm = (route['distance'] as num).toDouble() / 1000;
      _etaMinutes = ((route['duration'] as num).toDouble() / 60).ceil();
    } catch (_) {
      // Vẫn hiển thị hai vị trí nếu dịch vụ tuyến đường tạm thời không phản hồi.
    }
  }

  List<LatLng> _vietnamRoadPoints(LatLng from, LatLng to) {
    const corridor = <LatLng>[
      LatLng(10.7769, 106.7009),
      LatLng(10.9805, 108.2615),
      LatLng(12.2388, 109.1967),
      LatLng(13.7820, 109.2194),
      LatLng(15.1214, 108.8044),
      LatLng(16.0544, 108.2022),
      LatLng(17.4689, 106.6223),
      LatLng(18.6796, 105.6813),
      LatLng(19.8067, 105.7852),
      LatLng(21.0285, 105.8542),
    ];
    final distance = const Distance().as(LengthUnit.Kilometer, from, to);
    if (distance < 280) return [from, to];
    final minLat = from.latitude < to.latitude ? from.latitude : to.latitude;
    final maxLat = from.latitude > to.latitude ? from.latitude : to.latitude;
    var middle = corridor
        .where((p) => p.latitude > minLat + .12 && p.latitude < maxLat - .12)
        .toList();
    if (to.latitude < from.latitude) middle = middle.reversed.toList();
    return [from, ...middle, to];
  }

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);

  @override
  Widget build(BuildContext context) {
    final data = _tracking;
    final topPad = MediaQuery.paddingOf(context).top;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0A1413) : const Color(0xFFF5F9F9);

    return Scaffold(
      backgroundColor: pageBg,
      body: Column(
        children: [
          // Top Jade Gradient Header
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_jadeDeep, _jadePrimary, _jadeDeep],
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0x22005B4F),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(14, topPad + 12, 14, 14),
              child: Row(
                children: [
                  Material(
                    color: _jadeDeep.withValues(alpha: .9),
                    shape: CircleBorder(
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: .25),
                      ),
                    ),
                    child: InkWell(
                      onTap: () => Navigator.of(context).maybePop(),
                      customBorder: const CircleBorder(),
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Theo dõi hành trình',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          data == null
                              ? 'Đang tải vận đơn...'
                              : '${data['ma_van_don']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _jadeDeep.withValues(alpha: .9),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .25),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 6.5,
                          height: 6.5,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: _jadeBright,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Trực tiếp',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Map + Bottom Details Sheet
          Expanded(
            child: _loading
                ? const _TrackingSkeleton()
                : _error != null && data == null
                ? _ErrorView(message: _error!, retry: _refresh)
                : _TrackingBody(
                    data: data!,
                    current: _currentPoint,
                    destination: _destinationPoint,
                    route: _route,
                    mapController: _mapController,
                    distanceKm: _distanceKm,
                    etaMinutes: _etaMinutes,
                    error: _error,
                  ),
          ),
        ],
      ),
    );
  }
}

class _TrackingBody extends StatelessWidget {
  const _TrackingBody({
    required this.data,
    required this.current,
    required this.destination,
    required this.route,
    required this.mapController,
    required this.distanceKm,
    required this.etaMinutes,
    required this.error,
  });

  final Map<String, dynamic> data;
  final LatLng? current;
  final LatLng? destination;
  final List<LatLng> route;
  final MapController mapController;
  final double? distanceKm;
  final int? etaMinutes;
  final String? error;

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeBorder = Color(0xFFCBEAE5);

  void _zoomBy(double delta) {
    try {
      final cam = mapController.camera;
      final nextZoom = (cam.zoom + delta).clamp(4.0, 18.5);
      mapController.move(cam.center, nextZoom);
    } catch (_) {}
  }

  void _recenter() {
    if (current == null) return;
    try {
      mapController.move(current!, 14);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ctrlBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final ctrlBorder = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final ctrlIcon = isDark ? _jadeBright : _jadeDeep;

    return Column(
      children: [
        Expanded(
          child: current == null
              ? _WaitingForPosition(data: data)
              : Stack(
                  children: [
                    FlutterMap(
                      mapController: mapController,
                      options: MapOptions(
                        initialCenter: current!,
                        initialZoom: 13,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          fallbackUrl:
                              'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                          userAgentPackageName: 'com.example.vinexpress',
                          maxZoom: 19,
                        ),
                        if (route.isNotEmpty)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: route,
                                strokeWidth: 6.5,
                                color: _jadeBright,
                                borderStrokeWidth: 2.5,
                                borderColor: _jadeDeep.withValues(alpha: .3),
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            ...vietnamIslandMarkers,
                            Marker(
                              point: current!,
                              width: 52,
                              height: 52,
                              child: _MapPin(
                                icon: data['tracking_mode'] == 'XE_TAI'
                                    ? Icons.local_shipping
                                    : data['tracking_mode'] == 'KHO'
                                    ? Icons.warehouse
                                    : Icons.two_wheeler_rounded,
                                color: _jadePrimary,
                              ),
                            ),
                            if (destination != null)
                              Marker(
                                point: destination!,
                                width: 52,
                                height: 52,
                                child: const _MapPin(
                                  icon: Icons.location_on,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),

                    // Floating Map Controls (Recenter + Zoom In/Out)
                    Positioned(
                      right: 14,
                      bottom: 18,
                      child: Column(
                        children: [
                          Material(
                            color: ctrlBg,
                            elevation: 3,
                            shadowColor: Colors.black26,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: ctrlBorder),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: _recenter,
                              child: SizedBox(
                                width: 40,
                                height: 40,
                                child: Icon(
                                  Icons.my_location_rounded,
                                  size: 20,
                                  color: ctrlIcon,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Material(
                            color: ctrlBg,
                            elevation: 3,
                            shadowColor: Colors.black26,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: ctrlBorder),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                InkWell(
                                  onTap: () => _zoomBy(1.2),
                                  child: SizedBox(
                                    width: 40,
                                    height: 36,
                                    child: Icon(
                                      Icons.add_rounded,
                                      size: 19,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F2421),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 40,
                                  height: 1,
                                  color: ctrlBorder,
                                ),
                                InkWell(
                                  onTap: () => _zoomBy(-1.2),
                                  child: SizedBox(
                                    width: 40,
                                    height: 36,
                                    child: Icon(
                                      Icons.remove_rounded,
                                      size: 19,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F2421),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        _TrackingSummary(
          data: data,
          distanceKm: distanceKm,
          etaMinutes: etaMinutes,
          error: error,
        ),
      ],
    );
  }
}

class _TrackingSummary extends StatelessWidget {
  const _TrackingSummary({
    required this.data,
    required this.distanceKm,
    required this.etaMinutes,
    required this.error,
  });

  final Map<String, dynamic> data;
  final double? distanceKm;
  final int? etaMinutes;
  final String? error;

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTint = Color(0xFFE0F7F4);
  static const _jadeTintSoft = Color(0xFFF2FAFA);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _inkPrimary = Color(0xFF0F2421);
  static const _inkSecondary = Color(0xFF4A6360);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final subtleBg = isDark
        ? _jadePrimary.withValues(alpha: .16)
        : _jadeTintSoft;
    final iconBg = isDark ? _jadePrimary.withValues(alpha: .2) : _jadeTint;
    final jadeText = isDark ? _jadeBright : _jadeDeep;
    final inkPrimary = isDark ? const Color(0xFFF1FAF9) : _inkPrimary;
    final inkSecondary = isDark ? const Color(0xFF93B3AE) : _inkSecondary;

    final mode = '${data['tracking_mode'] ?? 'SHIPPER'}';
    final updated = DateTime.tryParse(
      '${data['vi_tri_cap_nhat_luc']}',
    )?.toLocal();
    final title = switch (mode) {
      'XE_TAI' => 'Đang trên xe ${data['bien_so_xe'] ?? ''}',
      'KHO' => 'Đang ở ${data['vi_tri_ten'] ?? 'kho trung chuyển'}',
      _ => '${data['vi_tri_ten'] ?? 'Đang chờ nhân viên cập nhật'}',
    };
    final subtitle = mode == 'KHO'
        ? 'Kiện hàng đang được xử lý tại kho'
        : mode == 'XE_TAI'
        ? 'Vị trí xe được cập nhật tự động'
        : 'Vị trí nhân viên đang giữ kiện';
    final history = (data['lich_su'] as List?) ?? const [];

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 350),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: cardBorder)),
        boxShadow: [
          BoxShadow(
            color: _jadeDeep.withValues(alpha: isDark ? 0.3 : 0.08),
            blurRadius: 22,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag Pill Indicator
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: cardBorder,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),

              // Driver / Warehouse Info Row
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Icon(
                      mode == 'XE_TAI'
                          ? Icons.local_shipping_rounded
                          : mode == 'KHO'
                          ? Icons.warehouse_rounded
                          : Icons.two_wheeler_rounded,
                      color: jadeText,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 12, color: inkSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(status: '${data['trang_thai'] ?? ''}'),
                ],
              ),

              // ETA & Updated Card (KHÔNG có nút gọi điện & nhắn tin)
              if (distanceKm != null ||
                  updated != null ||
                  mode == 'XE_TAI') ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (mode == 'XE_TAI') ...[
                        Text(
                          'Chuyến ${data['ma_chuyen'] ?? ''}'
                          '${data['tai_xe_ten'] == null ? '' : ' • ${data['tai_xe_ten']}'}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      if (distanceKm != null)
                        Text(
                          'Còn ${distanceKm!.toStringAsFixed(1)} km'
                          '${etaMinutes == null ? '' : ' • dự kiến $etaMinutes phút'}',
                          style: TextStyle(
                            color: jadeText,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      if (updated != null) ...[
                        if (distanceKm != null) const SizedBox(height: 3),
                        Text(
                          'Cập nhật lúc ${_time(updated)}',
                          style: TextStyle(fontSize: 12, color: inkSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 14),
              Divider(height: 1, color: cardBorder),
              const SizedBox(height: 12),

              // Shipment Journey Timeline Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Hành trình hàng hóa',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: inkPrimary,
                    ),
                  ),
                  InkWell(
                    onTap: () => _showJourney(context, data),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.route_rounded, size: 16, color: jadeText),
                          const SizedBox(width: 4),
                          Text(
                            'Xem toàn bộ',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: jadeText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (history.isEmpty)
                Text(
                  'Bấm “Xem toàn bộ” để xem tuyến qua các kho.',
                  style: TextStyle(fontSize: 13, color: inkSecondary),
                )
              else
                _HistoryItem(
                  data: Map<String, dynamic>.from(history.first as Map),
                ),
              if (error != null) ...[
                const SizedBox(height: 7),
                Text(error!, style: const TextStyle(color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _time(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')} '
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  void _showJourney(BuildContext context, Map<String, dynamic> data) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _JourneySheet(data: data),
    );
  }
}

class _JourneySheet extends StatelessWidget {
  const _JourneySheet({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final stages = ((data['cac_chang'] as List?) ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .where(_hasCargoActuallyTravelled)
        .toList();
    final history = ((data['lich_su'] as List?) ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    return DraggableScrollableSheet(
      initialChildSize: .82,
      minChildSize: .55,
      maxChildSize: .96,
      expand: false,
      builder: (context, controller) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.route, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hành trình kiện hàng',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text('${data['ma_van_don'] ?? ''}'),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'Các mốc đã ghi nhận',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            _JourneyMilestone(
              icon: Icons.inventory_2_outlined,
              title: 'Điểm gửi hàng',
              subtitle: '${data['nguoi_gui_dia_chi'] ?? ''}',
              time: _parseDate(data['ngay_tao']),
              complete: true,
              first: true,
            ),
            for (var index = 0; index < stages.length; index++)
              _JourneyMilestone(
                icon: Icons.local_shipping_outlined,
                title:
                    '${stages[index]['kho_di_ten'] ?? 'Kho đi'} đến '
                    '${stages[index]['kho_den_ten'] ?? 'Kho đến'}',
                subtitle:
                    'Chuyến ${stages[index]['ma_chuyen'] ?? ''}'
                    '${stages[index]['bien_so_xe'] == null ? '' : ' • ${stages[index]['bien_so_xe']}'}',
                time: _parseDate(
                  stages[index]['ngay_den'] ?? stages[index]['ngay_khoi_hanh'],
                ),
                complete: true,
              ),
            _JourneyMilestone(
              icon: data['tracking_mode'] == 'XE_TAI'
                  ? Icons.local_shipping_outlined
                  : data['tracking_mode'] == 'KHO'
                  ? Icons.warehouse_outlined
                  : Icons.delivery_dining_outlined,
              title: '${data['vi_tri_ten'] ?? 'Vị trí hiện tại'}',
              subtitle:
                  '${data['vi_tri_dia_chi'] ?? data['kho_den_dia_chi'] ?? ''}',
              time: _parseDate(data['vi_tri_cap_nhat_luc']),
              current: true,
              last: true,
            ),
            if (history.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Nhật ký xử lý',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    for (final item in history) _HistoryItem(data: item),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static DateTime? _parseDate(dynamic value) =>
      value == null ? null : DateTime.tryParse('$value')?.toLocal();

  static bool _hasCargoActuallyTravelled(Map<String, dynamic> stage) {
    final tripStatus = '${stage['trang_thai'] ?? ''}';
    final cargoStatus = '${stage['kien_tren_xe_trang_thai'] ?? ''}';
    return const {'DANG_DI', 'DA_DEN', 'DA_HOAN_THANH'}.contains(tripStatus) ||
        const {'DANG_VAN_CHUYEN', 'DA_DO_HANG'}.contains(cargoStatus);
  }
}

class _JourneyMilestone extends StatelessWidget {
  const _JourneyMilestone({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.time,
    this.complete = false,
    this.current = false,
    this.first = false,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final DateTime? time;
  final bool complete;
  final bool current;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final active = complete || current;
    final color = active ? AppColors.primary : Colors.grey.shade400;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 82),
      child: Stack(
        children: [
          if (!first)
            Positioned(
              left: 17,
              top: 0,
              height: 8,
              child: Container(
                width: 2,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          if (!last)
            Positioned(
              left: 17,
              top: 44,
              bottom: 0,
              child: Container(
                width: 2,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: active
                        ? AppColors.primary.withValues(alpha: .13)
                        : Colors.grey.shade100,
                    shape: BoxShape.circle,
                    border: current
                        ? Border.all(color: AppColors.primary, width: 2)
                        : null,
                  ),
                  child: Icon(icon, size: 20, color: color),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 0, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: current
                              ? FontWeight.w900
                              : FontWeight.w700,
                          color: current ? AppColors.primary : null,
                        ),
                      ),
                      if (subtitle.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(subtitle),
                      ],
                      if (time != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${time!.day.toString().padLeft(2, '0')}/'
                          '${time!.month.toString().padLeft(2, '0')}/'
                          '${time!.year}  '
                          '${time!.hour.toString().padLeft(2, '0')}:'
                          '${time!.minute.toString().padLeft(2, '0')}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.primary.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      _label(status),
      style: const TextStyle(
        color: AppColors.primary,
        fontSize: 12,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  String _label(String value) => switch (value) {
    'CHO_LAY_HANG' => 'Chờ lấy hàng',
    'DA_LAY_HANG' => 'Đã lấy hàng',
    'DANG_VAN_CHUYEN' => 'Đang vận chuyển',
    'DEN_KHO_TRUNG_CHUYEN' => 'Đã đến kho trung chuyển',
    'DEN_KHO_DICH' => 'Đã đến kho đích',
    'GIAO_CHO_SHIPPER' => 'Chờ giao hàng',
    'DANG_GIAO_HANG' => 'Đang giao hàng',
    'DA_GIAO_HANG' => 'Đã giao hàng',
    'GIAO_HANG_THAT_BAI' => 'Giao hàng thất bại',
    'HOAN_HANG' => 'Đã hoàn hàng',
    'DA_HUY' => 'Đã hủy',
    _ => value.replaceAll('_', ' ').toLowerCase(),
  };
}

class _HistoryItem extends StatelessWidget {
  const _HistoryItem({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final time = DateTime.tryParse('${data['thoi_gian']}')?.toLocal();
    final note = '${data['ghi_chu'] ?? ''}'.trim();
    final evidence = '${data['minh_chung'] ?? ''}'.trim();
    final hasEvidence =
        evidence.startsWith('http://') || evidence.startsWith('https://');
    final action =
        '${data['hanh_dong'] ?? data['trang_thai'] ?? 'Cập nhật đơn hàng'}'
        '${data['kho_ten'] == null ? '' : ' • ${data['kho_ten']}'}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: Icon(Icons.circle, size: 9, color: AppColors.primary),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(action),
                if (note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      note,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (hasEvidence)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showEvidenceImageDialog(
                        context,
                        imageUrl: evidence,
                        title: action,
                      ),
                      icon: const Icon(Icons.image_outlined, size: 16),
                      label: const Text('Xem ảnh minh chứng'),
                    ),
                  ),
              ],
            ),
          ),
          if (time != null)
            Text(
              '${time.day}/${time.month} ${time.hour.toString().padLeft(2, '0')}:'
              '${time.minute.toString().padLeft(2, '0')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
    ),
    child: Icon(icon, color: Colors.white),
  );
}

class _WaitingForPosition extends StatelessWidget {
  const _WaitingForPosition({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.route_outlined, size: 66, color: AppColors.primary),
          const SizedBox(height: 14),
          Text(
            data['tracking_mode'] == 'KHO'
                ? 'Đơn đang được xử lý tại ${data['vi_tri_ten'] ?? 'kho trung chuyển'}'
                : 'Đang chờ nhân viên cập nhật vị trí',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class _TrackingSkeleton extends StatelessWidget {
  const _TrackingSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(16),
    child: Column(
      children: [
        Expanded(child: CustomerSkeleton(height: double.infinity, radius: 20)),
        SizedBox(height: 12),
        CustomerConstrained(child: CustomerSkeleton(height: 210, radius: 20)),
      ],
    ),
  );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.retry});
  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 56),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Thử lại'),
          ),
        ],
      ),
    ),
  );
}
