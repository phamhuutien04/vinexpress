import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../services/cloudinary_service.dart';
import '../../services/customer_auth_service.dart';
import '../../services/evidence_image_service.dart';
import '../../services/last_mile_staff_service.dart';
import '../../services/wallet_service.dart';
import '../../widgets/dots_loading_indicator.dart';
import '../../widgets/google_maps_launcher_icon.dart';
import '../../widgets/last_mile_payment_banner.dart';
import '../../widgets/vietnam_island_markers.dart';
import '../shared/agora_voice_call_screen.dart';
import '../shipper/widgets/shipper_design.dart';
import 'employee_wallet_screen.dart';

class PickupNavigationScreen extends StatefulWidget {
  const PickupNavigationScreen({
    super.key,
    required this.order,
    this.isDelivery = false,
  });

  final Map<String, dynamic> order;
  final bool isDelivery;

  @override
  State<PickupNavigationScreen> createState() => _PickupNavigationScreenState();
}

class _PickupNavigationScreenState extends State<PickupNavigationScreen> {
  final _mapController = MapController();
  final _service = LastMileStaffService();
  final _walletService = WalletService();
  final _cloudinaryService = CloudinaryService();
  final _evidenceImageService = EvidenceImageService();
  final _imagePicker = ImagePicker();

  StreamSubscription<Position>? _positionSubscription;
  Timer? _simulationTimer;

  LatLng? _current;
  LatLng? _warehousePoint;
  LatLng? _destination;
  LatLng? _simulatedArrivalPosition;
  List<LatLng> _route = [];

  double? _distanceKm;
  double? _durationMinutes;
  double? _nextTurnMeters;
  String? _turnModifier;
  String _instruction = 'Đi theo tuyến đường được đề xuất';

  bool _loading = true;
  bool _loadingRoute = false;
  bool _navigationStarted = false;
  bool _detailsExpanded = true;
  bool _simulating = false;
  bool _usingSimulatedPosition = false;
  bool _preparingSimulation = false;
  bool _confirming = false;
  String? _error;

  String? _warehouseAddress;
  String? _warehouseWard;
  String? _warehouseProvince;
  DateTime? _lastLocationSyncAt;

  String get _address => '${widget.order['dia_chi'] ?? ''}'.trim();
  String get _phone => '${widget.order['so_dien_thoai'] ?? ''}'.trim();
  String get _contactName =>
      '${widget.order['ten_khach'] ?? (widget.isDelivery && !_returning ? 'Người nhận' : 'Người gửi')}'
          .trim();
  String get _warehouseName => '${widget.order['ten_kho'] ?? ''}'.trim();
  String get _employeeName =>
      '${CustomerAuthService.currentEmployee?['ho_ten'] ?? (widget.isDelivery ? 'Nhân viên giao hàng' : 'Nhân viên lấy hàng')}';

  bool get _isClaimed => widget.isDelivery || widget.order['da_nhan'] == true;
  bool get _isDelivering => widget.order['trang_thai'] == 'DANG_GIAO_HANG';
  bool get _returning => widget.isDelivery &&
      widget.order['trang_thai'] == 'GIAO_HANG_THAT_BAI';

  double? get _metersToTarget {
    final current = _simulatedArrivalPosition ?? _current;
    final destination = _destination;
    if (current == null || destination == null) return null;
    final straightMeters = const Distance().as(
      LengthUnit.Meter,
      current,
      destination,
    );
    if (_simulatedArrivalPosition != null) return straightMeters;
    final routeMeters = _distanceKm == null ? 0.0 : _distanceKm! * 1000;
    return routeMeters > straightMeters ? routeMeters : straightMeters;
  }

  bool get _canCaptureEvidence => (_metersToTarget ?? double.infinity) <= 500;

