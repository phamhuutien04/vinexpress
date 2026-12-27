import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../services/shipper_service.dart';
import '../../services/system_notification_service.dart';
import 'delivery_navigation_screen.dart';
import 'widgets/shipper_design.dart';

class NearbyOrdersScreen extends StatefulWidget {
  const NearbyOrdersScreen({
    super.key,
    this.embedded = false,
    this.externalReceivingOrders,
    this.updatingExternalStatus = false,
    this.onToggleReceivingStatus,
  });

  final bool embedded;
  final bool? externalReceivingOrders;
  final bool updatingExternalStatus;
  final ValueChanged<bool>? onToggleReceivingStatus;

  @override
  State<NearbyOrdersScreen> createState() => _NearbyOrdersScreenState();
}

class _NearbyOrdersScreenState extends State<NearbyOrdersScreen> {
  final _service = ShipperService();
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _activeOrders = [];
  bool _loading = false;
  bool _locationReady = false;
  bool? _receivingOrders;
  bool _updatingStatus = false;
  String? _statusError;
  String? _locationError;
  Timer? _offerTimer;
  bool _refreshingExpiredOffer = false;
  int _offerTicks = 0;
  double _todayIncome = 0;
  int _todayCompleted = 0;
  double? _avgRating;
  bool _offersSeeded = false;

  void _notifyNewNearbyOffers(
    List<Map<String, dynamic>> nearby, {
    bool isInitialSeed = false,
  }) {
    final seedOnly = isInitialSeed || !_offersSeeded;
    _offersSeeded = true;
    for (final order in nearby) {
      final id = order['id'];
      if (id == null) continue;
      final key = 'shipper_nearby_offer_$id';
      if (seedOnly) {
        SystemNotificationService.instance.seedDeliveredKey(key);
        continue;
      }
      final code = '${order['ma_van_don'] ?? '#$id'}';
      final km = (order['khoang_cach_km'] as num?)?.toDouble();
      final fee = (order['phi_van_chuyen'] as num?)?.round() ?? 0;
      final address = '${order['nguoi_gui_dia_chi'] ?? ''}'.trim();
      final summary = [
        if (km != null) '${km.toStringAsFixed(1)} km',
        if (fee > 0) 'Cước ${SystemNotificationService.formatMoney(fee)}',
        if (address.isNotEmpty) address,
      ].join(' • ');
      unawaited(
        SystemNotificationService.instance.showOnce(
          eventKey: key,
          title: 'Đơn giao gần mới $code',
          body: summary.isEmpty
              ? 'Có đơn hàng chặng ngắn mới quanh khu vực của bạn. Nhấn để nhận ngay!'
              : summary,
          subText: 'Shipper chặng ngắn',
        ),
      );
    }
  }

  bool? get _effectiveReceiving =>
      widget.externalReceivingOrders ?? _receivingOrders;

  bool get _isUpdatingAvailability =>
      widget.updatingExternalStatus || _updatingStatus;

  @override
  void initState() {
    super.initState();
    _receivingOrders = widget.externalReceivingOrders;
    _offerTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _activeOrders.isNotEmpty || _effectiveReceiving != true) {
        return;
      }
      _offerTicks++;
      final expiredIds = _orders
          .where((order) {
            final expiresAt = DateTime.tryParse(
              '${order['loi_moi_het_han_luc'] ?? ''}',
            )?.toLocal();
            return expiresAt != null && !expiresAt.isAfter(DateTime.now());
          })
          .map((order) => order['id'])
          .toSet();

      if (expiredIds.isNotEmpty) {
        setState(
          () =>
              _orders.removeWhere((order) => expiredIds.contains(order['id'])),
        );
        unawaited(_refreshExpiredOffer());
      } else if (_orders.isNotEmpty) {
        setState(() {});
      }

      // Tự động gia hạn vị trí GPS mỗi 60 giây để không bị hết hạn 15 phút trên server.
      if (_locationReady &&
          _effectiveReceiving == true &&
          _offerTicks % 60 == 0) {
        unawaited(
          _service.updateCurrentLocation().then<void>(
            (_) {},
            onError: (_) {},
          ),
        );
      }

