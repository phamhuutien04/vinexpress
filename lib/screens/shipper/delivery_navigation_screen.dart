import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../widgets/vietnam_island_markers.dart';
import '../../widgets/google_maps_launcher_icon.dart';
import '../../widgets/dots_loading_indicator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../shared/agora_voice_call_screen.dart';
import '../../services/shipper_service.dart';
import '../../services/shipper_tracking_sync.dart';
import '../../services/wallet_service.dart';
import '../../services/cloudinary_service.dart';
import '../../services/evidence_image_service.dart';
import '../../services/customer_auth_service.dart';
import 'shipper_wallet_screen.dart';
import 'widgets/shipper_design.dart';

class DeliveryNavigationScreen extends StatefulWidget {
  const DeliveryNavigationScreen({super.key, required this.order});

  final Map<String, dynamic> order;

  @override
  State<DeliveryNavigationScreen> createState() =>
      _DeliveryNavigationScreenState();
}

class _DeliveryNavigationScreenState extends State<DeliveryNavigationScreen> {
  final _mapController = MapController();
  final _shipperService = ShipperService();
  final _cloudinaryService = CloudinaryService();
  final _evidenceImageService = EvidenceImageService();
  final _imagePicker = ImagePicker();
  StreamSubscription<Position>? _positionSubscription;
  Timer? _simulationTimer;
  LatLng? _shipper;
  LatLng? _pickup;
  LatLng? _delivery;
  List<LatLng> _route = [];
  bool _toReceiver = false;
  bool _returning = false;
  bool _navigationStarted = false;
  bool _simulating = false;
  bool _simulatedThisStage = false;
  // GPS thật có thể gửi lại vị trí cũ sau khi giả lập dừng. Giữ lại điểm đã
  // đến để ảnh minh chứng và bước xác nhận dùng đúng vị trí của chặng này.
  LatLng? _simulatedArrivalPosition;
  bool _loadingRoute = true;
  bool _updatingStatus = false;
  double? _distanceKm;
  double? _durationMinutes;
  String? _error;
  LatLng? _lastRouteOrigin;
  String _instruction = 'Đi thẳng theo tuyến đường';
  double? _nextTurnMeters;
  String? _turnModifier;
  DateTime? _lastLocationSyncAt;
  LatLng? _lastSyncedPosition;
  late final ShipperTrackingSync _trackingSync;
  ShipperTrackingSample? _lastTrackingSample;
  String? _historySyncError;
  bool _historySaved = false;
  bool _detailsExpanded = true;

  String get _employeeName =>
      CustomerAuthService.currentEmployee?['ho_ten'] as String? ?? 'Shipper';

  LatLng get _target => (_toReceiver ? _delivery : _pickup)!;

  @override
  void initState() {
    super.initState();
    _trackingSync = ShipperTrackingSync(
      service: _shipperService,
      onHistoryResult: (error) {
        if (mounted) {
          setState(() {
            _historySyncError = error;
            _historySaved = error == null;
          });
        }
      },
    );
    _returning = widget.order['trang_thai'] == 'GIAO_HANG_THAT_BAI';
    _toReceiver =
        const {
          'DA_LAY_HANG',
          'GIAO_CHO_SHIPPER',
          'DANG_GIAO_HANG',
        }.contains(widget.order['trang_thai']) &&
        !_returning;
    // Tải trước thông tin ví ở nền để khi bấm chụp ảnh không mất thời gian chờ RPC ví
    unawaited(
      WalletService().getWalletInfo().then<void>((_) {}, onError: (_) {}),
    );
    _prepareNavigation();
  }