  IconData get _turnIcon {
    final modifier = _turnModifier ?? '';
    if (modifier.contains('left')) return Icons.turn_left_rounded;
    if (modifier.contains('right')) return Icons.turn_right_rounded;
    if (modifier == 'uturn') return Icons.u_turn_left_rounded;
    return Icons.straight_rounded;
  }

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void reassemble() {
    super.reassemble();
    // Khi Hot Reload trong lúc đang mở màn hình, tự động tính lại vị trí khu vực đi/đến.
    final current = _current;
    final destination = _destination;
    if (current != null && destination != null) {
      final meters = const Distance().as(
        LengthUnit.Meter,
        current,
        destination,
      );
      if (meters > 25000) {
        _prepare();
      }
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _simulationTimer?.cancel();
    super.dispose();
  }

  Future<void> _prepare() async {
    _positionSubscription?.cancel();
    _simulationTimer?.cancel();
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _simulating = false;
        _simulatedArrivalPosition = null;
      });
    }
    try {
      final destination = await _pickupCoordinates();
      if (destination == null) {
        throw Exception(
          _returning
              ? 'Đơn chưa có tọa độ người gửi để hoàn hàng.'
              : widget.isDelivery
              ? 'Đơn hàng chưa có tọa độ điểm giao. Vui lòng kiểm tra lại địa chỉ người nhận.'
              : 'Đơn hàng chưa có tọa độ điểm lấy. Vui lòng chọn lại địa chỉ lấy hàng.',
        );
      }
      _destination = destination;

      // Tọa độ Kho cấp 2 tại khu vực đi (hoặc khu vực đến).
      final warehouseOrigin = _returning
          ? (_returnStartPoint() ?? destination)
          : await _originAreaStartPoint(destination);
      _warehousePoint = warehouseOrigin;

      LatLng? initialCurrent;
      final permission = await _locationPermission();
      if (permission) {
        try {
          final position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 8),
            ),
          );
          final gpsPoint = LatLng(position.latitude, position.longitude);
          final distanceToTargetMeters = const Distance().as(
            LengthUnit.Meter,
            gpsPoint,
            destination,
          );
          // Chỉ dùng GPS thật nếu thiết bị thực sự nằm trong khu vực phụ trách (<= 25 km).
          // Nếu đang test trên thiết bị ở tỉnh/thành khác (ví dụ TP.HCM xem đơn Đà Nẵng),
          // đặt điểm xuất phát của nhân viên ngay tại Kho cấp 2 ở khu vực đi/đến.
          if (_returning || distanceToTargetMeters <= 25000) {
            initialCurrent = gpsPoint;
            _usingSimulatedPosition = false;
          }
        } catch (_) {
          // Không lấy kịp GPS thật, dùng tọa độ Kho cấp 2 ở khu vực đi/đến.
        }
      }

      if (initialCurrent == null) {
        initialCurrent = warehouseOrigin;
        _usingSimulatedPosition = true;
      }

      _current = initialCurrent;
      _syncLiveLocation(initialCurrent, force: true);
      await _loadRoute();

      if (permission && !_usingSimulatedPosition) {
        _positionSubscription =
            Geolocator.getPositionStream(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                distanceFilter: 20,
              ),
            ).listen((position) {
              if (!mounted ||
                  _simulating ||
                  _usingSimulatedPosition ||
                  _simulatedArrivalPosition != null) {
                return;
              }
              final pos = LatLng(position.latitude, position.longitude);
              final distMeters = const Distance().as(
                LengthUnit.Meter,
                pos,
                destination,
              );
              if (!_returning && distMeters > 25000) return;
              setState(() => _current = pos);
              _syncLiveLocation(pos);
              if (_navigationStarted && !_loadingRoute) {
                unawaited(_loadRoute(moveMap: false));
              }
            });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingRoute = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _syncLiveLocation(LatLng point, {bool force = false}) {
    if (!_isClaimed || (_returning && _usingSimulatedPosition)) return;
    final now = DateTime.now();
    if (!force &&
        _lastLocationSyncAt != null &&
        now.difference(_lastLocationSyncAt!) <
            const Duration(milliseconds: 2000)) {
      return;
    }
    _lastLocationSyncAt = now;
    unawaited(
      _service.updateLocation(
        latitude: point.latitude,
        longitude: point.longitude,
      ),
    );
  }

  LatLng? _returnStartPoint() {
    final lat = double.tryParse('${widget.order['nguoi_nhan_vi_do']}');
    final lng = double.tryParse('${widget.order['nguoi_nhan_kinh_do']}');
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  Future<LatLng?> _pickupCoordinates() async {
    LatLng? parse(Map<String, dynamic> source) {
      final latitude = widget.isDelivery && !_returning
          ? (source['nguoi_nhan_vi_do'] ?? source['vi_do'])
          : source['nguoi_gui_vi_do'];
      final longitude = widget.isDelivery && !_returning
          ? (source['nguoi_nhan_kinh_do'] ?? source['kinh_do'])
          : source['nguoi_gui_kinh_do'];
      final lat = latitude is num
          ? latitude.toDouble()
          : double.tryParse('$latitude');
      final lon = longitude is num
          ? longitude.toDouble()
          : double.tryParse('$longitude');
      return lat == null || lon == null ? null : LatLng(lat, lon);
    }

    final fromTask = parse(widget.order);
    if (_returning) return fromTask;
    try {
      final id = (widget.order['id'] as num).toInt();
      final fromDatabase = widget.isDelivery
          ? await _service.deliveryCoordinates(id)
          : await _service.pickupCoordinates(id);
      final warehouseAddress = '${fromDatabase?['kho_dia_chi'] ?? ''}'.trim();
      final warehouseWard = '${fromDatabase?['kho_phuong_xa'] ?? ''}'.trim();
      final warehouseProvince = '${fromDatabase?['kho_tinh_thanh'] ?? ''}'
          .trim();
      if (warehouseAddress.isNotEmpty) _warehouseAddress = warehouseAddress;
      if (warehouseWard.isNotEmpty) _warehouseWard = warehouseWard;
      if (warehouseProvince.isNotEmpty) _warehouseProvince = warehouseProvince;
      final coordinates = fromDatabase == null ? null : parse(fromDatabase);
      try {
        _warehouseAddress ??= await _service.currentWarehouseAddress();
      } catch (_) {}
      if (fromTask != null || coordinates != null) {
        return fromTask ?? coordinates;
      }
    } catch (_) {
      // Dự phòng geocode từ địa chỉ đơn.
    }
    if (_warehouseAddress == null) {
      try {
        _warehouseAddress = await _service.currentWarehouseAddress();
      } catch (_) {}
    }
    if (fromTask != null) return fromTask;
    return _geocode(_address);
  }

  Future<bool> _locationPermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  Future<LatLng> _originAreaStartPoint(LatLng destination) async {
    final warehouse = await _resolveWarehouseCoordinates(near: destination);
    if (warehouse != null) {
      final meters = const Distance().as(
        LengthUnit.Meter,
        warehouse,
        destination,
      );
      if (meters >= 80) return warehouse;
    }
    // Nếu địa chỉ kho và điểm lấy cùng geocode về đúng 1 tâm phường (< 80 m),
    // đặt vị trí xuất phát của Kho cấp 2 cách ~900 m trong cùng khu vực đi.
    return LatLng(destination.latitude - 0.0065, destination.longitude - 0.005);
  }

  Future<LatLng?> _resolveWarehouseCoordinates({LatLng? near}) async {
    try {
      _warehouseAddress ??= await _service.currentWarehouseAddress();
    } catch (_) {}

    final candidates = <String>[
      if ((_warehouseAddress ?? '').trim().isNotEmpty)
        _warehouseAddress!.trim(),
      if ((_warehouseWard ?? '').isNotEmpty &&
          (_warehouseProvince ?? '').isNotEmpty)
        '$_warehouseWard, $_warehouseProvince',
    ];
    for (final sourceAddr in [_warehouseAddress ?? '', _address]) {
      final trimmed = sourceAddr.trim();
      if (trimmed.contains(',')) {
        final parts = trimmed
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (parts.length >= 2) {
          candidates.add(parts.sublist(parts.length - 2).join(', '));
        }
      }
    }

    final seen = <String>{};
    for (final candidate in candidates) {
      final key = candidate.toLowerCase();
      if (!seen.add(key)) continue;
      final found = await _geocode(candidate);
      if (found == null) continue;
      if (near != null) {
        final distMeters = const Distance().as(LengthUnit.Meter, found, near);
        if (distMeters > 40000) continue;
      }
      return found;
    }
    return null;
  }

  Future<LatLng?> _geocode(String address) async {
    if (address.trim().isEmpty) return null;
    final query = '$address, Việt Nam';
    try {
      final photonUri = Uri.https('photon.komoot.io', '/api/', {
        'q': query,
        'limit': '1',
      });
      final response = await http
          .get(photonUri)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final body = jsonDecode(utf8.decode(response.bodyBytes));
        final features = (body as Map<String, dynamic>)['features'] as List?;
        if (features != null && features.isNotEmpty) {
          final geometry = (features.first as Map<String, dynamic>)['geometry'];
          final coordinates = (geometry as Map<String, dynamic>)['coordinates'];
          if (coordinates is List && coordinates.length >= 2) {
            return LatLng(
              (coordinates[1] as num).toDouble(),
              (coordinates[0] as num).toDouble(),
            );
          }
        }
      }
    } catch (_) {}

    if (kIsWeb) return null;

    try {
      final nominatimUri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'jsonv2',
        'q': query,
        'countrycodes': 'vn',
        'limit': '1',
      });
      final response = await http
          .get(
            nominatimUri,
            headers: const {'User-Agent': 'VinExpress/1.0 (com.vinexpress.app)'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final list = jsonDecode(utf8.decode(response.bodyBytes)) as List;
      if (list.isEmpty) return null;
      final item = list.first as Map<String, dynamic>;
      final lat = double.tryParse('${item['lat']}');
      final lon = double.tryParse('${item['lon']}');
      return lat == null || lon == null ? null : LatLng(lat, lon);
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadRoute({bool moveMap = true}) async {
    final current = _current;
    final destination = _destination;
    if (current == null || destination == null) return;
    if (mounted) {
      setState(() {
        _loadingRoute = true;
      });
    }
    try {
      final path =
          '/route/v1/driving/'
          '${current.longitude},${current.latitude};'
          '${destination.longitude},${destination.latitude}';
      final uri = Uri.https('router.project-osrm.org', path, {
        'overview': 'full',
        'geometries': 'geojson',
        'steps': 'true',
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 18));
      if (response.statusCode != 200) {
        throw Exception('Không tải được tuyến đường');
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final routes = (data as Map<String, dynamic>)['routes'] as List;
      if (routes.isEmpty) {
        throw Exception('Không tìm thấy tuyến đường phù hợp');
      }
      final route = routes.first as Map<String, dynamic>;
      final legs = route['legs'] as List?;
      final steps = legs == null || legs.isEmpty
          ? const <dynamic>[]
          : ((legs.first as Map<String, dynamic>)['steps'] as List? ??
                const <dynamic>[]);
      final currentStep = steps.isEmpty
          ? null
          : Map<String, dynamic>.from(steps.first as Map);

      final coordinates =
          ((route['geometry'] as Map<String, dynamic>)['coordinates'] as List)
              .map((point) {
                final values = point as List;
                return LatLng(
                  (values[1] as num).toDouble(),
                  (values[0] as num).toDouble(),
                );
              })
              .toList();

      if (!mounted) return;
      setState(() {
        if (_usingSimulatedPosition && !_simulating && coordinates.isNotEmpty) {
          _current = coordinates.first;
          _warehousePoint ??= coordinates.first;
        }
        _route = coordinates;
        _distanceKm = (route['distance'] as num).toDouble() / 1000;
        _durationMinutes = (route['duration'] as num).toDouble() / 60;
        if (currentStep != null) {
          final maneuver = Map<String, dynamic>.from(
            currentStep['maneuver'] as Map? ?? const {},
          );
          _turnModifier = maneuver['modifier'] as String?;
          _nextTurnMeters = (currentStep['distance'] as num?)?.toDouble();
          _instruction = _instructionForStep(currentStep, maneuver);
        }
        _loading = false;
        _loadingRoute = false;
        _error = null;
      });
      if (moveMap) _fitRoute();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingRoute = false;
        if (_route.isEmpty) {
          _error = error.toString().replaceFirst('Exception: ', '');
        }
      });
    }
  }

  String _instructionForStep(
    Map<String, dynamic> step,
    Map<String, dynamic> maneuver,
  ) {
    final type = '${maneuver['type'] ?? ''}';
    final modifier = '${maneuver['modifier'] ?? ''}';
    final road = '${step['name'] ?? ''}'.trim();
    final roadText = road.isEmpty ? '' : ' vào $road';
    if (type == 'arrive') {
      return _returning ? 'Sắp đến địa chỉ người gửi' : widget.isDelivery
          ? 'Sắp đến địa chỉ người nhận'
          : 'Sắp đến điểm lấy hàng';
    }
    if (type == 'roundabout' || type == 'rotary') {
      return 'Đi vào vòng xuyến$roadText';
    }
    if (modifier.contains('left')) return 'Rẽ trái$roadText';
    if (modifier.contains('right')) return 'Rẽ phải$roadText';
    if (modifier == 'uturn') return 'Quay đầu$roadText';
    return road.isEmpty ? 'Đi thẳng theo tuyến đường' : 'Đi thẳng trên $road';
  }

  void _fitRoute() {
    final current = _current;
    final destination = _destination;
    if (current == null || destination == null) return;
    final pts = <LatLng>[current, destination, ..._route];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: pts,
          padding: EdgeInsets.fromLTRB(
            42,
            _navigationStarted ? 150 : 90,
            42,
            _detailsExpanded ? 390 : 175,
          ),
          maxZoom: 18.5,
        ),
      );
    });
  }

  Future<void> _startNavigation() async {
    if (_returning && _usingSimulatedPosition && !_simulating) {
      await _prepare();
      if (!mounted || _error != null) return;
    }
    if (_current == null) {
      _showMessage('Chưa xác định được vị trí xuất phát.');
      return;
    }
    setState(() {
      _navigationStarted = true;
      _detailsExpanded = false;
    });
    await _loadRoute();
  }

  double _polylineMeters(List<LatLng> points) {
    if (points.length < 2) return 0;
    var meters = 0.0;
    const distance = Distance();
    for (var i = 1; i < points.length; i++) {
      meters += distance.as(LengthUnit.Meter, points[i - 1], points[i]);
    }
    return meters;
  }

  void _stopSimulation({bool reachedDestination = false}) {
    _simulationTimer?.cancel();
    _simulationTimer = null;
    if (!mounted) return;
    setState(() {
      _simulating = false;
      _usingSimulatedPosition = true;
      if (reachedDestination && _destination != null) {
        _current = _destination;
        _simulatedArrivalPosition = _destination;
        _route = [_destination!];
        _distanceKm = 0;
        _durationMinutes = 0;
        _nextTurnMeters = 0;
        _instruction = _returning ? 'Đã đến địa chỉ người gửi' : widget.isDelivery
            ? 'Đã đến địa chỉ người nhận'
            : 'Đã đến điểm lấy hàng';
      }
    });
    if (reachedDestination) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _returning ? 'Giả lập đã đến địa chỉ người gửi' : widget.isDelivery
                ? 'Giả lập đã đến địa chỉ người nhận'
                : 'Giả lập đã đến điểm lấy hàng',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _toggleSimulation() async {
    if (_simulating) {
      _stopSimulation();
      return;
    }
    if (_preparingSimulation) return;
    final destination = _destination;
    if (destination == null) return;

    setState(() => _preparingSimulation = true);
    _usingSimulatedPosition = true;
    final warehouse =
        _warehousePoint ?? await _originAreaStartPoint(destination);
    _warehousePoint = warehouse;
    if (!mounted) return;

    // Nếu đang ở sát đích hoặc chưa có tuyến đường thì đặt lại về Kho cấp 2 để chạy mô phỏng.
    if (_route.length < 2 || _simulatedArrivalPosition != null) {
      _simulatedArrivalPosition = null;
      _current = warehouse;
      _syncLiveLocation(warehouse, force: true);
      await _loadRoute();
    }
    if (!mounted) return;
    setState(() => _preparingSimulation = false);

    if (_route.length < 2) {
      _stopSimulation(reachedDestination: true);
      return;
    }

    final simulationRoute = List<LatLng>.from(_route);
    var index = 0;
    var cameraTick = 0;
    final pointsPerTick = (simulationRoute.length / 100)
        .ceil()
        .clamp(1, 20)
        .toInt();

    setState(() {
      _navigationStarted = true;
      _simulating = true;
      _simulatedArrivalPosition = null;
      _detailsExpanded = false;
    });

    _simulationTimer?.cancel();
    _simulationTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;
      index = (index + pointsPerTick)
          .clamp(0, simulationRoute.length - 1)
          .toInt();
      final remainingRoute = simulationRoute.sublist(index);
      final current = simulationRoute[index];
      final remainingMeters = _polylineMeters(remainingRoute);
      setState(() {
        _current = current;
        _route = remainingRoute;
        _distanceKm = remainingMeters / 1000;
        _durationMinutes = remainingMeters / 1000 / 25 * 60;
        _nextTurnMeters = remainingMeters;
        _instruction = remainingMeters < 80
            ? (_returning ? 'Sắp đến địa chỉ người gửi' : widget.isDelivery
                  ? 'Sắp đến địa chỉ người nhận'
                  : 'Sắp đến điểm lấy hàng')
            : 'Tiếp tục đi theo tuyến đường';
      });
      _syncLiveLocation(current);
      cameraTick++;
      if (cameraTick == 1 || cameraTick % 4 == 0) {
        _fitRoute();
      }
      if (index >= simulationRoute.length - 1) {
        _syncLiveLocation(destination, force: true);
        _stopSimulation(reachedDestination: true);
      }
    });
  }

  Future<void> _openGoogleMaps() async {
    final destination = _destination;
    if (destination == null) {
      _showError('Chưa có tọa độ điểm đến để mở Google Maps.');
      return;
    }
    final navigationUri = Uri.parse(
      'google.navigation:q=${destination.latitude},${destination.longitude}&mode=d',
    );
    if (!kIsWeb &&
        await launchUrl(navigationUri, mode: LaunchMode.externalApplication)) {
      return;
    }
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&destination=${destination.latitude},${destination.longitude}'
      '&travelmode=driving',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _startInAppCall() async {
    final orderId = (widget.order['id'] as num?)?.toInt();
    if (orderId == null) {
      _showError('Không xác định được đơn hàng để gọi.');
      return;
    }
    // Tự động nhận đơn nếu đang ở chế độ xem trước để liên kết nhân viên vào kênh gọi Agora.
    if (!widget.isDelivery && !_isClaimed) {
      setState(() => _confirming = true);
      try {
        await _service.claimPickup(orderId);
        if (!mounted) return;
        setState(() {
          widget.order['da_nhan'] = true;
        });
        if (_current != null) {
          _syncLiveLocation(_current!, force: true);
        }
      } catch (error) {
        if (mounted) {
          _showError(error.toString().replaceFirst('Exception: ', ''));
        }
        return;
      } finally {
        if (mounted) setState(() => _confirming = false);
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AgoraVoiceCallScreen(
          orderId: orderId,
          contactName: _contactName,
          orderCode: '${widget.order['ma_van_don'] ?? ''}',
        ),
      ),
    );
  }

  Future<void> _callPhone(String phone) async {
    final normalized = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (normalized.isEmpty) {
      _showError('Khách hàng chưa có số điện thoại liên hệ.');
      return;
    }
    final opened = await launchUrl(
      Uri(scheme: 'tel', path: normalized),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      _showError('Không thể mở ứng dụng gọi điện trên thiết bị này.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _claimOrderHere() async {
    final id = (widget.order['id'] as num?)?.toInt();
    if (id == null) return;
    final paymentInfo = LastMilePaymentInfo.fromOrder(
      widget.order,
      isDelivery: false,
    );
    if (paymentInfo.hasData && paymentInfo.mustCollectCash) {
      final accepted = await _confirmCashNoticeDialog(
        title: 'Lưu ý thu tiền & đối soát ví',
        headline: 'Khi đến lấy hàng, hãy thu từ người gửi:',
        info: paymentInfo,
        confirmLabel: 'Nhận đơn này',
      );
      if (accepted != true || !mounted) return;
    }
    setState(() => _confirming = true);
    try {
      await _service.claimPickup(id);
      if (!mounted) return;
      setState(() {
        widget.order['da_nhan'] = true;
      });
      if (_current != null) {
        _syncLiveLocation(_current!, force: true);
      }
      _showMessage(
        paymentInfo.hasData && paymentInfo.mustCollectCash
            ? 'Đã nhận đơn • Cần thu ${LastMilePaymentInfo.formatMoney(paymentInfo.amountToCollect)} từ người gửi'
            : 'Đã nhận đơn! Hãy di chuyển đến điểm lấy hàng.',
      );
    } catch (error) {
      _showError(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<({double balance, double requiredAmount})?> _verifyWalletBalance({
    required int orderId,
    required double fallbackRequired,
    required bool isDelivery,
  }) async {
    double requiredAmount = fallbackRequired;
    double balance = 0;
    try {
      final result = isDelivery
          ? await _service.deliveryWalletCheck(orderId)
          : await _service.pickupWalletCheck(orderId);
      requiredAmount =
          (result['so_tien_can_doi_soat'] as num?)?.toDouble() ??
          fallbackRequired;
      balance = (result['so_du'] as num?)?.toDouble() ?? 0;
      if (!result.containsKey('so_du')) {
        final wallet = await _walletService.getWalletInfo(forceRefresh: true);
        balance = (wallet['so_du'] as num?)?.toDouble() ?? 0;
      }
      return (balance: balance, requiredAmount: requiredAmount);
    } catch (_) {
      try {
        final wallet = await _walletService.getWalletInfo(forceRefresh: true);
        balance = (wallet['so_du'] as num?)?.toDouble() ?? 0;
        return (balance: balance, requiredAmount: fallbackRequired);
      } catch (error) {
        _showError('Không kiểm tra được số dư ví đối soát: $error');
        return null;
      }
    }
  }

  Future<bool?> _confirmCashNoticeDialog({
    required String title,
    required String headline,
    required LastMilePaymentInfo info,
    required String confirmLabel,
    double? walletBalance,
    double? deductAmount,
  }) {
    final amountToShow = deductAmount ?? info.amountToCollect;
    final amountText = LastMilePaymentInfo.formatMoney(amountToShow);
    final footerNote = info.isDelivery
        ? 'Hệ thống sẽ tự động trừ ví đối soát và chuyển ngay cho người gửi (lương tính theo tháng).'
        : 'Hệ thống sẽ tự động trừ phí vận chuyển này khỏi Ví đối soát khi xác nhận lấy hàng (lương tính theo tháng).';
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.payments_rounded,
          color: Color(0xFFB45309),
          size: 36,
        ),
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(headline),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    amountText,
                    style: const TextStyle(
                      color: Color(0xFFB45309),
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (info.hasVoucher)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Đã trừ voucher ${info.voucherCode} '
                        '(-${LastMilePaymentInfo.formatMoney(info.voucherDiscount)} '
                        'từ phí gốc ${LastMilePaymentInfo.formatMoney(info.originalFee)}).',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  if (walletBalance != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Số dư ví hiện tại: ${LastMilePaymentInfo.formatMoney(walletBalance)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Text(
                      'Còn lại sau đối soát: ${LastMilePaymentInfo.formatMoney(walletBalance - amountToShow)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: ShipperUi.jadePrimary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              footerNote,
              style: const TextStyle(fontSize: 12.5, height: 1.35),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Quay lại'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: ShipperUi.jadePrimary,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeliveryStep() async {
    if (_returning) {
      await _captureReturnEvidence();
      return;
    }
    final id = (widget.order['id'] as num?)?.toInt();
    if (id == null) return;
    if (!_isDelivering) {
      _stopSimulation();
      setState(() => _confirming = true);
      try {
        await _service.confirm(id);
        WalletService.invalidateCache();
        if (!mounted) return;
        setState(() => widget.order['trang_thai'] = 'DANG_GIAO_HANG');
        _showMessage('Đã bắt đầu giao hàng');
      } catch (error) {
        if (error.toString().contains(
          'Bắt buộc chụp ảnh minh chứng trong phạm vi 500 m',
        )) {
          // The server already has this order in the delivery stage. The
          // local copy may be stale after returning from navigation.
          if (mounted) {
            setState(() => widget.order['trang_thai'] = 'DANG_GIAO_HANG');
            _showMessage('Đơn đang giao. Hãy chụp ảnh để hoàn tất.');
          }
        } else {
          _showError(error.toString().replaceFirst('Exception: ', ''));
        }
      } finally {
        if (mounted) setState(() => _confirming = false);
      }
      return;
    }

    final destination = _destination;
    if (destination == null) {
      _showError('Chưa có tọa độ điểm giao hàng');
      return;
    }
    final displayedDistance = _metersToTarget;
    if (displayedDistance == null) {
      _showError('Chưa xác định được vị trí hiện tại của nhân viên');
      return;
    }
    if (displayedDistance > 500) {
      _showError(
        'Bạn còn cách điểm giao ${displayedDistance.round()} m. '
        'Chỉ được xác nhận đã giao hàng trong phạm vi 500 m.',
      );
      return;
    }

    double? walletBalance;
    double? deductAmount;
    final info = LastMilePaymentInfo.fromOrder(
      widget.order,
      isDelivery: true,
    );
    if (info.hasData && info.mustCollectCash) {
      final check = await _verifyWalletBalance(
        orderId: id,
        fallbackRequired: info.amountToCollect,
        isDelivery: true,
      );
      if (check == null || !mounted) return;
      walletBalance = check.balance;
      deductAmount = check.requiredAmount;
      if (walletBalance < deductAmount) {
        await showInsufficientReconciliationWalletDialog(
          context,
          balance: walletBalance,
          requiredAmount: deductAmount,
          isDelivery: true,
          orderCode: '${widget.order['ma_van_don'] ?? '#$id'}',
        );
        WalletService.invalidateCache();
        return;
      }
      final accepted = await _confirmCashNoticeDialog(
        title: 'Xác nhận đã thu COD & trừ ví',
        headline:
            'Trước khi hoàn tất, đảm bảo bạn đã thu đủ COD từ người nhận:',
        info: info,
        confirmLabel: 'Đã thu đủ & trừ ví • Chụp ảnh',
        walletBalance: walletBalance,
        deductAmount: deductAmount,
      );
      if (accepted != true || !mounted) return;
    }

    _stopSimulation();
    final source = await _chooseEvidenceSource(
      title: 'Ảnh minh chứng đã giao hàng',
    );
    if (source == null || !mounted) return;

    setState(() => _confirming = true);
    try {
      final evidencePosition = await _evidencePosition();
      final distanceMeters = const Distance().as(
        LengthUnit.Meter,
        evidencePosition,
        destination,
      );
      if (distanceMeters > 500) {
        throw Exception(
          'Bạn còn cách điểm giao ${distanceMeters.round()} m. '
          'Chỉ được chụp minh chứng trong phạm vi 500 m.',
        );
      }
      final image = await _imagePicker.pickImage(
        source: source,
        imageQuality: 65,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (image == null) return;
      final trackingCode = '${widget.order['ma_van_don']}';
      final stampedImage = await _evidenceImageService.stamp(
        sourceBytes: await image.readAsBytes(),
        orderId: id,
        trackingCode: trackingCode,
        evidenceLabel: 'XÁC NHẬN NHÂN VIÊN ĐÃ GIAO HÀNG',
        employeeName: _employeeName,
        address: _address,
        latitude: evidencePosition.latitude,
        longitude: evidencePosition.longitude,
        capturedAt: DateTime.now(),
      );
      final evidenceUrl = await _cloudinaryService.uploadEvidence(
        imageBytes: stampedImage,
        trackingCode: trackingCode,
        evidenceType: 'delivery_staff_evidence',
        orderId: id,
        address: _address,
        latitude: evidencePosition.latitude,
        longitude: evidencePosition.longitude,
      );
      await _service.confirmDeliveryWithEvidence(
        orderId: id,
        evidenceUrl: evidenceUrl,
        latitude: evidencePosition.latitude,
        longitude: evidencePosition.longitude,
        deliveryLatitude: destination.latitude,
        deliveryLongitude: destination.longitude,
      );
      WalletService.invalidateCache();
      if (!mounted) return;
      final note = deductAmount != null && deductAmount > 0
          ? ' • Đã trừ ${LastMilePaymentInfo.formatMoney(deductAmount)} ví đối soát'
          : '';
      _showMessage('Đã xác nhận giao hàng thành công$note');
      Navigator.of(context).pop(true);
    } on CloudinaryUploadException catch (error) {
      _showError(error.message);
    } catch (error) {
      _showError(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _reportDeliveryFailure() async {
    if (!_isDelivering || _confirming) return;
    if (!_canCaptureEvidence) {
      _showError('Chỉ được báo giao thất bại trong phạm vi 500 m của người nhận.');
      return;
    }
    final controller = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          icon: const Icon(Icons.report_problem_outlined, color: AppColors.warning, size: 32),
          title: const Text('Báo giao hàng thất bại'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Kiện hàng sẽ được hoàn trực tiếp cho người gửi. Không thu COD hoặc đối soát ví.'),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  autofocus: true,
                  maxLines: 3,
                  maxLength: 200,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Lý do giao thất bại',
                    hintText: 'Ví dụ: Người nhận từ chối nhận hàng',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Quay lại'),
            ),
            FilledButton.icon(
              onPressed: controller.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Chụp minh chứng'),
            ),
          ],
        ),
      ),
    );
    final reason = controller.text.trim();
    controller.dispose();
    if (accepted != true || !mounted || reason.isEmpty) return;
    await _captureReturnEvidence(failureReason: reason);
  }

  // Giả lập chỉ xem trước tuyến đường. Minh chứng dùng GPS thật mới lấy,
  // không dùng vị trí mô phỏng hoặc tọa độ điểm đến.
  Future<void> _captureReturnEvidence({String? failureReason}) async {
    final reportingFailure = failureReason != null;
    if (_confirming || (reportingFailure ? !_isDelivering : !_returning)) return;
    final destination = _destination;
    final orderId = (widget.order['id'] as num?)?.toInt();
    if (destination == null || orderId == null) {
      _showError('Thiếu thông tin điểm bàn giao.');
      return;
    }
    if (!_canCaptureEvidence) {
      _showError('Chỉ được xác nhận trong phạm vi 500 m của điểm bàn giao.');
      return;
    }
    final title = reportingFailure
        ? 'Ảnh minh chứng giao thất bại'
        : 'Ảnh người gửi nhận lại hàng';
    setState(() => _confirming = true);
    try {
      if (!await _locationPermission()) {
        throw Exception('Vui lòng bật và cấp quyền GPS để xác nhận.');
      }
      Future<LatLng> freshPosition() async {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        final point = LatLng(position.latitude, position.longitude);
        final meters = const Distance().as(LengthUnit.Meter, point, destination);
        if (meters > 500) {
          throw Exception('GPS thật còn cách điểm bàn giao ${meters.round()} m. Chỉ xác nhận trong phạm vi 500 m.');
        }
        return point;
      }
      await freshPosition();
      if (!mounted) return;
      final source = await _chooseEvidenceSource(title: title);
      if (source == null || !mounted) return;
      final image = await _imagePicker.pickImage(
        source: source,
        imageQuality: 65,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (image == null || !mounted) return;
      final position = await freshPosition();
      final trackingCode = '${widget.order['ma_van_don']}';
      final bytes = await _evidenceImageService.stamp(
        sourceBytes: await image.readAsBytes(),
        orderId: orderId,
        trackingCode: trackingCode,
        evidenceLabel: reportingFailure
            ? 'NHÂN VIÊN GIAO HÀNG THẤT BẠI'
            : 'NHÂN VIÊN ĐÃ HOÀN HÀNG CHO NGƯỜI GỬI',
        employeeName: _employeeName,
        address: _address,
        latitude: position.latitude,
        longitude: position.longitude,
        capturedAt: DateTime.now(),
      );
      final url = await _cloudinaryService.uploadEvidence(
        imageBytes: bytes,
        trackingCode: trackingCode,
        evidenceType: reportingFailure
            ? 'delivery_staff_failed_evidence'
            : 'delivery_staff_return_evidence',
        orderId: orderId,
        address: _address,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (reportingFailure) {
        await _service.reportDeliveryFailed(
          orderId: orderId,
          reason: failureReason!,
          evidenceUrl: url,
          latitude: position.latitude,
          longitude: position.longitude,
        );
      } else {
        await _service.confirmReturnWithEvidence(
          orderId: orderId,
          evidenceUrl: url,
          latitude: position.latitude,
          longitude: position.longitude,
        );
      }
      if (!mounted) return;
      _showMessage(reportingFailure
          ? 'Đã ghi nhận giao thất bại. Mở mục Hoàn hàng để tiếp tục.'
          : 'Đã hoàn kiện hàng cho người gửi.');
      Navigator.of(context).pop(true);
    } on CloudinaryUploadException catch (error) {
      _showError(error.message);
    } catch (error) {
      _showError(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<ImageSource?> _chooseEvidenceSource({
    String title = 'Ảnh minh chứng đã lấy hàng',
  }) async {
    final isDesktop =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.linux);
    if (isDesktop) return ImageSource.gallery;
    return showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: Theme.of(
                  sheetContext,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Chụp ảnh kiện hàng'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Chọn ảnh minh chứng có sẵn'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<LatLng> _evidencePosition() async {
    if (_simulatedArrivalPosition != null) return _simulatedArrivalPosition!;
    if (_current != null) return _current!;
    if (!kIsWeb) {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return LatLng(last.latitude, last.longitude);
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 5),
      ),
    );
    return LatLng(position.latitude, position.longitude);
  }

  Future<void> _confirmPickedUp() async {
    if (!_isClaimed) {
      await _claimOrderHere();
      return;
    }
    final destination = _destination;
    if (destination == null) {
      _showError('Chưa có tọa độ điểm lấy hàng');
      return;
    }
    final displayedDistance = _metersToTarget;
    if (displayedDistance == null) {
      _showError('Chưa xác định được vị trí hiện tại của nhân viên');
      return;
    }
    if (displayedDistance > 500) {
      _showError(
        'Bạn còn cách điểm lấy ${displayedDistance.round()} m. '
        'Chỉ được xác nhận đã lấy hàng trong phạm vi 500 m.',
      );
      return;
    }
    final paymentInfo = LastMilePaymentInfo.fromOrder(
      widget.order,
      isDelivery: false,
    );
    double? walletBalance;
    double? deductAmount;
    final checkOrderId = (widget.order['id'] as num).toInt();
    if (paymentInfo.hasData && paymentInfo.mustCollectCash) {
      final check = await _verifyWalletBalance(
        orderId: checkOrderId,
        fallbackRequired: paymentInfo.amountToCollect,
        isDelivery: false,
      );
      if (check == null || !mounted) return;
      walletBalance = check.balance;
      deductAmount = check.requiredAmount;
      if (walletBalance < deductAmount) {
        await showInsufficientReconciliationWalletDialog(
          context,
          balance: walletBalance,
          requiredAmount: deductAmount,
          isDelivery: false,
          orderCode: '${widget.order['ma_van_don'] ?? '#$checkOrderId'}',
        );
        WalletService.invalidateCache();
        return;
      }
      final confirmedCash = await _confirmCashNoticeDialog(
        title: 'Xác nhận đã thu tiền mặt & trừ ví',
        headline:
            'Đơn trả tiền mặt (không COD). Hãy xác nhận đã thu đủ phí vận chuyển từ người gửi:',
        info: paymentInfo,
        confirmLabel: 'Đã thu đủ & trừ ví • Chụp ảnh',
        walletBalance: walletBalance,
        deductAmount: deductAmount,
      );
      if (confirmedCash != true || !mounted) return;
    }
    _stopSimulation();
    final source = await _chooseEvidenceSource();
    if (source == null || !mounted) return;

    setState(() => _confirming = true);
    try {
      final evidencePosition = await _evidencePosition();
      final distanceMeters = const Distance().as(
        LengthUnit.Meter,
        evidencePosition,
        destination,
      );
      if (distanceMeters > 500) {
        throw Exception(
          'Bạn còn cách điểm lấy ${distanceMeters.round()} m. '
          'Chỉ được chụp minh chứng trong phạm vi 500 m.',
        );
      }
      final orderId = (widget.order['id'] as num).toInt();
      final image = await _imagePicker.pickImage(
        source: source,
        imageQuality: 65,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (image == null) return;
      final trackingCode = '${widget.order['ma_van_don']}';
      final stampedImage = await _evidenceImageService.stamp(
        sourceBytes: await image.readAsBytes(),
        orderId: orderId,
        trackingCode: trackingCode,
        evidenceLabel: 'XÁC NHẬN NHÂN VIÊN ĐÃ LẤY HÀNG',
        employeeName: _employeeName,
        address: _address,
        latitude: evidencePosition.latitude,
        longitude: evidencePosition.longitude,
        capturedAt: DateTime.now(),
      );
      final evidenceUrl = await _cloudinaryService.uploadEvidence(
        imageBytes: stampedImage,
        trackingCode: trackingCode,
        evidenceType: 'pickup_staff_evidence',
        orderId: orderId,
        address: _address,
        latitude: evidencePosition.latitude,
        longitude: evidencePosition.longitude,
      );
      await _service.confirmPickupWithEvidence(
        orderId: orderId,
        evidenceUrl: evidenceUrl,
        latitude: evidencePosition.latitude,
        longitude: evidencePosition.longitude,
        pickupLatitude: destination.latitude,
        pickupLongitude: destination.longitude,
      );
      WalletService.invalidateCache();
      if (!mounted) return;
      final deducted = deductAmount ?? paymentInfo.amountToCollect;
      final cashNote = paymentInfo.hasData && deducted > 0
          ? ' • Đã trừ ví đối soát ${LastMilePaymentInfo.formatMoney(deducted)}'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã xác nhận lấy hàng$cashNote'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context, true);
    } on CloudinaryUploadException catch (error) {
      _showError(error.message);
    } catch (error) {
      _showError(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _reportCannotContactSender() async {
    final noteController = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.phone_disabled_outlined, size: 36),
        title: const Text('Không liên lạc được người gửi?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Đơn vẫn ở trạng thái chờ lấy hàng để bạn có thể liên hệ và lấy lại sau. '
              'Báo cáo này không thu tiền và không trừ ví.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: noteController,
              maxLines: 2,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Ghi chú (không bắt buộc)',
                hintText: 'Ví dụ: Đã gọi nhiều lần nhưng không bắt máy',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Chụp minh chứng'),
          ),
        ],
      ),
    );
    final note = noteController.text.trim();
    noteController.dispose();
    if (accepted != true || !mounted) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Minh chứng không liên lạc được',
                style: Theme.of(
                  sheetContext,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Chụp ảnh'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Chọn ảnh lịch sử cuộc gọi'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;

    setState(() => _confirming = true);
    try {
      final image = await _imagePicker.pickImage(
        source: source,
        imageQuality: 65,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (image == null) return;
      final position = await _evidencePosition();
      final orderId = (widget.order['id'] as num).toInt();
      final trackingCode = '${widget.order['ma_van_don']}';
      final stampedImage = await _evidenceImageService.stamp(
        sourceBytes: await image.readAsBytes(),
        orderId: orderId,
        trackingCode: trackingCode,
        evidenceLabel: 'KHÔNG LIÊN LẠC ĐƯỢC NGƯỜI GỬI',
        employeeName: _employeeName,
        address: _address,
        latitude: position.latitude,
        longitude: position.longitude,
        capturedAt: DateTime.now(),
      );
      final evidenceUrl = await _cloudinaryService.uploadEvidence(
        imageBytes: stampedImage,
        trackingCode: trackingCode,
        evidenceType: 'pickup_sender_unreachable',
        orderId: orderId,
        address: _address,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      await _service.reportPickupContactFailed(
        orderId: orderId,
        evidenceUrl: evidenceUrl,
        note: note.isEmpty ? null : note,
      );
      if (!mounted) return;
      _showMessage(
        'Đã ghi nhận không liên lạc được. Đơn vẫn chờ lấy hàng để hẹn lại sau.',
      );
      Navigator.pop(context, true);
    } on CloudinaryUploadException catch (error) {
      _showError(error.message);
    } catch (error) {
      _showError(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Marker _marker(LatLng point, IconData icon, Color color) => Marker(
    point: point,
    width: 48,
    height: 48,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
      ),
      child: Icon(icon, color: Colors.white, size: 22),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final stageBadgeLabel = _returning ? 'Đang hoàn hàng' : widget.isDelivery
        ? (_isDelivering ? 'Đang giao hàng' : 'Chuẩn bị giao')
        : (_isClaimed ? 'Đang lấy hàng' : 'Chờ nhận đơn');

    return Scaffold(
      appBar: AppBar(
        backgroundColor: ShipperUi.jadePrimary,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 62,
        automaticallyImplyLeading: false,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                ShipperUi.jadeDeep,
                ShipperUi.jadePrimary,
                ShipperUi.jadeDeep,
              ],
            ),
          ),
        ),
        titleSpacing: 14,
        title: Row(
          children: [
            Material(
              color: ShipperUi.jadeDeep.withValues(alpha: 0.9),
              shape: CircleBorder(
                side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 19,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${widget.order['ma_van_don'] ?? 'Đơn hàng'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  letterSpacing: 0.3,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: ShipperUi.jadeDeep.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6.5,
                    height: 6.5,
                    decoration: BoxDecoration(
                      color: _returning ? const Color(0xFFFBBF24) : _isClaimed
                          ? ShipperUi.jadeBright
                          : const Color(0xFFFDE68A),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    stageBadgeLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: DotsLoadingIndicator())
          : (_error != null && (_current == null || _destination == null))
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ShipperConstrained(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ShipperEmptyStateCard(
                        icon: Icons.location_off_outlined,
                        title: 'Không tải được bản đồ dẫn đường',
                        message: _error!,
                        accentColor: AppColors.error,
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: _prepare,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _current ?? _destination!,
                    initialZoom: 15,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      fallbackUrl:
                          'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                      userAgentPackageName: 'com.vinexpress.app',
                      maxZoom: 19,
                    ),
                    if (_route.isNotEmpty)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _route,
                            strokeWidth: 6.5,
                            color: ShipperUi.jadeBright,
                            borderStrokeWidth: 2.5,
                            borderColor: Colors.white,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        ...vietnamIslandMarkers,
                        if (_warehousePoint != null)
                          _marker(
                            _warehousePoint!,
                            _returning ? Icons.location_on_rounded : Icons.warehouse_rounded,
                            const Color(0xFF0284C7),
                          ),
                        if (_destination != null)
                          _marker(
                            _destination!,
                            _returning ? Icons.assignment_return_rounded : widget.isDelivery
                                ? Icons.flag_rounded
                                : Icons.inventory_2_rounded,
                            widget.isDelivery
                                ? AppColors.error
                                : AppColors.warning,
                          ),
                        if (_current != null)
                          _marker(
                            _current!,
                            Icons.delivery_dining_rounded,
                            ShipperUi.jadePrimary,
                          ),
                      ],
                    ),
                  ],
                ),
                if (_loadingRoute)
                  const Positioned.fill(
                    child: Center(child: DotsLoadingIndicator()),
                  ),
                if (_navigationStarted)
                  Positioned(
                    top: 12,
                    left: 14,
                    right: 14,
                    child: SafeArea(
                      bottom: false,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: ShipperUi.heroGradient,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: ShipperUi.jadeDeep.withValues(alpha: 0.34),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                _turnIcon,
                                color: Colors.white,
                                size: 30,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _instruction,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15.5,
                                    ),
                                  ),
                                  if (_nextTurnMeters != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      _nextTurnMeters! >= 1000
                                          ? 'Còn ${(_nextTurnMeters! / 1000).toStringAsFixed(1)} km'
                                          : 'Còn ${_nextTurnMeters!.round()} m',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: _navigationStarted ? 104 : 14,
                  right: 14,
                  child: Column(
                    children: [
                      Tooltip(
                        message: 'Chỉ đường bằng Google Maps',
                        child: Material(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF111F1D)
                              : Colors.white,
                          elevation: 4,
                          shadowColor: Colors.black26,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color:
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? const Color(0xFF1F3834)
                                  : ShipperUi.jadeBorder,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _openGoogleMaps,
                            child: const SizedBox(
                              width: 42,
                              height: 42,
                              child: Center(
                                child: GoogleMapsLauncherIcon(size: 22),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Tooltip(
                        message: 'Căn giữa tuyến đường',
                        child: Material(
                          color: ShipperUi.jadePrimary,
                          elevation: 4,
                          shadowColor: Colors.black26,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _fitRoute,
                            child: const SizedBox(
                              width: 42,
                              height: 42,
                              child: Icon(
                                Icons.my_location_rounded,
                                size: 21,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: _bottomSheetCard(colors),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _bottomSheetCard(ColorScheme colors) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? const Color(0xFF1F3834) : ShipperUi.jadeBorder;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final tintSoft = isDark ? const Color(0xFF172926) : const Color(0xFFF2FAFA);
    final tintBg = isDark
        ? ShipperUi.jadePrimary.withValues(alpha: 0.2)
        : ShipperUi.jadeTint;
    final subtleBg = isDark ? const Color(0xFF172926) : ShipperUi.surfaceSubtle;
    final accentText = isDark ? ShipperUi.jadeBright : ShipperUi.jadeDeep;

    final stageTitle = _returning ? 'Đang hoàn hàng về người gửi' : widget.isDelivery
        ? (_isDelivering
              ? 'Đang giao tới người nhận'
              : 'Chuẩn bị giao hàng từ kho')
        : (_isClaimed ? 'Đang đến lấy hàng' : 'Xem trước điểm lấy hàng');

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: border)),
        boxShadow: [
          BoxShadow(
            color: ShipperUi.jadeDeep.withValues(alpha: isDark ? 0.35 : 0.1),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.56,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: tintBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border),
                      ),
                      child: Icon(
                        _returning ? Icons.assignment_return_outlined : widget.isDelivery
                            ? Icons.local_shipping_rounded
                            : Icons.inventory_2_rounded,
                        color: accentText,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stageTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                            ),
                          ),
                          if (_distanceKm != null && _durationMinutes != null)
                            Text(
                              '${_distanceKm!.toStringAsFixed(1)} km • '
                              '${_durationMinutes!.ceil()} phút',
                              style: TextStyle(
                                color: accentText,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    Material(
                      color: tintSoft,
                      shape: CircleBorder(side: BorderSide(color: border)),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          setState(() => _detailsExpanded = !_detailsExpanded);
                          _fitRoute();
                        },
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: Icon(
                            _detailsExpanded
                                ? Icons.keyboard_arrow_down_rounded
                                : Icons.keyboard_arrow_up_rounded,
                            color: accentText,
                            size: 21,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _AreaStepBar(
                  isDelivery: widget.isDelivery,
                  returning: _returning,
                  arrived: _canCaptureEvidence,
                ),
                if (_address.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 17,
                        color: accentText,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _address,
                          maxLines: _detailsExpanded ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (!_returning && _warehouseName.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        Icons.warehouse_outlined,
                        size: 16,
                        color: accentText,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.isDelivery
                              ? 'Xuất phát: $_warehouseName'
                              : 'Kho tập kết khu vực đi: $_warehouseName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: accentText,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (_returning)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.warning.withValues(alpha: 0.25)),
                      ),
                      child: Text(
                        'Hoàn trực tiếp về người gửi • Không thu COD\n${widget.order['ly_do_hoan'] ?? ''}',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                if (!_returning) Builder(
                  builder: (_) {
                    final paymentInfo = LastMilePaymentInfo.fromOrder(
                      widget.order,
                      isDelivery: widget.isDelivery,
                    );
                    if (!paymentInfo.hasData) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: LastMilePaymentBanner(
                        info: paymentInfo,
                        warehouseName: _warehouseName,
                        compact: !_detailsExpanded,
                      ),
                    );
                  },
                ),
                if (_detailsExpanded) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: tintSoft,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: tintBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: border),
                          ),
                          child: Icon(
                            Icons.person_outline_rounded,
                            color: accentText,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _contactName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              InkWell(
                                onTap: _phone.isEmpty
                                    ? null
                                    : () => _callPhone(_phone),
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    _phone.isEmpty
                                        ? 'Chưa có số điện thoại'
                                        : _phone,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      color: _phone.isEmpty
                                          ? colors.onSurfaceVariant
                                          : accentText,
                                      fontWeight: _phone.isEmpty
                                          ? null
                                          : FontWeight.w700,
                                      fontSize: 12.5,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_phone.isNotEmpty) ...[
                          IconButton.filledTonal(
                            tooltip: widget.isDelivery && !_returning
                                ? 'Gọi số điện thoại người nhận'
                                : 'Gọi số điện thoại người gửi',
                            onPressed: () => _callPhone(_phone),
                            style: IconButton.styleFrom(
                              backgroundColor: tintBg,
                              foregroundColor: accentText,
                            ),
                            icon: const Icon(Icons.call_outlined, size: 19),
                          ),
                          const SizedBox(width: 6),
                        ],
                        FilledButton.icon(
                          onPressed: _confirming ? null : _startInAppCall,
                          style: FilledButton.styleFrom(
                            backgroundColor: ShipperUi.jadePrimary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            minimumSize: const Size(0, 38),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(
                            Icons.phone_in_talk_rounded,
                            size: 17,
                          ),
                          label: const Text(
                            'Gọi app',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _loadingRoute ? null : _startNavigation,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: accentText,
                            backgroundColor: cardBg,
                            side: BorderSide(color: border),
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: Icon(
                            _navigationStarted
                                ? Icons.navigation_rounded
                                : Icons.directions_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _navigationStarted ? 'Cập nhật đường' : 'Chỉ đường',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _loadingRoute || _preparingSimulation
                              ? null
                              : _toggleSimulation,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: accentText,
                            backgroundColor: cardBg,
                            side: BorderSide(color: border),
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: Icon(
                            _preparingSimulation
                                ? Icons.hourglass_top_rounded
                                : _simulating
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _preparingSimulation
                                ? 'Đang tạo tuyến...'
                                : _simulating
                                ? 'Dừng giả lập'
                                : 'Giả lập đi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_returning && _usingSimulatedPosition) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Chế độ giả lập: xác nhận hoàn hàng cần GPS thật.',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _loadingRoute || _confirming
                          ? null
                          : widget.isDelivery
                          ? _confirmDeliveryStep
                          : !_isClaimed
                          ? _claimOrderHere
                          : _confirmPickedUp,
                      style: FilledButton.styleFrom(
                        backgroundColor: ShipperUi.jadePrimary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: Icon(
                        _confirming
                            ? Icons.hourglass_top_rounded
                            : _returning
                            ? (_canCaptureEvidence ? Icons.camera_alt_rounded : Icons.location_on_outlined)
                            : widget.isDelivery
                            ? (_isDelivering
                                  ? (_canCaptureEvidence
                                        ? Icons.camera_alt_rounded
                                        : Icons.location_on_outlined)
                                  : Icons.delivery_dining_rounded)
                            : !_isClaimed
                            ? Icons.pan_tool_alt_outlined
                            : (_canCaptureEvidence
                                  ? Icons.camera_alt_rounded
                                  : Icons.location_on_outlined),
                        size: 19,
                      ),
                      label: Text(
                        _confirming
                            ? 'Đang xử lý...'
                            : _returning
                            ? (_canCaptureEvidence ? 'Chụp ảnh & hoàn hàng' : 'Hoàn hàng (cần ≤ 500m)')
                            : widget.isDelivery
                            ? (_isDelivering
                                  ? (_canCaptureEvidence
                                        ? 'Chụp ảnh & giao hàng'
                                        : 'Đã giao hàng (cần ≤ 500m)')
                                  : 'Bắt đầu giao hàng')
                            : !_isClaimed
                            ? 'Nhận đơn này'
                            : (_canCaptureEvidence
                                  ? 'Chụp ảnh & lấy hàng'
                                  : 'Đã lấy hàng (cần ≤ 500m)'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ),
                  if (_isDelivering && widget.isDelivery) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _loadingRoute || _confirming ? null : _reportDeliveryFailure,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: BorderSide(color: AppColors.error.withValues(alpha: 0.35)),
                          minimumSize: const Size(0, 44),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.report_problem_outlined, size: 18),
                        label: const Text('Báo giao thất bại & hoàn hàng', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                  if (!widget.isDelivery && _isClaimed) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: _loadingRoute || _confirming
                            ? null
                            : _reportCannotContactSender,
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFDC2626),
                          backgroundColor: subtleBg,
                          minimumSize: const Size(0, 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(
                          Icons.report_problem_outlined,
                          size: 18,
                        ),
                        label: const Text(
                          'Không liên lạc được người gửi',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AreaStepBar extends StatelessWidget {
  const _AreaStepBar({required this.isDelivery, required this.arrived, this.returning = false});

  final bool isDelivery;
  final bool arrived;
  final bool returning;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        _stepItem(
          label: returning ? 'Giao thất bại' : 'Kho cấp 2',
          active: !arrived,
          done: true,
          colors: colors,
        ),
        Expanded(
          child: Container(
            height: 2,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: arrived
                  ? ShipperUi.jadePrimary
                  : colors.outlineVariant.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
        _stepItem(
          label: returning ? 'Hoàn người gửi' : isDelivery ? 'Điểm giao hàng' : 'Điểm lấy hàng',
          active: true,
          done: arrived,
          colors: colors,
        ),
      ],
    );
  }

  Widget _stepItem({
    required String label,
    required bool active,
    required bool done,
    required ColorScheme colors,
  }) {
    final color = done || active
        ? ShipperUi.jadePrimary
        : colors.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          done
              ? Icons.check_circle_rounded
              : active
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_unchecked_rounded,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: done || active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