      // Tự lấy lời mời mới, không bắt shipper phải nhấn cập nhật vị trí.
      if (_locationReady && _offerTicks % 5 == 0) {
        unawaited(_refreshExpiredOffer());
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadActiveOrders();
      unawaited(_loadDailyStats());
      if (widget.externalReceivingOrders == null) {
        _loadReceivingStatus();
      }
    });
  }

  @override
  void didUpdateWidget(covariant NearbyOrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.externalReceivingOrders != oldWidget.externalReceivingOrders) {
      final enabled = widget.externalReceivingOrders;
      _receivingOrders = enabled;
      if (enabled == false) {
        _orders = [];
      } else if (enabled == true) {
        if (_locationReady) {
          unawaited(_refreshOrdersFromSavedLocation());
        } else {
          unawaited(_updateLocationAndLoad());
        }
      }
    }
  }

  @override
  void dispose() {
    _offerTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshExpiredOffer() async {
    if (_refreshingExpiredOffer) return;
    _refreshingExpiredOffer = true;
    try {
      await _refreshOrdersFromSavedLocation();
    } finally {
      _refreshingExpiredOffer = false;
    }
  }

  Future<void> _loadDailyStats() async {
    try {
      final history = await _service.getDeliveredOrderHistory();
      final now = DateTime.now();
      double todayIncome = 0;
      int todayCount = 0;
      double ratingSum = 0;
      int ratingCount = 0;

      for (final item in history) {
        final deliveredAt = DateTime.tryParse(
          '${item['ngay_giao_hang'] ?? ''}',
        )?.toLocal();
        if (deliveredAt != null &&
            deliveredAt.year == now.year &&
            deliveredAt.month == now.month &&
            deliveredAt.day == now.day) {
          todayCount++;
          todayIncome += (item['tien_shipper'] as num?)?.toDouble() ?? 0;
        }
        final rating = (item['diem_danh_gia'] as num?)?.toDouble();
        if (rating != null && rating > 0) {
          ratingSum += rating;
          ratingCount++;
        }
      }

      if (!mounted) return;
      setState(() {
        _todayIncome = todayIncome;
        _todayCompleted = todayCount;
        _avgRating = ratingCount > 0 ? ratingSum / ratingCount : null;
      });
    } catch (_) {
      // Giữ nguyên số liệu mặc định nếu chưa tải được lịch sử.
    }
  }

  Future<void> _loadActiveOrders() async {
    try {
      final orders = await _service.getActiveOrders();
      if (mounted) {
        setState(() {
          _activeOrders = orders;
          if (orders.isNotEmpty) _orders = [];
        });
      }
    } on ShipperServiceException catch (error) {
      if (mounted) _showError(error.message);
    } on TimeoutException {
      // Tác vụ nền tự thử lại ở lần làm mới tiếp theo, không để lỗi tràn ra UI.
    }
  }

  Future<void> _loadReceivingStatus() async {
    try {
      final enabled = await _service.getReceivingStatus();
      if (!mounted) return;
      setState(() {
        _receivingOrders = enabled;
        _statusError = null;
        if (!enabled) _orders = [];
      });
      // Không tự hỏi quyền GPS ngay khi vừa mở trang. Chrome/Edge/Firefox có
      // thể chặn yêu cầu không xuất phát từ thao tác người dùng. Shipper sẽ
      // bấm nút vị trí ở thẻ trạng thái để trình duyệt hiển thị hộp Cho phép.
      if (enabled && _locationReady) {
        unawaited(_refreshOrdersFromSavedLocation());
      }
    } on ShipperServiceException catch (error) {
      if (mounted) setState(() => _statusError = error.message);
    }
  }

  Future<void> _handleToggleReceiving(bool enabled) async {
    if (widget.onToggleReceivingStatus != null) {
      widget.onToggleReceivingStatus!(enabled);
      return;
    }
    await _setReceivingStatus(enabled);
  }

  Future<void> _setReceivingStatus(bool enabled) async {
    setState(() => _updatingStatus = true);
    try {
      await _service.setReceivingStatus(enabled);
      if (!mounted) return;
      setState(() {
        _receivingOrders = enabled;
        if (!enabled) _orders = [];
      });
      if (enabled) unawaited(_updateLocationAndLoad());
    } on ShipperServiceException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _refreshOrdersFromSavedLocation() async {
    try {
      final receiving = _effectiveReceiving == true;
      final results = await Future.wait([
        _service.getActiveOrders(),
        if (receiving)
          _service.getNearbyOrders()
        else
          Future.value(<Map<String, dynamic>>[]),
      ]).timeout(const Duration(seconds: 15));
      final active = results[0];
      final nearby = active.isEmpty ? results[1] : <Map<String, dynamic>>[];
      if (!mounted) return;
      if (_effectiveReceiving == true && nearby.isNotEmpty) {
        _notifyNewNearbyOffers(nearby);
      }
      setState(() {
        _activeOrders = active;
        _orders = _effectiveReceiving == true ? nearby : [];
      });
    } on ShipperServiceException catch (error) {
      if (!mounted) return;
      if (error.message.toLowerCase().contains('cập nhật vị trí')) {
        // Vị trí lưu trên server đã quá 15 phút -> tự động cập nhật lại GPS ngầm
        // thay vì spam SnackBar mỗi 5 giây.
        try {
          await _service.updateCurrentLocation().timeout(
            const Duration(seconds: 12),
          );
          if (!mounted) return;
          final refreshed = await _service.getNearbyOrders();
          if (!mounted) return;
          setState(() {
            _locationReady = true;
            _locationError = null;
            _orders = _effectiveReceiving == true ? refreshed : [];
          });
        } catch (_) {
          if (mounted) {
            setState(() {
              _locationReady = false;
            });
          }
        }
        return;
      }
      _showError(error.message);
    } on TimeoutException {
      // Quét nền quá thời gian thì bỏ qua, đợi chu kỳ tiếp theo.
    }
  }

  Future<void> _updateLocationAndLoad() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      // Lớp bảo vệ ở UI: kể cả khi API định vị của trình duyệt không phản hồi,
      // màn hình vẫn phải tự mở lại nút cập nhật thay vì quay vô hạn.
      await _service.updateCurrentLocation().timeout(
        const Duration(seconds: 20),
      );
      final receiving = _effectiveReceiving == true;
      final results = await Future.wait([
        _service.getActiveOrders(),
        if (receiving)
          _service.getNearbyOrders()
        else
          Future.value(<Map<String, dynamic>>[]),
      ]).timeout(const Duration(seconds: 15));
      final active = results[0];
      final nearby = active.isEmpty ? results[1] : <Map<String, dynamic>>[];
      if (!mounted) return;
      if (_effectiveReceiving == true) {
        _notifyNewNearbyOffers(nearby, isInitialSeed: !_offersSeeded);
      }
      setState(() {
        _locationReady = true;
        _locationError = null;
        _activeOrders = active;
        _orders = _effectiveReceiving == true ? nearby : [];
      });
      unawaited(_loadDailyStats());
    } on ShipperServiceException catch (error) {
      if (mounted) {
        setState(() => _locationError = error.message);
      }
    } on TimeoutException {
      if (mounted) {
        setState(
          () => _locationError =
              'Kết nối đang chậm. Nút cập nhật vị trí đã sẵn sàng để thử lại.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _locationError =
              'Chưa thể cập nhật vị trí lúc này. Bạn có thể bấm thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _accept(Map<String, dynamic> order) async {
    if (_effectiveReceiving != true) return;
    setState(() => _loading = true);
    try {
      await _service.updateCurrentLocation();
      await _service.acceptOrder(order['id'] as int);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          content: Text('Đã nhận đơn ${order['ma_van_don']}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      setState(() => _loading = false);
      final completed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => DeliveryNavigationScreen(order: order),
        ),
      );
      if (!mounted) return;
      if (completed == true) {
        setState(() {
          _orders.removeWhere((item) => item['id'] == order['id']);
          _activeOrders.removeWhere((item) => item['id'] == order['id']);
        });
      }
      unawaited(_refreshOrdersFromSavedLocation());
      unawaited(_loadDailyStats());
    } on ShipperServiceException catch (error) {
      if (!mounted) return;
      final expired =
          error.message.contains('hết 30 giây') ||
          error.message.contains('không còn khả dụng');
      if (expired) {
        setState(
          () => _orders.removeWhere((item) => item['id'] == order['id']),
        );
        unawaited(_refreshExpiredOffer());
      } else {
        _showError(error.message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reject(Map<String, dynamic> order) async {
    setState(() => _loading = true);
    try {
      await _service.rejectOrder(order['id'] as int);
      if (!mounted) return;
      setState(() => _orders.removeWhere((item) => item['id'] == order['id']));
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          content: Text(
            'Đã bỏ qua đơn (+1 điểm vi phạm). Đủ 10 điểm tài khoản sẽ tự động tạm khóa.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ShipperServiceException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(String message) {
    final colors = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      AppSnackBar(
        content: Text(message),
        backgroundColor: colors.inverseSurface,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _resume(Map<String, dynamic> order) async {
    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => DeliveryNavigationScreen(order: order)),
    );
    if (!mounted) return;
    if (completed == true) {
      setState(() {
        _activeOrders.removeWhere((item) => item['id'] == order['id']);
      });
    }
    unawaited(_refreshOrdersFromSavedLocation());
    unawaited(_loadDailyStats());
  }

  @override
  Widget build(BuildContext context) {
    final content = LayoutBuilder(
      builder: (context, constraints) => RefreshIndicator(
        color: AppColors.primary,
        backgroundColor: Theme.of(context).colorScheme.surface,
        onRefresh: _updateLocationAndLoad,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: ShipperUi.pagePadding(constraints.maxWidth, bottom: 28),
          children: [
            ShipperConstrained(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _buildContent(context),
              ),
            ),
          ],
        ),
      ),
    );
    if (widget.embedded) return content;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Text(
          'Đơn gần bạn',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: content,
    );
  }

  List<Widget> _buildContent(BuildContext context) {
    final receiving = _effectiveReceiving == true;

    return [
      _StatusCommandCard(
        receivingOrders: _effectiveReceiving,
        updatingStatus: _isUpdatingAvailability,
        statusError: _statusError,
        locationReady: _locationReady,
        locationError: _locationError,
        loadingLocation: _loading,
        activeCount: _activeOrders.length,
        nearbyCount: _orders.length,
        todayIncome: _todayIncome,
        todayCompleted: _todayCompleted,
        avgRating: _avgRating,
        onToggleReceiving: _handleToggleReceiving,
        onRetryStatus: _loadReceivingStatus,
        onRefreshLocation: _updateLocationAndLoad,
      ),
      const SizedBox(height: 24),

      if (_activeOrders.isNotEmpty) ...[
        ShipperSectionHeader(
          title: 'Đơn đang thực hiện',
          subtitle: 'Hoàn tất chuyến hiện tại để tiếp tục nhận đơn mới',
          countLabel: '${_activeOrders.length} đơn',
        ),
        const SizedBox(height: 12),
        ..._activeOrders.map(
          (order) =>
              _ActiveOrderCard(order: order, onResume: () => _resume(order)),
        ),
        const SizedBox(height: 22),
      ],

      ShipperSectionHeader(
        title: 'Đơn quanh khu vực',
        subtitle: _activeOrders.isNotEmpty
            ? 'Tự động mở khóa ngay sau khi bạn hoàn thành đơn đang giao'
            : 'Lời mời tự động cập nhật trong bán kính 10 km',
        countLabel: _activeOrders.isNotEmpty ? null : '${_orders.length} đơn',
        trailing: _activeOrders.isNotEmpty
            ? const ShipperStatusPill(
                label: 'Đang khóa',
                color: AppColors.warning,
                icon: Icons.lock_outline_rounded,
              )
            : null,
      ),
      const SizedBox(height: 12),

      if (_activeOrders.isNotEmpty)
        const ShipperEmptyStateCard(
          icon: Icons.lock_clock_outlined,
          accentColor: AppColors.warning,
          title: 'Đang bận giao hàng',
          message:
              'Hoàn thành đơn hàng hiện tại để hệ thống tự động gửi lời mời đơn mới cho bạn.',
        )
      else if (_effectiveReceiving == false)
        ShipperEmptyStateCard(
          icon: Icons.power_settings_new_rounded,
          accentColor: Theme.of(context).colorScheme.onSurfaceVariant,
          title: 'Bạn đang tạm nghỉ',
          message:
              'Bật trạng thái hoạt động để bắt đầu nhận các chuyến giao chặng ngắn gần bạn.',
          actionLabel: 'Bật nhận đơn ngay',
          actionIcon: Icons.bolt_rounded,
          onAction: _isUpdatingAvailability
              ? null
              : () => _handleToggleReceiving(true),
        )
      else if (_loading)
        const ShipperEmptyStateCard(
          icon: Icons.radar_rounded,
          accentColor: AppColors.primary,
          title: 'Đang quét vị trí & đơn hàng',
          message:
              'Ứng dụng đang cập nhật tọa độ GPS của bạn. Vui lòng giữ nguyên màn hình trong giây lát.',
        )
      else if (!_locationReady)
        ShipperEmptyStateCard(
          icon: Icons.my_location_rounded,
          accentColor: AppColors.info,
          title: 'Cần bật định vị GPS',
          message:
              'Chia sẻ vị trí hiện tại để VinExpress tìm các đơn lấy hàng gần bạn nhất.',
          actionLabel: 'Cập nhật vị trí ngay',
          actionIcon: Icons.gps_fixed_rounded,
          onAction: _updateLocationAndLoad,
        )
      else if (_orders.isEmpty)
        ShipperEmptyStateCard(
          icon: Icons.explore_outlined,
          accentColor: receiving ? AppColors.primary : AppColors.textSecondary,
          title: 'Chưa có đơn hàng mới',
          message:
              'Hệ thống vẫn đang tự động lắng nghe đơn quanh bán kính 10 km của bạn.',
          actionLabel: 'Quét lại ngay',
          actionIcon: Icons.sync_rounded,
          onAction: _updateLocationAndLoad,
        )
      else
        ..._orders.map(
          (order) => _NearbyOrderCard(
            order: order,
            busy: _loading,
            onAccept: () => _accept(order),
            onReject: () => _reject(order),
          ),
        ),
    ];
  }
}

class _StatusCommandCard extends StatelessWidget {
  const _StatusCommandCard({
    required this.receivingOrders,
    required this.updatingStatus,
    required this.statusError,
    required this.locationReady,
    required this.locationError,
    required this.loadingLocation,
    required this.activeCount,
    required this.nearbyCount,
    required this.todayIncome,
    required this.todayCompleted,
    required this.avgRating,
    required this.onToggleReceiving,
    required this.onRetryStatus,
    required this.onRefreshLocation,
  });

  final bool? receivingOrders;
  final bool updatingStatus;
  final String? statusError;
  final bool locationReady;
  final String? locationError;
  final bool loadingLocation;
  final int activeCount;
  final int nearbyCount;
  final double todayIncome;
  final int todayCompleted;
  final double? avgRating;
  final ValueChanged<bool> onToggleReceiving;
  final VoidCallback onRetryStatus;
  final VoidCallback onRefreshLocation;

  @override
  Widget build(BuildContext context) {
    final receiving = receivingOrders == true;

    return ShipperHeroBackdrop(
      gradient: receiving ? ShipperUi.heroGradient : ShipperUi.offlineGradient,
      shadowColor: receiving ? AppColors.primary : const Color(0xFF37474F),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: receiving
                        ? ShipperUi.jadeDeep.withValues(alpha: 0.9)
                        : Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (updatingStatus)
                        const SizedBox.square(
                          dimension: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: Colors.white,
                          ),
                        )
                      else
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: receiving
                                ? ShipperUi.jadeBright
                                : Colors.white60,
                            shape: BoxShape.circle,
                          ),
                        ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          receivingOrders == null
                              ? 'ĐANG ĐỒNG BỘ'
                              : receiving
                              ? 'TRỰC TUYẾN • CHẶNG NGẮN'
                              : 'TẠM NGỪNG NHẬN ĐƠN',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Transform.scale(
                scale: 1.02,
                child: Switch.adaptive(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  value: receiving,
                  activeThumbColor: Colors.white,
                  activeTrackColor: ShipperUi.jadeBright,
                  inactiveThumbColor: Colors.white70,
                  inactiveTrackColor: Colors.white24,
                  onChanged: receivingOrders == null || updatingStatus
                      ? null
                      : onToggleReceiving,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            receivingOrders == null
                ? 'Đang tải trạng thái...'
                : receiving
                ? 'Sẵn sàng nhận chuyến'
                : 'Đang tạm nghỉ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            receiving
                ? activeCount > 0
                      ? 'Bạn đang thực hiện $activeCount chuyến giao'
                      : nearbyCount > 0
                      ? 'Có $nearbyCount lời mời đơn hàng quanh bạn'
                      : 'Đơn gần bạn sẽ hiển thị ngay khi có yêu cầu'
                : 'Bật công tắc bên trên để nhận đơn mới',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.84),
              fontSize: 13,
              height: 1.35,
            ),
          ),

            if (statusError != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onRetryStatus,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: AppColors.error.withValues(alpha: 0.25),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Thử lại trạng thái'),
                ),
              ),
            ],

            const SizedBox(height: 14),

            // Dải chỉ số hôm nay
            Row(
              children: [
                Expanded(
                  child: _HeroMetricTile(
                    label: 'Hôm nay',
                    value: ShipperUi.formatMoney(todayIncome),
                    receiving: receiving,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HeroMetricTile(
                    label: 'Hoàn tất',
                    value: '$todayCompleted chuyến',
                    receiving: receiving,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HeroMetricTile(
                    label: 'Đánh giá',
                    value: avgRating != null
                        ? '${avgRating!.toStringAsFixed(1)} ★'
                        : '-- ★',
                    receiving: receiving,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Thanh định vị GPS
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              decoration: BoxDecoration(
                color: receiving
                    ? ShipperUi.jadeDeep.withValues(alpha: 0.85)
                    : Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.20),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: receiving
                          ? ShipperUi.jadePrimary.withValues(alpha: 0.82)
                          : Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Icon(
                      locationReady
                          ? Icons.my_location_rounded
                          : Icons.location_searching_rounded,
                      color: receiving ? ShipperUi.jadeBright : Colors.white,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          locationReady
                              ? 'GPS đã sẵn sàng'
                              : 'Chưa cập nhật vị trí GPS',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          locationReady
                              ? 'Đang quét đơn trong bán kính 10 km'
                              : locationError ??
                                    'Bấm cập nhật để tìm đơn quanh bạn',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: loadingLocation ? null : onRefreshLocation,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: receiving
                          ? const Color(0xFF00796B)
                          : const Color(0xFF37474F),
                      disabledBackgroundColor: Colors.white70,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: loadingLocation
                        ? SizedBox.square(
                            dimension: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: receiving
                                  ? const Color(0xFF00796B)
                                  : const Color(0xFF37474F),
                            ),
                          )
                        : Icon(
                            locationReady
                                ? Icons.sync_rounded
                                : Icons.gps_fixed_rounded,
                            size: 17,
                          ),
                    label: Text(
                      locationReady ? 'Làm mới' : 'Bật GPS',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
    );
  }
}

class _ActiveOrderCard extends StatelessWidget {
  const _ActiveOrderCard({required this.order, required this.onResume});

  final Map<String, dynamic> order;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final status = '${order['trang_thai'] ?? ''}';
    final isReturning = status == 'GIAO_HANG_THAT_BAI';
    final pickedUp = status != 'CHO_LAY_HANG' && !isReturning;
    final accent = isReturning ? AppColors.warning : ShipperUi.jadePrimary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cod = (order['cod'] as num?)?.toDouble() ?? 0;
    final pickupAddress = '${order['nguoi_gui_dia_chi'] ?? ''}'.trim();
    final dropoffAddress = '${order['nguoi_nhan_dia_chi'] ?? ''}'.trim();
    final hasRoute = pickupAddress.isNotEmpty || dropoffAddress.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111F1D) : Colors.white,
        borderRadius: BorderRadius.circular(ShipperUi.cardRadius),
        border: Border.all(color: accent.withValues(alpha: 0.42), width: 1.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.26 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ShipperUi.cardRadius),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isReturning
                          ? AppColors.warning.withValues(alpha: 0.14)
                          : (isDark
                                ? ShipperUi.jadePrimary.withValues(alpha: 0.22)
                                : ShipperUi.jadeTint),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF1F3834)
                            : ShipperUi.jadeBorder,
                      ),
                    ),
                    child: Icon(
                      isReturning
                          ? Icons.keyboard_return_rounded
                          : Icons.local_shipping_rounded,
                      color: isReturning
                          ? AppColors.warning
                          : (isDark
                                ? ShipperUi.jadeBright
                                : ShipperUi.jadeDeep),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${order['ma_van_don'] ?? ''}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ShipperStatusPill(
                              label: isReturning
                                  ? 'Đang hoàn hàng'
                                  : pickedUp
                                  ? 'Đang giao người nhận'
                                  : 'Đang đến lấy hàng',
                              color: accent,
                              showDot: true,
                            ),
                            if (cod > 0)
                              ShipperStatusPill(
                                label: 'COD ${ShipperUi.formatMoney(cod)}',
                                color: AppColors.warning,
                                icon: Icons.payments_outlined,
                              ),
                            if (((order['tien_giam_voucher'] as num?) ?? 0) > 0)
                              ShipperStatusPill(
                                label:
                                    'Voucher ${order['ma_voucher'] ?? ''} -${ShipperUi.formatMoney(order['tien_giam_voucher'])} (Thu khách ${ShipperUi.formatMoney(order['phi_van_chuyen'])})',
                                color: const Color(0xFF059669),
                                icon: Icons.confirmation_number_outlined,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Thu nhập',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ShipperUi.formatMoney(order['tien_shipper_du_kien']),
                        style: TextStyle(
                          color: isReturning
                              ? AppColors.warning
                              : (isDark
                                    ? ShipperUi.jadeBright
                                    : ShipperUi.jadeDeep),
                          fontWeight: FontWeight.w800,
                          fontSize: 16.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _ActiveOrderProgressBar(
                pickedUp: pickedUp,
                isReturning: isReturning,
              ),
              if (hasRoute) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF172926)
                        : ShipperUi.surfaceSubtle,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF1F3834)
                          : ShipperUi.jadeBorder,
                    ),
                  ),
                  child: ShipperRouteTimeline(
                    compact: true,
                    pickupTitle: '${order['nguoi_gui_ten'] ?? 'Điểm lấy hàng'}',
                    pickupAddress: pickupAddress.isEmpty
                        ? 'Đang cập nhật địa chỉ lấy hàng'
                        : pickupAddress,
                    dropoffTitle: '${order['nguoi_nhan_ten'] ?? 'Người nhận'}',
                    dropoffAddress: dropoffAddress.isEmpty
                        ? 'Đang cập nhật địa chỉ giao hàng'
                        : dropoffAddress,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onResume,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.navigation_rounded, size: 19),
                label: Text(
                  isReturning
                      ? 'Tiếp tục hoàn hàng'
                      : 'Tiếp tục giao hàng',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroMetricTile extends StatelessWidget {
  const _HeroMetricTile({
    required this.label,
    required this.value,
    required this.receiving,
  });

  final String label;
  final String value;
  final bool receiving;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: receiving
            ? ShipperUi.jadeDeep.withValues(alpha: 0.85)
            : Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveOrderProgressBar extends StatelessWidget {
  const _ActiveOrderProgressBar({
    required this.pickedUp,
    required this.isReturning,
  });

  final bool pickedUp;
  final bool isReturning;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inactiveBar = isDark ? const Color(0xFF1F3834) : ShipperUi.jadeBorder;
    final activeText = isDark ? ShipperUi.jadeBright : ShipperUi.jadeDeep;
    final mutedText = Theme.of(context).colorScheme.onSurfaceVariant;

    Widget step(String label, Color barColor, Color textColor, bool bold) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 6,
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: textColor,
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        step('Đã nhận', ShipperUi.jadePrimary, activeText, true),
        const SizedBox(width: 6),
        step(
          'Đang lấy hàng',
          pickedUp || isReturning
              ? ShipperUi.jadePrimary
              : ShipperUi.jadeBright,
          activeText,
          true,
        ),
        const SizedBox(width: 6),
        step(
          isReturning ? 'Hoàn hàng' : 'Đang giao',
          isReturning
              ? AppColors.warning
              : pickedUp
              ? ShipperUi.jadeBright
              : inactiveBar,
          isReturning
              ? AppColors.warning
              : pickedUp
              ? activeText
              : mutedText,
          pickedUp || isReturning,
        ),
      ],
    );
  }
}

class _NearbyOrderCard extends StatelessWidget {
  const _NearbyOrderCard({
    required this.order,
    required this.busy,
    required this.onAccept,
    required this.onReject,
  });

  final Map<String, dynamic> order;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final distance = (order['khoang_cach_den_diem_lay_km'] as num).toDouble();
    final expiresAt = DateTime.tryParse(
      '${order['loi_moi_het_han_luc'] ?? ''}',
    )?.toLocal();
    final secondsLeft = expiresAt == null
        ? 0
        : ((expiresAt.difference(DateTime.now()).inMilliseconds + 999) ~/ 1000)
              .clamp(0, 30);

    final progress = (secondsLeft / 30).clamp(0.0, 1.0);
    final isUrgent = secondsLeft <= 10;
    final timerColor = isUrgent ? AppColors.error : AppColors.primary;
    final cod = (order['cod'] as num?)?.toDouble() ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? colors.surfaceContainerLow
            : colors.surface,
        borderRadius: BorderRadius.circular(ShipperUi.cardRadius),
        border: Border.all(
          color: isUrgent
              ? AppColors.error.withValues(alpha: 0.45)
              : colors.outlineVariant.withValues(alpha: 0.7),
          width: isUrgent ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: (isUrgent ? AppColors.error : Colors.black).withValues(
              alpha: isUrgent ? 0.1 : 0.05,
            ),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ShipperUi.cardRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Thanh tiến trình đếm ngược 30 giây
            LinearProgressIndicator(
              value: progress,
              minHeight: 4.5,
              backgroundColor: timerColor.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(timerColor),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header: Mã đơn, khoảng cách và đồng hồ đếm ngược
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              order['ma_van_don'] as String,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 17,
                                    letterSpacing: -0.2,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ShipperStatusPill(
                                  label:
                                      'Cách ${distance.toStringAsFixed(1)} km',
                                  color: AppColors.info,
                                  icon: Icons.directions_bike_rounded,
                                ),
                                ShipperStatusPill(
                                  label: '${secondsLeft}s',
                                  color: timerColor,
                                  icon: Icons.timer_outlined,
                                  filled: isUrgent,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Thu nhập',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              ShipperUi.formatMoney(
                                order['tien_shipper_du_kien'],
                              ),
                              style: const TextStyle(
                                color: AppColors.primary,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Divider(height: 1),
                  ),

                  // Lộ trình lấy -> giao trực quan
                  ShipperRouteTimeline(
                    pickupTitle: '${order['nguoi_gui_ten'] ?? 'Người gửi'}',
                    pickupAddress: '${order['nguoi_gui_dia_chi'] ?? ''}',
                    dropoffTitle: 'Điểm giao hàng',
                    dropoffAddress: '${order['nguoi_nhan_dia_chi'] ?? ''}',
                  ),

                  if (((order['tien_giam_voucher'] as num?) ?? 0) > 0) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF059669).withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF059669).withValues(
                            alpha: 0.28,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.confirmation_number_outlined,
                            color: Color(0xFF059669),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Voucher ${order['ma_voucher'] ?? ''} giảm ${ShipperUi.formatMoney(order['tien_giam_voucher'])} (Sàn trợ giá • Giữ nguyên thu nhập theo phí gốc)',
                              style: const TextStyle(
                                color: Color(0xFF065F46),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (cod > 0) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.38),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.warning.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Icon(
                              Icons.payments_outlined,
                              color: AppColors.warning,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Thu hộ COD từ người nhận',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            ShipperUi.formatMoney(cod),
                            style: const TextStyle(
                              color: AppColors.warning,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Hành động
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: !busy && secondsLeft > 0 ? onReject : null,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                ShipperUi.controlRadius,
                              ),
                            ),
                            side: BorderSide(color: colors.outlineVariant),
                          ),
                          child: Text(
                            'Bỏ qua',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: !busy && secondsLeft > 0 ? onAccept : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                ShipperUi.controlRadius,
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 19,
                          ),
                          label: const Text(
                            'Nhận đơn ngay',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