  Future<void> _prepareNavigation() async {
    try {
      await _refreshStageFromServer();
      _pickup = _coordinatesFromOrder('nguoi_gui_vi_do', 'nguoi_gui_kinh_do');
      _delivery = _coordinatesFromOrder(
        'nguoi_nhan_vi_do',
        'nguoi_nhan_kinh_do',
      );
      _pickup ??= await _coordinatesForAddress(
        '${widget.order['nguoi_gui_dia_chi'] ?? ''}',
      );
      _delivery ??= await _coordinatesForAddress(
        '${widget.order['nguoi_nhan_dia_chi'] ?? ''}',
      );
      if (_pickup == null || _delivery == null) {
        throw Exception('missing coordinates');
      }
      if (!mounted) return;
      setState(() {});
      await _startTracking();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingRoute = false;
        _error =
            'Đơn hàng chưa có tọa độ hợp lệ. Hãy kiểm tra lại địa chỉ lấy và giao hàng.';
      });
    }
  }

  Future<void> _refreshStageFromServer() async {
    final orderId = (widget.order['id'] as num).toInt();
    try {
      final activeOrders = await _shipperService.getActiveOrders();
      final latest = activeOrders.cast<Map<String, dynamic>?>().firstWhere(
        (order) => (order?['id'] as num?)?.toInt() == orderId,
        orElse: () => null,
      );
      if (latest == null) return;
      widget.order.addAll(latest);
      _returning = latest['trang_thai'] == 'GIAO_HANG_THAT_BAI';
      _toReceiver =
          const {
            'DA_LAY_HANG',
            'GIAO_CHO_SHIPPER',
            'DANG_GIAO_HANG',
          }.contains(latest['trang_thai']) &&
          !_returning;
    } catch (_) {
      // Vẫn cho phép mở bản đồ khi mạng tạm thời gián đoạn.
    }
  }

  LatLng? _coordinatesFromOrder(String latitudeKey, String longitudeKey) {
    final latitude = widget.order[latitudeKey];
    final longitude = widget.order[longitudeKey];
    final latitudeNumber = latitude is num
        ? latitude.toDouble()
        : double.tryParse('$latitude');
    final longitudeNumber = longitude is num
        ? longitude.toDouble()
        : double.tryParse('$longitude');
    if (latitudeNumber == null || longitudeNumber == null) return null;
    return LatLng(latitudeNumber, longitudeNumber);
  }

  Future<LatLng?> _coordinatesForAddress(String address) async {
    if (address.trim().isEmpty) return null;
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'format': 'jsonv2',
      'q': address,
      'countrycodes': 'vn',
      'limit': '1',
    });
    final response = await http
        .get(uri, headers: const {'User-Agent': 'VinExpress Flutter App'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) return null;
    final results = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    if (results.isEmpty) return null;
    final result = results.first as Map<String, dynamic>;
    final latitude = double.tryParse('${result['lat']}');
    final longitude = double.tryParse('${result['lon']}');
    if (latitude == null || longitude == null) return null;
    return LatLng(latitude, longitude);
  }

  Future<void> _startTracking() async {
    try {
      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;
      setState(() {
        _shipper = LatLng(current.latitude, current.longitude);
      });
      unawaited(_loadRoute());
      unawaited(
        _syncTrackingLocation(
          _shipper!,
          accuracyMeters: current.accuracy,
          source: current.isMocked ? 'GPS_MOCK' : 'GPS_THIET_BI',
          force: true,
        ),
      );

      _positionSubscription =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 20,
            ),
          ).listen((position) {
            if (!mounted) return;
            if (_simulating || _simulatedArrivalPosition != null) return;
            final updatedPosition = LatLng(
              position.latitude,
              position.longitude,
            );
            setState(() {
              _shipper = updatedPosition;
            });
            unawaited(
              _syncTrackingLocation(
                updatedPosition,
                accuracyMeters: position.accuracy,
                source: position.isMocked ? 'GPS_MOCK' : 'GPS_THIET_BI',
              ),
            );
            final lastOrigin = _lastRouteOrigin;
            if (_navigationStarted &&
                !_loadingRoute &&
                (lastOrigin == null ||
                    const Distance().as(
                          LengthUnit.Meter,
                          lastOrigin,
                          updatedPosition,
                        ) >=
                        50)) {
              unawaited(_loadRoute());
            }
          });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingRoute = false;
          _error = 'Không lấy được vị trí hiện tại của shipper.';
        });
      }
    }
  }

  Future<void> _loadRoute() async {
    final from = _shipper;
    if (from == null) return;
    setState(() {
      _loadingRoute = true;
      _error = null;
    });
    try {
      final path =
          '/route/v1/driving/'
          '${from.longitude},${from.latitude};'
          '${_target.longitude},${_target.latitude}';
      final uri = Uri.https('router.project-osrm.org', path, {
        'overview': 'full',
        'geometries': 'geojson',
        'steps': 'true',
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception();
      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final routes = data['routes'] as List;
      if (routes.isEmpty) throw Exception();
      final route = routes.first as Map<String, dynamic>;
      final legs = route['legs'] as List?;
      final steps = legs == null || legs.isEmpty
          ? const <dynamic>[]
          : ((legs.first as Map<String, dynamic>)['steps'] as List? ??
                const <dynamic>[]);
      final currentStep = steps.isEmpty
          ? null
          : Map<String, dynamic>.from(steps.first as Map);
      final geometry = route['geometry'] as Map<String, dynamic>;
      final coordinates = geometry['coordinates'] as List;
      final points = coordinates.map((coordinate) {
        final pair = coordinate as List;
        return LatLng((pair[1] as num).toDouble(), (pair[0] as num).toDouble());
      }).toList();
      if (!mounted) return;
      setState(() {
        _route = points;
        _lastRouteOrigin = from;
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
        _loadingRoute = false;
      });
      _fitRoute();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingRoute = false;
          _error = 'Không tải được tuyến đường. Hãy thử lại.';
        });
      }
    }
  }

  Future<void> _syncTrackingLocation(
    LatLng position, {
    double? accuracyMeters,
    String source = 'GPS_THIET_BI',
    bool force = false,
  }) async {
    final now = DateTime.now();
    final lastTime = _lastLocationSyncAt;
    final lastPosition = _lastSyncedPosition;
    final movedMeters = lastPosition == null
        ? double.infinity
        : const Distance().as(LengthUnit.Meter, lastPosition, position);
    if (!force &&
        lastTime != null &&
        now.difference(lastTime) < const Duration(seconds: 1) &&
        movedMeters < 8) {
      return;
    }

    _lastLocationSyncAt = now;
    _lastSyncedPosition = position;
    final sample = ShipperTrackingSample(
      orderId: (widget.order['id'] as num).toInt(),
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: accuracyMeters,
      source: source,
    );
    _lastTrackingSample = sample;
    await _trackingSync.submit(sample);
  }

  void _fitRoute() {
    if (_route.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: [_shipper!, _target, ..._route],
          padding: EdgeInsets.fromLTRB(
            42,
            150,
            42,
            _detailsExpanded ? 390 : 175,
          ),
          maxZoom: 18.5,
        ),
      );
    });
  }

  Future<void> _switchToDelivery() async {
    if (!await _ensureWithinActionRange(
      target: _pickup,
      targetName: 'điểm lấy hàng',
      actionName: 'chụp ảnh xác nhận lấy hàng',
    )) {
      return;
    }
    _stopSimulation();
    setState(() => _updatingStatus = true);
    try {
      if (!await _hasEnoughWalletForNoCodPickup()) return;

      final image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 65,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (image == null) return;
      final capturedPosition = await _evidencePosition();
      final stampedImage = await _prepareEvidenceBytes(
        image: image,
        orderId: widget.order['id'] as int,
        trackingCode: '${widget.order['ma_van_don']}',
        evidenceLabel: 'XÁC NHẬN ĐÃ LẤY HÀNG',
        employeeName: _employeeName,
        address: '${widget.order['nguoi_gui_dia_chi']}',
        latitude: capturedPosition.latitude,
        longitude: capturedPosition.longitude,
        capturedAt: DateTime.now(),
      );
      final evidenceUrl = await _cloudinaryService.uploadEvidence(
        imageBytes: stampedImage,
        trackingCode: '${widget.order['ma_van_don']}',
        evidenceType: 'pickup_evidence',
        orderId: widget.order['id'] as int,
        address: '${widget.order['nguoi_gui_dia_chi']}',
        latitude: capturedPosition.latitude,
        longitude: capturedPosition.longitude,
      );
      await _shipperService.updateDeliveryStage(
        orderId: widget.order['id'] as int,
        status: 'DA_LAY_HANG',
        latitude: capturedPosition.latitude,
        longitude: capturedPosition.longitude,
        evidenceUrl: evidenceUrl,
      );
      if (!mounted) return;
      widget.order['trang_thai'] = 'DA_LAY_HANG';
      setState(() {
        _toReceiver = true;
        _simulatedThisStage = false;
        _simulatedArrivalPosition = null;
        _distanceKm = null;
        _durationMinutes = null;
        _route = [];
      });
      await _loadRoute();
    } on CloudinaryUploadException catch (error) {
      if (mounted) _showError(error.message);
    } on TimeoutException {
      if (mounted) {
        _showError(
          'Xử lý hoặc tải ảnh quá thời gian. Vui lòng chụp lại ảnh và thử lại.',
        );
      }
    } on ShipperServiceException catch (error) {
      // Database đã cập nhật nhưng dữ liệu màn hình cũ có thể chưa
      // kịp đổi. Trường hợp này coi như xác nhận đã thành công.
      if (error.message.contains('DA_LAY_HANG sang DA_LAY_HANG')) {
        widget.order['trang_thai'] = 'DA_LAY_HANG';
        if (mounted) {
          setState(() {
            _toReceiver = true;
            _simulatedThisStage = false;
            _simulatedArrivalPosition = null;
            _distanceKm = null;
            _durationMinutes = null;
            _route = [];
          });
          await _loadRoute();
        }
      } else if (mounted) {
        _showError(error.message);
      }
    } catch (error) {
      if (mounted) _showError('Không thể lưu ảnh minh chứng: $error');
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _startNavigation() async {
    if (_shipper == null) {
      _showError('Chưa lấy được vị trí hiện tại của shipper.');
      return;
    }
    setState(() {
      _navigationStarted = true;
      _detailsExpanded = false;
    });
    await _loadRoute();
  }

  Future<void> _toggleSimulation() async {
    if (_simulating) {
      _stopSimulation();
      return;
    }
    if (_route.length < 2) {
      setState(() => _navigationStarted = true);
      await _loadRoute();
    }
    if (!mounted || _route.length < 2) {
      _showError('Chưa có tuyến đường để giả lập.');
      return;
    }

    final simulationRoute = List<LatLng>.from(_route);
    var index = 0;
    var cameraTick = 0;
    final pointsPerTick = (simulationRoute.length / 120)
        .ceil()
        .clamp(1, 20)
        .toInt();
    setState(() {
      _navigationStarted = true;
      _simulating = true;
      _simulatedThisStage = false;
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
        _shipper = current;
        _route = remainingRoute;
        _distanceKm = remainingMeters / 1000;
        _durationMinutes = remainingMeters / 1000 / 25 * 60;
        _nextTurnMeters = remainingMeters;
        _instruction = remainingMeters < 80
            ? 'Sắp đến điểm đích'
            : 'Tiếp tục đi theo tuyến đường';
      });
      if (index < simulationRoute.length - 1) {
        unawaited(_syncTrackingLocation(current, source: 'GIA_LAP'));
      }
      cameraTick++;
      if (cameraTick == 1 || cameraTick % 4 == 0) {
        _fitRoute();
      }

      if (index >= simulationRoute.length - 1) {
        unawaited(
          _syncTrackingLocation(current, source: 'GIA_LAP', force: true),
        );
        _stopSimulation(reachedDestination: true);
      }
    });
  }

  double _polylineMeters(List<LatLng> points) {
    if (points.length < 2) return 0;
    var meters = 0.0;
    const distance = Distance();
    for (var index = 1; index < points.length; index++) {
      meters += distance.as(LengthUnit.Meter, points[index - 1], points[index]);
    }
    return meters;
  }

  void _stopSimulation({bool reachedDestination = false}) {
    _simulationTimer?.cancel();
    _simulationTimer = null;
    if (!mounted) return;
    setState(() {
      _simulating = false;
      if (reachedDestination) {
        _simulatedThisStage = true;
        _simulatedArrivalPosition = _shipper;
        _distanceKm = 0;
        _durationMinutes = 0;
        _nextTurnMeters = 0;
        _instruction = 'Đã đến điểm đích';
      }
    });
    if (reachedDestination) {
      AppNotice.show(
        context,
        AppSnackBar(
          content: Text(
            _toReceiver
                ? 'Giả lập đã đến địa chỉ người nhận'
                : _returning
                ? 'Giả lập đã quay lại địa chỉ người gửi'
                : 'Giả lập đã đến điểm lấy hàng',
          ),
        ),
      );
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
    if (type == 'arrive') return 'Bạn sắp đến điểm đích';
    if (type == 'roundabout' || type == 'rotary') {
      return 'Đi vào vòng xuyến$roadText';
    }
    if (modifier.contains('left')) return 'Rẽ trái$roadText';
    if (modifier.contains('right')) return 'Rẽ phải$roadText';
    if (modifier == 'uturn') return 'Quay đầu$roadText';
    return road.isEmpty ? 'Đi thẳng theo tuyến đường' : 'Đi thẳng trên $road';
  }

  IconData get _turnIcon {
    final modifier = _turnModifier ?? '';
    if (modifier.contains('left')) return Icons.turn_left_rounded;
    if (modifier.contains('right')) return Icons.turn_right_rounded;
    if (modifier == 'uturn') return Icons.u_turn_left_rounded;
    return Icons.straight_rounded;
  }

  Future<void> _completeDelivery() async {
    if (!await _ensureWithinActionRange(
      target: _delivery,
      targetName: 'địa chỉ người nhận',
      actionName: 'chụp ảnh xác nhận giao hàng',
    )) {
      return;
    }
    _stopSimulation();
    setState(() => _updatingStatus = true);
    try {
      if (!await _hasEnoughWalletForCod()) return;

      final image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 65,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (image == null) return;
      final capturedPosition = await _evidencePosition();
      final stampedImage = await _prepareEvidenceBytes(
        image: image,
        orderId: widget.order['id'] as int,
        trackingCode: '${widget.order['ma_van_don']}',
        evidenceLabel: 'XÁC NHẬN ĐÃ GIAO HÀNG',
        employeeName: _employeeName,
        address: '${widget.order['nguoi_nhan_dia_chi']}',
        latitude: capturedPosition.latitude,
        longitude: capturedPosition.longitude,
        capturedAt: DateTime.now(),
      );
      final evidenceUrl = await _cloudinaryService.uploadEvidence(
        imageBytes: stampedImage,
        trackingCode: '${widget.order['ma_van_don']}',
        evidenceType: 'delivery_evidence',
        orderId: widget.order['id'] as int,
        address: '${widget.order['nguoi_nhan_dia_chi']}',
        latitude: capturedPosition.latitude,
        longitude: capturedPosition.longitude,
      );
      await _shipperService.updateDeliveryStage(
        orderId: widget.order['id'] as int,
        status: 'DA_GIAO_HANG',
        latitude: capturedPosition.latitude,
        longitude: capturedPosition.longitude,
        evidenceUrl: evidenceUrl,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on CloudinaryUploadException catch (error) {
      if (mounted) _showError(error.message);
    } on TimeoutException {
      if (mounted) {
        _showError(
          'Xử lý hoặc tải ảnh quá thời gian. Vui lòng chụp lại ảnh và thử lại.',
        );
      }
    } on ShipperServiceException catch (error) {
      if (!mounted) return;
      if (error.message.contains('Số dư ví không đủ')) {
        await _showWalletRequired(error.message);
      } else {
        _showError(error.message);
      }
    } catch (error) {
      if (mounted) _showError('Không thể lưu ảnh minh chứng: $error');
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  double? _currentDistanceMetersTo(LatLng? target) {
    final shipper = _simulatedArrivalPosition ?? _shipper;
    if (shipper == null || target == null) return null;
    final straightMeters = const Distance().as(
      LengthUnit.Meter,
      shipper,
      target,
    );
    final isCurrentTarget =
        (_toReceiver ? _delivery : _pickup) == target && _distanceKm != null;
    if (isCurrentTarget) {
      return math.max(straightMeters, _distanceKm! * 1000);
    }
    return straightMeters;
  }

  bool get _canCaptureCurrentTarget {
    final target = _toReceiver ? _delivery : _pickup;
    final meters = _currentDistanceMetersTo(target);
    return meters != null && meters <= 500;
  }

  Future<bool> _ensureWithinActionRange({
    required LatLng? target,
    required String targetName,
    required String actionName,
  }) async {
    if (target == null) {
      _showError('Chưa xác định được tọa độ $targetName.');
      return false;
    }

    var distanceMeters = _currentDistanceMetersTo(target);
    // Nếu luồng GPS trực tiếp đã xác nhận trong bán kính <= 500m thì mở Camera ngay lập tức,
    // chỉ gọi lấy GPS mới khi chưa có vị trí hoặc vị trí cũ đang báo > 500m.
    if ((distanceMeters == null || distanceMeters > 500) &&
        !_simulating &&
        _simulatedArrivalPosition == null &&
        !_simulatedThisStage) {
      try {
        final fresh = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 4),
          ),
        );
        if (mounted) {
          setState(() {
            _shipper = LatLng(fresh.latitude, fresh.longitude);
          });
        }
        distanceMeters = _currentDistanceMetersTo(target);
      } catch (_) {}
    }

    if (distanceMeters == null) {
      _showError('Chưa xác định được vị trí hiện tại để $actionName.');
      return false;
    }
    if (distanceMeters <= 500) return true;
    _showError(
      'Bạn còn cách $targetName ${distanceMeters.round()} m. '
      'Chỉ được $actionName trong phạm vi 500 m.',
    );
    return false;
  }

  Future<void> _reportDeliveryFailure() async {
    if (!await _ensureWithinActionRange(
      target: _delivery,
      targetName: 'địa chỉ người nhận',
      actionName: 'chụp ảnh báo giao thất bại',
    )) {
      return;
    }
    if (!mounted) return;
    final reasonController = TextEditingController();
    var canContinue = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          icon: const Icon(Icons.edit_note_rounded, size: 36),
          title: const Text('Nhập lý do không giao được'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.warning.withValues(alpha: .45),
                  ),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, color: AppColors.warning),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Lưu ý: Hãy gọi cho người nhận ít nhất 3 cuộc, '
                        'mỗi cuộc cách nhau 3 phút trước khi báo giao thất bại.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: reasonController,
                autofocus: true,
                maxLines: 3,
                maxLength: 300,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText:
                      'Ví dụ: Đã gọi 3 lần nhưng người nhận không nghe máy',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {
                  final enabled = value.trim().isNotEmpty;
                  if (enabled != canContinue) {
                    setDialogState(() => canContinue = enabled);
                  }
                },
                onSubmitted: (_) {
                  if (canContinue) Navigator.pop(dialogContext, true);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton.icon(
              onPressed: canContinue
                  ? () => Navigator.pop(dialogContext, true)
                  : null,
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Chụp minh chứng'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true || reason.isEmpty || !mounted) return;

    setState(() => _updatingStatus = true);
    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 65,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (image == null) return;
      final position = await _evidencePosition();
      final orderId = (widget.order['id'] as num).toInt();
      final trackingCode = '${widget.order['ma_van_don']}';
      final evidenceBytes = await _prepareEvidenceBytes(
        image: image,
        orderId: orderId,
        trackingCode: trackingCode,
        evidenceLabel: 'GIAO HÀNG THẤT BẠI',
        employeeName: _employeeName,
        address: '${widget.order['nguoi_nhan_dia_chi']}',
        latitude: position.latitude,
        longitude: position.longitude,
        capturedAt: DateTime.now(),
      );
      final evidenceUrl = await _cloudinaryService.uploadEvidence(
        imageBytes: evidenceBytes,
        trackingCode: trackingCode,
        evidenceType: 'delivery_failed_evidence',
        orderId: orderId,
        address: '${widget.order['nguoi_nhan_dia_chi']}',
        latitude: position.latitude,
        longitude: position.longitude,
      );
      await _shipperService.reportDeliveryFailed(
        orderId: orderId,
        reason: reason,
        evidenceUrl: evidenceUrl,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!mounted) return;
      widget.order['trang_thai'] = 'GIAO_HANG_THAT_BAI';
      _stopSimulation();
      setState(() {
        _returning = true;
        _toReceiver = false;
        _navigationStarted = false;
        _simulatedThisStage = false;
        _simulatedArrivalPosition = null;
      });
      await _loadRoute();
      if (mounted) {
        AppNotice.show(
          context,
          AppSnackBar(
            content: Text(
              'Đã ghi nhận giao thất bại. Hãy mang kiện về trả người gửi.',
            ),
          ),
        );
      }
    } on CloudinaryUploadException catch (error) {
      if (mounted) _showError(error.message);
    } on ShipperServiceException catch (error) {
      if (mounted) _showError(error.message);
    } catch (error) {
      if (mounted) _showError('Không thể báo giao thất bại: $error');
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _reportPickupFailure() async {
    if (!await _ensureWithinActionRange(
      target: _pickup,
      targetName: 'điểm lấy hàng',
      actionName: 'chụp ảnh báo không nhận được hàng',
    )) {
      return;
    }
    if (!mounted) return;

    final reasonController = TextEditingController();
    var canContinue = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          icon: const Icon(Icons.inventory_2_outlined, size: 36),
          title: const Text('Không nhận được hàng'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Hãy liên hệ người gửi ít nhất 3 cuộc, mỗi cuộc cách nhau '
                  '3 phút trước khi kết thúc đơn.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: reasonController,
                autofocus: true,
                maxLines: 3,
                maxLength: 300,
                decoration: const InputDecoration(
                  hintText: 'Ghi rõ lý do không nhận được kiện từ người gửi',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {
                  final enabled = value.trim().isNotEmpty;
                  if (enabled != canContinue) {
                    setDialogState(() => canContinue = enabled);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton.icon(
              onPressed: canContinue
                  ? () => Navigator.pop(dialogContext, true)
                  : null,
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Chụp minh chứng'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true || reason.isEmpty || !mounted) return;

    setState(() => _updatingStatus = true);
    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 65,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (image == null) return;
      final position = await _evidencePosition();
      final orderId = (widget.order['id'] as num).toInt();
      final trackingCode = '${widget.order['ma_van_don']}';
      final evidenceBytes = await _prepareEvidenceBytes(
        image: image,
        orderId: orderId,
        trackingCode: trackingCode,
        evidenceLabel: 'KHÔNG NHẬN ĐƯỢC HÀNG TỪ NGƯỜI GỬI',
        employeeName: _employeeName,
        address: '${widget.order['nguoi_gui_dia_chi']}',
        latitude: position.latitude,
        longitude: position.longitude,
        capturedAt: DateTime.now(),
      );
      final evidenceUrl = await _cloudinaryService.uploadEvidence(
        imageBytes: evidenceBytes,
        trackingCode: trackingCode,
        evidenceType: 'pickup_failed_evidence',
        orderId: orderId,
        address: '${widget.order['nguoi_gui_dia_chi']}',
        latitude: position.latitude,
        longitude: position.longitude,
      );
      await _shipperService.reportPickupFailed(
        orderId: orderId,
        reason: reason,
        evidenceUrl: evidenceUrl,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!mounted) return;
      AppNotice.show(
        context,
        AppSnackBar(
          content: Text(
            'Đã ghi nhận không nhận được hàng. Đơn đã kết thúc và không bị trừ ví.',
          ),
        ),
      );
      Navigator.pop(context, true);
    } on CloudinaryUploadException catch (error) {
      if (mounted) _showError(error.message);
    } on ShipperServiceException catch (error) {
      if (mounted) _showError(error.message);
    } catch (error) {
      if (mounted) _showError('Không thể báo không nhận được hàng: $error');
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _completeReturn() async {
    if (!await _ensureWithinActionRange(
      target: _pickup,
      targetName: 'địa chỉ người gửi',
      actionName: 'chụp ảnh xác nhận hoàn hàng',
    )) {
      return;
    }

    setState(() => _updatingStatus = true);
    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 65,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (image == null) return;
      final position = await _evidencePosition();
      final orderId = (widget.order['id'] as num).toInt();
      final trackingCode = '${widget.order['ma_van_don']}';
      final evidenceBytes = await _prepareEvidenceBytes(
        image: image,
        orderId: orderId,
        trackingCode: trackingCode,
        evidenceLabel: 'NGƯỜI GỬI ĐÃ NHẬN LẠI HÀNG',
        employeeName: _employeeName,
        address: '${widget.order['nguoi_gui_dia_chi']}',
        latitude: position.latitude,
        longitude: position.longitude,
        capturedAt: DateTime.now(),
      );
      final evidenceUrl = await _cloudinaryService.uploadEvidence(
        imageBytes: evidenceBytes,
        trackingCode: trackingCode,
        evidenceType: 'return_to_sender_evidence',
        orderId: orderId,
        address: '${widget.order['nguoi_gui_dia_chi']}',
        latitude: position.latitude,
        longitude: position.longitude,
      );
      await _shipperService.confirmReturnedToSender(
        orderId: orderId,
        evidenceUrl: evidenceUrl,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on CloudinaryUploadException catch (error) {
      if (mounted) _showError(error.message);
    } on ShipperServiceException catch (error) {
      if (mounted) _showError(error.message);
    } catch (error) {
      if (mounted) _showError('Không thể xác nhận hoàn hàng: $error');
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<bool> _hasEnoughWalletForCod() async {
    final cod = (widget.order['cod'] as num?)?.toDouble() ?? 0;
    if (cod <= 0) return true;

    var wallet = await WalletService().getWalletInfo();
    var balance = (wallet['so_du'] as num?)?.toDouble() ?? 0;
    if (balance >= cod) return true;

    wallet = await WalletService().getWalletInfo(forceRefresh: true);
    balance = (wallet['so_du'] as num?)?.toDouble() ?? 0;
    if (balance >= cod) return true;

    await _showWalletRequired(
      'Đơn hàng cần thu hộ ${_money(cod)}, nhưng ví chỉ còn '
      '${_money(balance)}. Bạn cần nạp thêm ${_money(cod - balance)} '
      'trước khi xác nhận đã giao.',
    );
    return false;
  }

  Future<Uint8List> _prepareEvidenceBytes({
    required XFile image,
    required int orderId,
    required String trackingCode,
    required String evidenceLabel,
    required String employeeName,
    required String address,
    required double latitude,
    required double longitude,
    required DateTime capturedAt,
  }) async {
    final sourceBytes = await image.readAsBytes().timeout(
      const Duration(seconds: 15),
    );

    return _evidenceImageService
        .stamp(
          sourceBytes: sourceBytes,
          orderId: orderId,
          trackingCode: trackingCode,
          evidenceLabel: evidenceLabel,
          employeeName: employeeName,
          address: address,
          latitude: latitude,
          longitude: longitude,
          capturedAt: capturedAt,
        )
        .timeout(const Duration(seconds: 30));
  }

  Future<bool> _hasEnoughWalletForNoCodPickup() async {
    final cod = (widget.order['cod'] as num?)?.toDouble() ?? 0;
    if (cod > 0) return true;

    final paymentMethod = '${widget.order['phuong_thuc_thanh_toan'] ?? ''}'
        .trim()
        .toUpperCase();
    if (paymentMethod == 'VI') return true;

    final shippingFee =
        (widget.order['phi_van_chuyen'] as num?)?.toDouble() ?? 0;
    if (shippingFee <= 0) return true;

    var wallet = await WalletService().getWalletInfo();
    var balance = (wallet['so_du'] as num?)?.toDouble() ?? 0;
    if (balance >= shippingFee) return true;

    wallet = await WalletService().getWalletInfo(forceRefresh: true);
    balance = (wallet['so_du'] as num?)?.toDouble() ?? 0;
    if (balance >= shippingFee) return true;

    await _showWalletRequired(
      'Đơn không COD: người gửi trả phí vận chuyển ${_money(shippingFee)} '
      'khi lấy hàng. Ví của bạn chỉ còn ${_money(balance)}, cần nạp thêm '
      '${_money(shippingFee - balance)} để đối soát trước khi xác nhận lấy hàng.',
    );
    return false;
  }

  Future<void> _showWalletRequired(String message) async {
    if (!mounted) return;
    final openWallet = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.account_balance_wallet_outlined,
          color: AppColors.warning,
          size: 36,
        ),
        title: const Text('Số dư ví không đủ'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Để sau'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.add_card_rounded),
            label: const Text('Nạp tiền'),
          ),
        ],
      ),
    );

    if (openWallet == true && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Ví shipper')),
            body: const ShipperWalletScreen(isActive: true),
          ),
        ),
      );
    }
  }

  String _money(dynamic value) {
    final number = (value as num?)?.round() ?? 0;
    final formatted = number.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
    return '$formattedđ';
  }

  Future<LatLng> _evidencePosition() async {
    final simulatedArrival = _simulatedArrivalPosition;
    if (simulatedArrival != null) return simulatedArrival;
    // Dùng ngay vị trí GPS đang theo dõi thời gian thực thay vì chờ lấy lại GPS lạnh (3-20s) sau khi đóng Camera
    if (_shipper != null) return _shipper!;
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

  void _showError(String message) {
    AppNotice.show(
      context,
      AppSnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  Future<void> _startInAppCall(String contactName) async {
    final orderId = (widget.order['id'] as num?)?.toInt();
    if (orderId == null) {
      _showError('Không xác định được đơn hàng để gọi.');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AgoraVoiceCallScreen(
          orderId: orderId,
          contactName: contactName,
          orderCode: '${widget.order['ma_van_don'] ?? ''}',
        ),
      ),
    );
  }

  Future<void> _callPhone(String phone) async {
    final normalized = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (normalized.isEmpty) {
      _showError('Người nhận chưa có số điện thoại liên hệ.');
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

  Future<void> _openGoogleMaps() async {
    final destination = _toReceiver && !_returning ? _delivery : _pickup;
    if (destination == null) {
      _showError('Chưa có tọa độ điểm đến để mở Google Maps.');
      return;
    }
    final navigationUri = Uri.parse(
      'google.navigation:q=${destination.latitude},${destination.longitude}'
      '&mode=d',
    );
    if (!kIsWeb &&
        await launchUrl(navigationUri, mode: LaunchMode.externalApplication)) {
      return;
    }
    final mapsUri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&destination=${destination.latitude},${destination.longitude}'
      '&travelmode=driving',
    );
    final opened = await launchUrl(
      mapsUri,
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      _showError('Không thể mở Google Maps trên thiết bị này.');
    }
  }

  @override
  void dispose() {
    _trackingSync.dispose();
    _simulationTimer?.cancel();
    _positionSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shipper = _shipper;
    final pickup = _pickup;
    final delivery = _delivery;
    final stageColor = _returning
        ? AppColors.warning
        : _toReceiver
        ? AppColors.primary
        : const Color(0xFF1976D2);
    final stageBadgeLabel = _returning
        ? 'Đang hoàn hàng'
        : _toReceiver
        ? 'Đang giao hàng'
        : 'Đang lấy hàng';

    if (pickup == null || delivery == null) {
      return Scaffold(
        backgroundColor: colors.surfaceContainerLowest,
        appBar: AppBar(
          title: Text('${widget.order['ma_van_don'] ?? 'Đơn hàng'}'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _error == null
                ? const DotsLoadingIndicator()
                : ShipperConstrained(
                    child: ShipperEmptyStateCard(
                      icon: Icons.location_off_outlined,
                      title: 'Không xác định được tọa độ đơn',
                      message: _error!,
                      accentColor: AppColors.error,
                    ),
                  ),
          ),
        ),
      );
    }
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
                      color: _returning
                          ? const Color(0xFFFDE68A)
                          : ShipperUi.jadeBright,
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
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: shipper ?? pickup,
              initialZoom: 15,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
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
                  if (shipper != null)
                    _marker(
                      shipper,
                      Icons.delivery_dining_rounded,
                      ShipperUi.jadePrimary,
                    ),
                  _marker(pickup, Icons.inventory_2_rounded, AppColors.warning),
                  _marker(delivery, Icons.flag_rounded, AppColors.error),
                ],
              ),
            ],
          ),
          if (_loadingRoute)
            const Positioned.fill(child: Center(child: DotsLoadingIndicator())),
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
                        child: Icon(_turnIcon, color: Colors.white, size: 30),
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
                        color: Theme.of(context).brightness == Brightness.dark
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
                        child: Center(child: GoogleMapsLauncherIcon(size: 22)),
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
                child: _deliveryCard(stageColor),
              ),
            ),
          ),
        ],
      ),
    );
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

  Widget _deliveryCard(Color stageColor) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final border = isDark ? const Color(0xFF1F3834) : ShipperUi.jadeBorder;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final tintSoft = isDark ? const Color(0xFF172926) : const Color(0xFFF2FAFA);
    final tintBg = isDark
        ? ShipperUi.jadePrimary.withValues(alpha: 0.2)
        : ShipperUi.jadeTint;
    final subtleBg = isDark ? const Color(0xFF172926) : ShipperUi.surfaceSubtle;
    final accentText = isDark ? ShipperUi.jadeBright : ShipperUi.jadeDeep;
    final primaryAccent = _returning
        ? AppColors.warning
        : ShipperUi.jadePrimary;
    final cod = (widget.order['cod'] as num?)?.toDouble() ?? 0;
    final rawAddress =
        (_toReceiver
                ? '${widget.order['nguoi_nhan_dia_chi'] ?? ''}'
                : '${widget.order['nguoi_gui_dia_chi'] ?? ''}')
            .trim();
    final showAddress =
        rawAddress.isNotEmpty &&
        !rawAddress.toLowerCase().startsWith('vị trí hiện tại');
    final contactName = _toReceiver
        ? '${widget.order['nguoi_nhan_ten'] ?? 'Người nhận'}'
        : '${widget.order['nguoi_gui_ten'] ?? 'Người gửi'}';
    final contactPhone = _toReceiver
        ? '${widget.order['nguoi_nhan_sdt'] ?? ''}'
        : '${widget.order['nguoi_gui_sdt'] ?? ''}';
    final stageTitle = _toReceiver
        ? 'Đang giao tới người nhận'
        : _returning
        ? 'Đang hoàn hàng về người gửi'
        : 'Đang đến lấy hàng';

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
                        color: _returning
                            ? AppColors.warning.withValues(alpha: 0.15)
                            : tintBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _returning
                              ? AppColors.warning.withValues(alpha: 0.3)
                              : border,
                        ),
                      ),
                      child: Icon(
                        _returning
                            ? Icons.keyboard_return_rounded
                            : _toReceiver
                            ? Icons.local_shipping_rounded
                            : Icons.inventory_2_rounded,
                        color: _returning ? AppColors.warning : accentText,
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
                                color: _returning
                                    ? AppColors.warning
                                    : accentText,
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
                _StageStepBar(toReceiver: _toReceiver, returning: _returning),
                if (showAddress) ...[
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
                          rawAddress,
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
                if (!_detailsExpanded &&
                    _toReceiver &&
                    !_returning &&
                    cod > 0) ...[
                  const SizedBox(height: 8),
                  ShipperStatusPill(
                    label: 'THU COD: ${_money(cod)}',
                    color: AppColors.warning,
                    icon: Icons.payments_outlined,
                  ),
                ],
                if (((widget.order['tien_giam_voucher'] as num?)?.round() ??
                        0) >
                    0) ...[
                  const SizedBox(height: 8),
                  Builder(
                    builder: (_) {
                      final discount =
                          (widget.order['tien_giam_voucher'] as num?)
                              ?.round() ??
                          0;
                      final finalFee =
                          (widget.order['phi_van_chuyen'] as num?)?.round() ??
                          0;
                      final originalFee = finalFee + discount;
                      final code = '${widget.order['ma_voucher'] ?? 'VOUCHER'}';
                      final isWallet =
                          '${widget.order['phuong_thuc_thanh_toan'] ?? ''}'
                              .toUpperCase() ==
                          'VI';
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF059669,
                          ).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(
                              0xFF059669,
                            ).withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.confirmation_number_rounded,
                              color: Color(0xFF059669),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Voucher $code giảm ${_money(discount)} (Sàn trợ giá).\n'
                                '${isWallet ? 'Khách đã trả qua Ví.' : 'Thu phí khách: ${_money(finalFee)} (gốc ${_money(originalFee)}).'} '
                                'Bạn vẫn nhận đủ thu nhập theo phí gốc!',
                                style: const TextStyle(
                                  color: Color(0xFF065F46),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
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
                                contactName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              InkWell(
                                onTap: contactPhone.isEmpty
                                    ? null
                                    : () => _callPhone(contactPhone),
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    contactPhone.isEmpty
                                        ? 'Chưa có số điện thoại'
                                        : contactPhone,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      color: contactPhone.isEmpty
                                          ? colors.onSurfaceVariant
                                          : accentText,
                                      fontWeight: contactPhone.isEmpty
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
                        IconButton.filled(
                          tooltip: _toReceiver
                              ? 'Gọi số điện thoại người nhận'
                              : 'Gọi người đặt qua ứng dụng',
                          onPressed: _toReceiver && contactPhone.isEmpty
                              ? null
                              : _toReceiver
                              ? () => _callPhone(contactPhone)
                              : () => _startInAppCall(contactName),
                          style: IconButton.styleFrom(
                            backgroundColor: ShipperUi.jadePrimary,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.call_rounded, size: 19),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      _historySyncError ??
                          (_historySaved
                              ? 'Đã gửi điểm hành trình lên máy chủ. Điểm giả lập được ghi riêng.'
                              : 'Chưa xác nhận lưu hành trình. Điểm giả lập được ghi riêng.'),
                      style: TextStyle(
                        fontSize: 11,
                        color: _historySyncError == null
                            ? null
                            : Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                  if (_historySyncError != null)
                    TextButton.icon(
                      onPressed: _lastTrackingSample == null
                          ? null
                          : () => _trackingSync.submit(_lastTrackingSample!),
                      icon: const Icon(Icons.sync),
                      label: const Text('Thử lưu lại hành trình'),
                    ),
                  if (_toReceiver && !_returning && cod > 0) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.payments_outlined,
                            color: AppColors.warning,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Tiền COD cần thu',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            _money(cod),
                            style: const TextStyle(
                              color: AppColors.warning,
                              fontWeight: FontWeight.w800,
                              fontSize: 16.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_error != null &&
                      !_error!.toLowerCase().contains('vị trí hiện tại')) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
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
                          onPressed: _loadingRoute ? null : _toggleSimulation,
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
                            _simulating
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _simulating ? 'Dừng giả lập' : 'Giả lập đi',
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
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _loadingRoute || _updatingStatus
                          ? null
                          : _returning
                          ? _completeReturn
                          : _toReceiver
                          ? _completeDelivery
                          : _switchToDelivery,
                      style: FilledButton.styleFrom(
                        backgroundColor: _canCaptureCurrentTarget
                            ? primaryAccent
                            : primaryAccent.withValues(alpha: 0.48),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: Icon(
                        !_canCaptureCurrentTarget
                            ? Icons.lock_outline_rounded
                            : _returning
                            ? Icons.keyboard_return_rounded
                            : _toReceiver
                            ? Icons.check_circle_rounded
                            : Icons.inventory_2_rounded,
                        size: 19,
                      ),
                      label: Text(
                        _updatingStatus
                            ? 'Đang xử lý ảnh...'
                            : _returning
                            ? (_canCaptureCurrentTarget
                                  ? 'Xác nhận đã trả người gửi'
                                  : 'Hoàn hàng (cần ≤ 500m)')
                            : _toReceiver
                            ? (_canCaptureCurrentTarget
                                  ? 'Đã giao hàng'
                                  : 'Đã giao hàng (cần ≤ 500m)')
                            : (_canCaptureCurrentTarget
                                  ? 'Đã lấy hàng'
                                  : 'Đã lấy hàng (cần ≤ 500m)'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ),
                  if (_toReceiver && !_returning) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: _loadingRoute || _updatingStatus
                            ? null
                            : _reportDeliveryFailure,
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
                          'Không giao được hàng',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (!_toReceiver && !_returning) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: _loadingRoute || _updatingStatus
                            ? null
                            : _reportPickupFailure,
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
                          'Không nhận được hàng',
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

class _StageStepBar extends StatelessWidget {
  const _StageStepBar({required this.toReceiver, required this.returning});

  final bool toReceiver;
  final bool returning;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pickupDone = toReceiver || returning;

    return Row(
      children: [
        _stepItem(
          label: 'Lấy hàng',
          active: !pickupDone,
          done: pickupDone,
          colors: colors,
        ),
        Expanded(
          child: Container(
            height: 2,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: pickupDone
                  ? AppColors.primary
                  : colors.outlineVariant.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
        _stepItem(
          label: returning ? 'Hoàn hàng' : 'Giao hàng',
          active: pickupDone,
          done: false,
          colors: colors,
          accentColor: returning ? AppColors.warning : AppColors.primary,
        ),
      ],
    );
  }

  Widget _stepItem({
    required String label,
    required bool active,
    required bool done,
    required ColorScheme colors,
    Color accentColor = AppColors.primary,
  }) {
    final color = done || active ? accentColor : colors.onSurfaceVariant;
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
