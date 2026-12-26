import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../services/customer_auth_service.dart';
import '../../services/warehouse_manager_service.dart';
import '../../widgets/account_settings_card.dart';
import '../../widgets/address_input.dart';
import '../../widgets/dots_loading_indicator.dart';
import '../../widgets/vinexpress_logo.dart';
import '../auth/login_screen.dart';
import '../shared/support_chat_screen.dart';
import 'widgets/warehouse_manager_charts.dart';

class WarehouseManagerHomeScreen extends StatefulWidget {
  const WarehouseManagerHomeScreen({super.key});

  @override
  State<WarehouseManagerHomeScreen> createState() =>
      _WarehouseManagerHomeScreenState();
}

class _WarehouseManagerHomeScreenState
    extends State<WarehouseManagerHomeScreen> {
  final _service = WarehouseManagerService();
  int _tab = 0;
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _overview = {};
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _warehouses = [];
  List<Map<String, dynamic>> _regions = [];
  List<Map<String, dynamic>> _trips = [];
  int? _warehouseId;
  bool _refreshing = false;
  RealtimeChannel? _warehouseChannel;
  Timer? _realtimeDebounce;
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _subscribeWarehouseRealtime();
    _pollingTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refreshWarehouseData(),
    );
  }

  void _subscribeWarehouseRealtime() {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    _warehouseChannel = Supabase.instance.client
        .channel('warehouse-overview-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chuyen_xe',
          callback: (_) => _scheduleRealtimeRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chuyen_xe_chang',
          callback: (_) => _scheduleRealtimeRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chi_tiet_chuyen_xe',
          callback: (_) => _scheduleRealtimeRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'don_hang',
          callback: (_) => _scheduleRealtimeRefresh(),
        )
        .subscribe();
  }

  void _scheduleRealtimeRefresh() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(
      const Duration(milliseconds: 300),
      _refreshWarehouseData,
    );
  }

  Future<void> _refreshWarehouseData() async {
    final warehouseId = _warehouseId;
    if (!mounted || warehouseId == null || _refreshing || _loading) return;
    _refreshing = true;
    try {
      final values = await Future.wait([
        _service.overview(warehouseId),
        _service.orders(warehouseId),
        _service.trips(warehouseId),
      ]);
      if (!mounted || warehouseId != _warehouseId) return;
      setState(() {
        _overview = values[0] as Map<String, dynamic>;
        _orders = values[1] as List<Map<String, dynamic>>;
        _trips = values[2] as List<Map<String, dynamic>>;
        _error = null;
      });
    } on WarehouseManagerException {
      // Giữ dữ liệu hiện tại khi lần đồng bộ nền tạm thời thất bại.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _realtimeDebounce?.cancel();
    _pollingTimer?.cancel();
    final channel = _warehouseChannel;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final warehouses = await _service.managedWarehouses();
      final uniqueWarehouses = <int, Map<String, dynamic>>{};
      for (final warehouse in warehouses) {
        uniqueWarehouses[(warehouse['id'] as num).toInt()] = warehouse;
      }
      final distinctWarehouses = uniqueWarehouses.values.toList();
      if (distinctWarehouses.isEmpty) {
        throw const WarehouseManagerException(
          'Không có kho trong phạm vi quản lý',
        );
      }
      final availableIds = distinctWarehouses
          .map((item) => (item['id'] as num).toInt())
          .toSet();
      final warehouseId =
          _warehouseId != null && availableIds.contains(_warehouseId)
          ? _warehouseId!
          : (distinctWarehouses.first['id'] as num).toInt();
      final values = await Future.wait([
        _service.overview(warehouseId),
        _service.orders(warehouseId),
        _service.employees(warehouseId),
        _service.regions(),
        _service.trips(warehouseId),
      ]);
      if (!mounted) return;
      setState(() {
        _overview = values[0] as Map<String, dynamic>;
        _orders = values[1] as List<Map<String, dynamic>>;
        _employees = values[2] as List<Map<String, dynamic>>;
        _warehouses = distinctWarehouses;
        _regions = values[3] as List<Map<String, dynamic>>;
        _trips = values[4] as List<Map<String, dynamic>>;
        _warehouseId = warehouseId;
      });
    } on WarehouseManagerException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> _overviewForDisplay() {
    final data = Map<String, dynamic>.from(_overview);
    final warehouseId = _warehouseId;
    if (warehouseId == null) return data;

    var arrivedPackages = 0;
    var incomingPackages = 0;
    for (final trip in _trips) {
      if ((trip['kho_den_id'] as num?)?.toInt() != warehouseId) continue;
      final packageCount = (trip['so_kien'] as num?)?.toInt() ?? 0;
      if (trip['trang_thai'] == 'DA_DEN') {
        arrivedPackages += packageCount;
      } else if (trip['trang_thai'] == 'DANG_DI') {
        incomingPackages += packageCount;
      }
    }

    final serverPending = (data['don_cho_xu_ly'] as num?)?.toInt() ?? 0;
    final serverIncoming = (data['dang_van_chuyen'] as num?)?.toInt() ?? 0;
    if (arrivedPackages > serverPending) {
      data['don_cho_xu_ly'] = arrivedPackages;
    }
    if (incomingPackages > serverIncoming) {
      data['dang_van_chuyen'] = incomingPackages;
    }
    return data;
  }

  Future<void> _confirmAndLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất tài khoản'),
        content: const Text(
          'Bạn có chắc muốn đăng xuất khỏi tài khoản quản lý kho?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _logout();
    }
  }

  String get _tabTitle => switch (_tab) {
    0 => 'Tổng quan kho',
    1 => 'Đơn hàng tại kho',
    2 => 'Nhân sự kho',
    3 => 'Chuyến xe & điều phối',
    _ => 'Tài khoản quản lý',
  };

  String get _tabSubtitle => switch (_tab) {
    0 => 'Theo dõi tồn kho, tiến độ xử lý và điều phối nhanh',
    1 => 'Tra cứu vận đơn đang lưu, đi hoặc đến kho phụ trách',
    2 => 'Quản lý tài khoản nhân viên kho, tài xế và giao nhận',
    3 => 'Giám sát các chuyến xe hoạt động và gán xe chạy tuyến',
    _ => 'Thông tin tài khoản quản lý và phạm vi kho phụ trách',
  };

  int get _activeTripsCount => _trips
      .where(
        (t) =>
            t['trang_thai'] != 'DA_HOAN_THANH' && t['trang_thai'] != 'DA_HUY',
      )
      .length;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final displayOverview = _overviewForDisplay();
    final warehouseLevel = (displayOverview['cap_kho'] as num?)?.toInt();
    final profile = CustomerAuthService.currentEmployee ?? const {};
    final managerName =
        '${_overview['quan_ly_ten'] ?? profile['ho_ten'] ?? 'Quản lý kho'}'
            .trim();

    Widget buildBodyContent() {
      if (_loading) return const Center(child: DotsLoadingIndicator());
      if (_error != null) {
        return _ManagerErrorState(message: _error!, onRetry: _load);
      }
      return IndexedStack(
        index: _tab,
        children: [
          _Overview(
            data: displayOverview,
            orders: _orders,
            trips: _trips,
            employees: _employees,
            warehouseId: _warehouseId,
            onRefresh: _load,
            onCreateTrip: _showCreateTrip,
            onCreateEmployee: _showCreateEmployee,
            onCreateLevel2Warehouse: _overview['cap_kho'] == 1
                ? _showCreateLevel2Warehouse
                : null,
            onOpenTab: (tab) => setState(() => _tab = tab),
          ),
          _Orders(
            items: _orders,
            warehouseId: _warehouseId,
            onRefresh: _load,
          ),
          _Employees(
            items: _employees,
            warehouseLevel: warehouseLevel,
            onRefresh: _load,
          ),
          _WarehouseTrips(
            items: _trips,
            warehouseId: _warehouseId,
            onRefresh: _load,
          ),
          _Account(
            data: _overview,
            warehouses: _warehouses,
            selectedWarehouseId: _warehouseId,
            onSelectWarehouse: (id) {
              if (id == _warehouseId) return;
              setState(() => _warehouseId = id);
              _load();
            },
            onRefresh: _load,
            onLogout: _logout,
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 900;
        final wide = constraints.maxWidth >= 1180;

        if (desktop) {
          return Scaffold(
            backgroundColor: colors.surfaceContainerLowest,
            body: Row(
              children: [
                _ManagerDesktopSidebar(
                  width: wide ? 264 : 232,
                  selectedTab: _tab,
                  managerName: managerName,
                  warehouseName: '${displayOverview['ten_kho'] ?? ''}'.trim(),
                  warehouseLevel: warehouseLevel,
                  ordersCount: _orders.length,
                  employeesCount: _employees.length,
                  activeTripsCount: _activeTripsCount,
                  onSelectTab: (value) => setState(() => _tab = value),
                  onLogout: _confirmAndLogout,
                ),
                Expanded(
                  child: Column(
                    children: [
                      _ManagerDesktopTopBar(
                        title: _tabTitle,
                        subtitle: _tabSubtitle,
                        warehouses: _warehouses,
                        selectedWarehouseId: _warehouseId,
                        onSelectWarehouse: (value) {
                          if (value == null || value == _warehouseId) return;
                          setState(() => _warehouseId = value);
                          _load();
                        },
                        primaryAction: _loading || _error != null
                            ? null
                            : switch (_tab) {
                                0 when _overview['cap_kho'] == 1 => (
                                  Icons.add_business_rounded,
                                  'Thêm kho cấp 2',
                                  _showCreateLevel2Warehouse,
                                ),
                                2 => (
                                  Icons.person_add_alt_1_rounded,
                                  'Thêm nhân viên',
                                  _showCreateEmployee,
                                ),
                                3 => (
                                  Icons.add_road_rounded,
                                  'Gán xe tạo chuyến',
                                  _showCreateTrip,
                                ),
                                _ => null,
                              },
                      ),
                      Expanded(child: buildBodyContent()),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(
              _tabTitle,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: const [
              SupportChatButton(),
              SizedBox(width: 6),
            ],
          ),
          body: Column(
            children: [
              if (!_loading && _error == null && _warehouses.length > 1)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(
                      bottom: BorderSide(
                        color: colors.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                  child: _WarehouseSwitcherBar(
                    warehouses: _warehouses,
                    selectedId: _warehouseId,
                    onChanged: (value) {
                      if (value == null || value == _warehouseId) return;
                      setState(() => _warehouseId = value);
                      _load();
                    },
                  ),
                ),
              Expanded(child: buildBodyContent()),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            indicatorColor: AppColors.primary.withValues(alpha: 0.14),
            onDestinationSelected: (value) => setState(() => _tab = value),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard, color: AppColors.primary),
                label: 'Tổng quan',
              ),
              NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2, color: AppColors.primary),
                label: 'Đơn hàng',
              ),
              NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups, color: AppColors.primary),
                label: 'Nhân sự',
              ),
              NavigationDestination(
                icon: Icon(Icons.local_shipping_outlined),
                selectedIcon: Icon(
                  Icons.local_shipping,
                  color: AppColors.primary,
                ),
                label: 'Chuyến xe',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person, color: AppColors.primary),
                label: 'Tài khoản',
              ),
            ],
          ),
          floatingActionButton: _loading || _error != null
              ? null
              : _tab == 2
              ? FloatingActionButton.extended(
                  onPressed: _showCreateEmployee,
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text(
                    'Thêm nhân viên',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                )
              : _tab == 3
              ? FloatingActionButton.extended(
                  onPressed: _showCreateTrip,
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.add_road_rounded),
                  label: const Text(
                    'Gán xe',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                )
              : null,
        );
      },
    );
  }

  Future<void> _showCreateLevel2Warehouse() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateManagedLevel2WarehouseDialog(
        service: _service,
        parentName: '${_overview['ten_kho'] ?? ''}',
        parentProvince: '${_overview['tinh_thanh'] ?? ''}',
      ),
    );
    if (created == true) await _load();
  }

  Future<void> _showCreateEmployee() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateWarehouseEmployeeDialog(
        service: _service,
        warehouses: _warehouses,
        initialWarehouseId: _warehouseId!,
        regions: _regions,
      ),
    );
    if (created == true) await _load();
  }

  Future<void> _showCreateTrip() async {
    final warehouseId = _warehouseId!;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final values = await Future.wait([
        _service.destinationWarehouses(warehouseId),
        _service.vehicles(warehouseId),
      ]);
      if (!mounted) return;
      Navigator.of(context).pop();
      final destinations = values[0];
      final vehicles = values[1];
      final created = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _CreateTripDialog(
          service: _service,
          originWarehouseId: warehouseId,
          warehouses: destinations,
          vehicles: vehicles,
        ),
      );
      if (created == true) await _load();
    } on WarehouseManagerException catch (error) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _logout() async {
    await CustomerAuthService().logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }
}

class _ManagerDesktopSidebar extends StatelessWidget {
  const _ManagerDesktopSidebar({
    required this.width,
    required this.selectedTab,
    required this.managerName,
    required this.warehouseName,
    required this.warehouseLevel,
    required this.ordersCount,
    required this.employeesCount,
    required this.activeTripsCount,
    required this.onSelectTab,
    required this.onLogout,
  });

  final double width;
  final int selectedTab;
  final String managerName;
  final String warehouseName;
  final int? warehouseLevel;
  final int ordersCount;
  final int employeesCount;
  final int activeTripsCount;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onLogout;

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'QL';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = [
      (0, Icons.dashboard_outlined, Icons.dashboard_rounded, 'Tổng quan', null),
      (
        1,
        Icons.inventory_2_outlined,
        Icons.inventory_2_rounded,
        'Đơn hàng',
        ordersCount > 0 ? '$ordersCount' : null,
      ),
      (
        2,
        Icons.groups_outlined,
        Icons.groups_rounded,
        'Nhân sự kho',
        employeesCount > 0 ? '$employeesCount' : null,
      ),
      (
        3,
        Icons.local_shipping_outlined,
        Icons.local_shipping_rounded,
        'Chuyến xe',
        activeTripsCount > 0 ? '$activeTripsCount' : null,
      ),
      (4, Icons.person_outline_rounded, Icons.person_rounded, 'Tài khoản', null),
    ];

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          right: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Brand Header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Row(
                children: [
                  const VinExpressLogo(size: 40, shadow: true),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'VinExpress',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          warehouseLevel == null
                              ? 'Quản lý kho'
                              : 'Quản lý kho cấp $warehouseLevel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            if (warehouseName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary10,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_city_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          warehouseName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                'ĐIỀU HÀNH KHO',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: items.map((entry) {
                  final index = entry.$1;
                  final icon = entry.$2;
                  final selectedIcon = entry.$3;
                  final label = entry.$4;
                  final badge = entry.$5;
                  final selected = selectedTab == index;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: selected ? AppColors.primary10 : Colors.transparent,
                      borderRadius: BorderRadius.circular(13),
                      child: InkWell(
                        onTap: () => onSelectTab(index),
                        borderRadius: BorderRadius.circular(13),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                selected ? selectedIcon : icon,
                                size: 20,
                                color: selected
                                    ? AppColors.primary
                                    : colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: selected
                                        ? AppColors.primary
                                        : colors.onSurface,
                                  ),
                                ),
                              ),
                              if (badge != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? AppColors.primary
                                        : colors.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    badge,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? Colors.white
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            Divider(
              height: 1,
              color: colors.outlineVariant.withValues(alpha: 0.7),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _initials(managerName),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          managerName.isEmpty ? 'Quản lý kho' : managerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Đang trực tuyến',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.success,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đăng xuất',
                    onPressed: onLogout,
                    icon: const Icon(
                      Icons.logout_rounded,
                      color: AppColors.error,
                      size: 20,
                    ),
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

class _ManagerDesktopTopBar extends StatelessWidget {
  const _ManagerDesktopTopBar({
    required this.title,
    required this.subtitle,
    required this.warehouses,
    required this.selectedWarehouseId,
    required this.onSelectWarehouse,
    this.primaryAction,
  });

  final String title;
  final String subtitle;
  final List<Map<String, dynamic>> warehouses;
  final int? selectedWarehouseId;
  final ValueChanged<int?> onSelectWarehouse;
  final (IconData, String, VoidCallback)? primaryAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      height: 74,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (warehouses.length > 1) ...[
            const SizedBox(width: 16),
            SizedBox(
              width: 300,
              child: _WarehouseSwitcherBar(
                warehouses: warehouses,
                selectedId: selectedWarehouseId,
                onChanged: onSelectWarehouse,
              ),
            ),
          ],
          if (primaryAction != null) ...[
            const SizedBox(width: 12),
            SizedBox(
              height: 44,
              child: FilledButton.icon(
                onPressed: primaryAction!.$3,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                icon: Icon(primaryAction!.$1, size: 19),
                label: Text(
                  primaryAction!.$2,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
          const SizedBox(width: 6),
          const SupportChatButton(),
        ],
      ),
    );
  }
}

class _ResponsiveCardGrid extends StatelessWidget {
  const _ResponsiveCardGrid({
    required this.columns,
    required this.children,
    this.equalRowHeights = false,
  });

  final int columns;
  final List<Widget> children;
  final bool equalRowHeights;

  @override
  Widget build(BuildContext context) {
    if (columns <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final rowChildren = <Widget>[];
      for (var c = 0; c < columns; c++) {
        if (c > 0) rowChildren.add(const SizedBox(width: 12));
        final index = i + c;
        rowChildren.add(
          Expanded(
            child: index < children.length
                ? children[index]
                : const SizedBox.shrink(),
          ),
        );
      }
      final row = Row(
        crossAxisAlignment: equalRowHeights
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.start,
        children: rowChildren,
      );
      rows.add(equalRowHeights ? IntrinsicHeight(child: row) : row);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _ManagerErrorState extends StatelessWidget {
  const _ManagerErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  color: AppColors.error,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tải lại'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WarehouseSwitcherBar extends StatelessWidget {
  const _WarehouseSwitcherBar({
    required this.warehouses,
    required this.selectedId,
    required this.onChanged,
  });

  final List<Map<String, dynamic>> warehouses;
  final int? selectedId;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: selectedId,
          isExpanded: true,
          borderRadius: BorderRadius.circular(16),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.primary,
          ),
          items: warehouses.map((warehouse) {
            final id = (warehouse['id'] as num).toInt();
            final selected = id == selectedId;
            return DropdownMenuItem<int>(
              value: id,
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.primary10,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.warehouse_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${warehouse['ten_kho']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primary10
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Cấp ${warehouse['cap_kho']}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? AppColors.primary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.data,
    required this.orders,
    required this.trips,
    required this.employees,
    required this.warehouseId,
    required this.onRefresh,
    required this.onCreateTrip,
    required this.onCreateEmployee,
    required this.onCreateLevel2Warehouse,
    required this.onOpenTab,
  });

  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> trips;
  final List<Map<String, dynamic>> employees;
  final int? warehouseId;
  final Future<void> Function() onRefresh;
  final VoidCallback onCreateTrip;
  final VoidCallback onCreateEmployee;
  final VoidCallback? onCreateLevel2Warehouse;
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warehouseName = '${data['ten_kho'] ?? 'Kho quản lý'}'.trim();
    final warehouseCode = '${data['ma_kho'] ?? ''}'.trim();
    final warehouseLevel = data['cap_kho'];
    final address = '${data['dia_chi'] ?? ''}'.trim();
    final managerName = '${data['quan_ly_ten'] ?? ''}'.trim();

    final activeTrips = trips
        .where(
          (t) =>
              t['trang_thai'] != 'DA_HOAN_THANH' && t['trang_thai'] != 'DA_HUY',
        )
        .toList();

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 820;
          final wide = constraints.maxWidth >= 680;
          final horizontalPadding = desktop ? 28.0 : 16.0;

          final quickActionsPanel = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _CompactSummaryPill(
                      icon: Icons.route_rounded,
                      color: AppColors.info,
                      label: 'Chuyến hoạt động',
                      value: '${activeTrips.length}',
                      onTap: () => onOpenTab(3),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _CompactSummaryPill(
                      icon: Icons.groups_rounded,
                      color: AppColors.primary,
                      label: 'Nhân sự kho',
                      value: '${employees.length}',
                      onTap: () => onOpenTab(2),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Thao tác quản lý nhanh',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              _ManagerQuickActionCard(
                icon: Icons.add_road_rounded,
                iconColor: Colors.white,
                iconBackground: AppColors.primary,
                title: 'Gán xe & tạo chuyến mới',
                subtitle:
                    'Điều phối xe tải chạy tuyến liên kho hoặc chuyến quay về',
                highlighted: true,
                onTap: onCreateTrip,
              ),
              const SizedBox(height: 10),
              _ManagerQuickActionCard(
                icon: Icons.person_add_alt_1_rounded,
                iconColor: AppColors.info,
                iconBackground: AppColors.info.withValues(alpha: 0.12),
                title: 'Thêm nhân sự vào kho',
                subtitle:
                    'Tạo tài khoản nhân viên kho, tài xế, lấy hàng hoặc giao hàng',
                onTap: onCreateEmployee,
              ),
              if (onCreateLevel2Warehouse != null) ...[
                const SizedBox(height: 10),
                _ManagerQuickActionCard(
                  icon: Icons.add_business_rounded,
                  iconColor: AppColors.warning,
                  iconBackground: AppColors.warning.withValues(alpha: 0.14),
                  title: 'Thêm kho cấp 2 trực thuộc',
                  subtitle:
                      'Mở điểm trung chuyển mới thuộc phạm vi kho cấp 1 này',
                  onTap: onCreateLevel2Warehouse!,
                ),
              ],
            ],
          );

          final activeTripsPanel = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Chuyến xe đang hoạt động',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => onOpenTab(3),
                    child: const Text(
                      'Xem tất cả',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (activeTrips.isEmpty)
                _ManagerEmptyState(
                  icon: Icons.local_shipping_outlined,
                  title: 'Chưa có chuyến xe đang hoạt động',
                  subtitle:
                      'Sử dụng "Gán xe & tạo chuyến mới" để điều phối xe tải từ kho.',
                )
              else
                ...activeTrips
                    .take(desktop ? 5 : 3)
                    .map(
                      (trip) => _TripCard(
                        trip: trip,
                        warehouseId: warehouseId,
                      ),
                    ),
            ],
          );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              20,
              horizontalPadding,
              32,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Hero Warehouse Banner
                      Container(
                        decoration: BoxDecoration(
                          gradient: AppColors.primaryGradient,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryShadow,
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: Stack(
                            children: [
                              Positioned(
                                right: -36,
                                top: -36,
                                child: Container(
                                  width: 152,
                                  height: 152,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.12),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: -24,
                                bottom: -46,
                                child: Container(
                                  width: 118,
                                  height: 118,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: desktop ? 24 : 20,
                                  vertical: desktop ? 18 : 20,
                                ),
                                child: desktop
                                    ? Row(
                                        children: [
                                          Container(
                                            width: 52,
                                            height: 52,
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(
                                                alpha: 0.22,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(15),
                                            ),
                                            child: const Icon(
                                              Icons.warehouse_rounded,
                                              color: Colors.white,
                                              size: 28,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  warehouseName,
                                                  style: theme
                                                      .textTheme
                                                      .titleLarge
                                                      ?.copyWith(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                ),
                                                if (address.isNotEmpty) ...[
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    address,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: 0.9,
                                                          ),
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            alignment: WrapAlignment.end,
                                            children: [
                                              if (warehouseCode.isNotEmpty)
                                                _ManagerHeroChip(
                                                  icon: Icons.qr_code_2_rounded,
                                                  label: warehouseCode,
                                                ),
                                              if (warehouseLevel != null)
                                                _ManagerHeroChip(
                                                  icon: Icons.layers_outlined,
                                                  label:
                                                      'Kho cấp $warehouseLevel',
                                                ),
                                              if (managerName.isNotEmpty)
                                                _ManagerHeroChip(
                                                  icon: Icons
                                                      .manage_accounts_rounded,
                                                  label: managerName,
                                                ),
                                            ],
                                          ),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                width: 54,
                                                height: 54,
                                                decoration: BoxDecoration(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.22),
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                ),
                                                child: const Icon(
                                                  Icons.warehouse_rounded,
                                                  color: Colors.white,
                                                  size: 29,
                                                ),
                                              ),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      warehouseName,
                                                      style: theme
                                                          .textTheme
                                                          .titleLarge
                                                          ?.copyWith(
                                                            color: Colors.white,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                    ),
                                                    if (address.isNotEmpty) ...[
                                                      const SizedBox(height: 3),
                                                      Text(
                                                        address,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: Colors.white
                                                              .withValues(
                                                                alpha: 0.9,
                                                              ),
                                                          fontSize: 13,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 14),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            children: [
                                              if (warehouseCode.isNotEmpty)
                                                _ManagerHeroChip(
                                                  icon: Icons.qr_code_2_rounded,
                                                  label: warehouseCode,
                                                ),
                                              if (warehouseLevel != null)
                                                _ManagerHeroChip(
                                                  icon: Icons.layers_outlined,
                                                  label:
                                                      'Kho cấp $warehouseLevel',
                                                ),
                                              if (managerName.isNotEmpty)
                                                _ManagerHeroChip(
                                                  icon: Icons
                                                      .manage_accounts_rounded,
                                                  label: managerName,
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // KPI Grid
                      Text(
                        'Chỉ số vận hành kho',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      GridView.count(
                        crossAxisCount: wide ? 4 : 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        childAspectRatio: desktop
                            ? 1.85
                            : wide
                            ? 1.5
                            : 1.38,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        children: [
                          _Metric(
                            'Đang tại kho',
                            data['don_tai_kho'],
                            Icons.inventory_2_rounded,
                            AppColors.primary,
                            onTap: () => onOpenTab(1),
                          ),
                          _Metric(
                            'Chờ xử lý',
                            data['don_cho_xu_ly'],
                            Icons.pending_actions_rounded,
                            AppColors.warning,
                            onTap: () => onOpenTab(1),
                          ),
                          _Metric(
                            'Đang vận chuyển',
                            data['dang_van_chuyen'],
                            Icons.local_shipping_rounded,
                            AppColors.info,
                            onTap: () => onOpenTab(3),
                          ),
                          _Metric(
                            'Đã giao',
                            data['da_giao'],
                            Icons.task_alt_rounded,
                            AppColors.success,
                            onTap: () => onOpenTab(1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Analytics charts
                      Text(
                        'Phân tích hoạt động kho',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Di chuột hoặc chạm vào biểu đồ để xem chi tiết',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      WarehouseAnalyticsSection(
                        warehouseId: warehouseId,
                        orders: orders,
                        trips: trips,
                        employees: employees,
                        onOpenTrips: () => onOpenTab(3),
                        onOpenEmployees: () => onOpenTab(2),
                      ),
                      const SizedBox(height: 24),

                      if (desktop)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 7, child: activeTripsPanel),
                            const SizedBox(width: 20),
                            Expanded(flex: 5, child: quickActionsPanel),
                          ],
                        )
                      else ...[
                        quickActionsPanel,
                        if (activeTrips.isNotEmpty) ...[
                          const SizedBox(height: 22),
                          activeTripsPanel,
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ManagerHeroChip extends StatelessWidget {
  const _ManagerHeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, this.icon, this.color, {this.onTap});

  final String label;
  final dynamic value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  Icon(
                    Icons.arrow_outward_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${value ?? 0}',
                    style: const TextStyle(
                      fontSize: 24,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactSummaryPill extends StatelessWidget {
  const _CompactSummaryPill({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ManagerQuickActionCard extends StatelessWidget {
  const _ManagerQuickActionCard({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: highlighted ? AppColors.primary10 : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: highlighted
                  ? AppColors.primary.withValues(alpha: 0.45)
                  : colors.outlineVariant,
              width: highlighted ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: iconColor, size: 23),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: highlighted
                            ? AppColors.primary
                            : colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: highlighted
                    ? AppColors.primary
                    : colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Orders extends StatefulWidget {
  const _Orders({
    required this.items,
    required this.warehouseId,
    required this.onRefresh,
  });

  final List<Map<String, dynamic>> items;
  final int? warehouseId;
  final Future<void> Function() onRefresh;

  @override
  State<_Orders> createState() => _OrdersState();
}

class _OrdersState extends State<_Orders> {
  final _searchController = TextEditingController();
  String _filter = 'ALL';
  String _query = '';

  static const _filters = [
    ('ALL', 'Tất cả'),
    ('AT_WAREHOUSE', 'Tại kho'),
    ('IN_TRANSIT', 'Vận chuyển'),
    ('DELIVERING', 'Đang giao'),
    ('DELIVERED', 'Đã giao'),
    ('CHO_HOAN', 'Chờ hoàn'),
    ('DANG_HOAN', 'Đang hoàn'),
    ('DA_HOAN', 'Đã hoàn'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesFilter(Map<String, dynamic> item, String filter) {
    final status = '${item['trang_thai'] ?? ''}';
    return switch (filter) {
      'AT_WAREHOUSE' =>
        status == 'DEN_KHO_TRUNG_CHUYEN' ||
            status == 'DEN_KHO_DICH' ||
            status == 'DA_LAY_HANG',
      'IN_TRANSIT' => status == 'DANG_VAN_CHUYEN',
      'DELIVERING' =>
        status == 'DANG_GIAO_HANG' || status == 'GIAO_CHO_SHIPPER',
      'DELIVERED' => status == 'DA_GIAO_HANG' || status == 'DA_GIAO',
      'CHO_HOAN' || 'DANG_HOAN' || 'DA_HOAN' => item['tinh_trang_hoan'] == filter,
      _ => true,
    };
  }

  List<Map<String, dynamic>> get _filtered {
    final needle = _query.trim().toLowerCase();
    return widget.items.where((item) {
      if (!_matchesFilter(item, _filter)) return false;
      if (needle.isEmpty) return true;
      final haystack = [
        item['ma_van_don'],
        item['nguoi_gui_ten'],
        item['nguoi_nhan_ten'],
        item['nguoi_gui_sdt'],
        item['nguoi_nhan_sdt'],
        item['nguoi_nhan_dia_chi'],
      ].join(' ').toLowerCase();
      return haystack.contains(needle);
    }).toList();
  }

  int _countFor(String filter) =>
      widget.items.where((item) => _matchesFilter(item, filter)).length;

  (String, Color) _orderStatus(String status) => switch (status) {
    'CHO_LAY_HANG' => ('Chờ lấy hàng', AppColors.warning),
    'DA_LAY_HANG' => ('Đã lấy hàng', AppColors.warning),
    'DEN_KHO_TRUNG_CHUYEN' => ('Kho trung chuyển', AppColors.primary),
    'DEN_KHO_DICH' => ('Tại kho đích', AppColors.primary),
    'DANG_VAN_CHUYEN' => ('Đang vận chuyển', AppColors.info),
    'GIAO_CHO_SHIPPER' => ('Giao cho shipper', AppColors.info),
    'DANG_GIAO_HANG' => ('Đang giao hàng', AppColors.info),
    'DA_GIAO_HANG' || 'DA_GIAO' => ('Đã giao', AppColors.success),
    'HOAN_HANG' => ('Hoàn hàng', AppColors.error),
    'GIAO_HANG_THAT_BAI' => ('Giao thất bại', AppColors.error),
    'CHO_HOAN' => ('Chờ hoàn', AppColors.warning),
    'DANG_HOAN' => ('Đang hoàn', AppColors.info),
    'DA_HOAN' => ('Đã hoàn cho người gửi', AppColors.success),
    'DA_HUY' => ('Đã hủy', AppColors.error),
    _ => (status, AppColors.textSecondary),
  };

  String _formatDate(dynamic raw) {
    final dt = DateTime.tryParse('${raw ?? ''}')?.toLocal();
    if (dt == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  String _formatMoney(dynamic raw) {
    final value = (raw as num?)?.round() ?? 0;
    if (value <= 0) return '';
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final fromEnd = digits.length - i;
      buffer.write(digits[i]);
      if (fromEnd > 1 && fromEnd % 3 == 1) buffer.write('.');
    }
    return '${buffer.toString()}đ';
  }

  void _showOrderDetails(Map<String, dynamic> item) {
    final (statusLabel, statusColor) = _orderStatus('${item['tinh_trang_hoan'] ?? item['trang_thai']}');
    final cod = _formatMoney(item['cod']);
    final fee = _formatMoney(item['phi_van_chuyen']);
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;

    Widget buildDetailsBody(BuildContext bodyContext) {
      final colors = Theme.of(bodyContext).colorScheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item['ma_van_don'] ?? ''}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _OrderDetailRow(
                  icon: Icons.upload_outlined,
                  label: 'Người gửi',
                  value:
                      '${item['nguoi_gui_ten'] ?? '—'}'
                      '${item['nguoi_gui_sdt'] == null ? '' : ' • ${item['nguoi_gui_sdt']}'}',
                  subValue: '${item['nguoi_gui_dia_chi'] ?? ''}',
                ),
                Divider(
                  height: 20,
                  color: colors.outlineVariant.withValues(alpha: 0.7),
                ),
                _OrderDetailRow(
                  icon: Icons.download_outlined,
                  label: 'Người nhận',
                  value:
                      '${item['nguoi_nhan_ten'] ?? '—'}'
                      '${item['nguoi_nhan_sdt'] == null ? '' : ' • ${item['nguoi_nhan_sdt']}'}',
                  subValue: '${item['nguoi_nhan_dia_chi'] ?? ''}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _ManagerPillTag(
                icon: Icons.scale_outlined,
                label: '${item['can_nang'] ?? 0} kg',
                color: AppColors.primary,
              ),
              if (fee.isNotEmpty)
                _ManagerPillTag(
                  icon: Icons.payments_outlined,
                  label: 'Cước: $fee',
                  color: AppColors.info,
                ),
              if (cod.isNotEmpty)
                _ManagerPillTag(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'COD: $cod',
                  color: AppColors.warning,
                ),
            ],
          ),
          if ('${item['ghi_chu'] ?? ''}'.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Ghi chú: ${item['ghi_chu']}',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
        ],
      );
    }

    if (isDesktop) {
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          content: SizedBox(width: 520, child: buildDetailsBody(dialogContext)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: buildDetailsBody(sheetContext),
        ),
      ),
    );
  }

  Widget _buildDesktopOrdersTable(
    BuildContext context,
    List<Map<String, dynamic>> items,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: LayoutBuilder(
          builder: (context, tableConstraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: tableConstraints.maxWidth),
              child: DataTable(
                showCheckboxColumn: false,
                headingRowHeight: 46,
                dataRowMinHeight: 58,
                dataRowMaxHeight: 68,
                horizontalMargin: 18,
                columnSpacing: 22,
                headingRowColor: WidgetStatePropertyAll(
                  colors.surfaceContainerLow,
                ),
                columns: const [
                  DataColumn(
                    label: Text(
                      'Mã vận đơn',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Người gửi → Người nhận',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Trạng thái',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Cân nặng',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'COD',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Cập nhật',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
                rows: items.map((item) {
                  final (statusLabel, statusColor) = _orderStatus(
                    '${item['tinh_trang_hoan'] ?? item['trang_thai'] ?? ''}',
                  );
                  final atWarehouse =
                      widget.warehouseId != null &&
                      (item['kho_hien_tai_id'] as num?)?.toInt() ==
                          widget.warehouseId;
                  final cod = _formatMoney(item['cod']);
                  final updatedAt = _formatDate(item['ngay_cap_nhat']);

                  return DataRow(
                    onSelectChanged: (_) => _showOrderDetails(item),
                    cells: [
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${item['ma_van_don'] ?? ''}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (atWarehouse) ...[
                              const SizedBox(width: 6),
                              Tooltip(
                                message: 'Đang lưu tại kho này',
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: AppColors.success,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      DataCell(
                        SizedBox(
                          width: 240,
                          child: Text(
                            '${item['nguoi_gui_ten'] ?? '—'} → ${item['nguoi_nhan_ten'] ?? '—'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${item['can_nang'] ?? 0} kg',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      DataCell(
                        Text(
                          cod.isEmpty ? '—' : cod,
                          style: TextStyle(
                            fontWeight: cod.isEmpty
                                ? FontWeight.w400
                                : FontWeight.w700,
                            color: cod.isEmpty
                                ? colors.onSurfaceVariant
                                : AppColors.warning,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          updatedAt.isEmpty ? '—' : updatedAt,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = _filtered;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 820;
          final horizontalPadding = desktop ? 28.0 : 16.0;
          final searchBox = TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Tìm mã vận đơn, người gửi, người nhận, SĐT...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              fillColor: colors.surfaceContainerLow,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
            ),
          );
          final filterChips = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _filters.map((entry) {
                final code = entry.$1;
                final label = entry.$2;
                final selected = _filter == code;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: Text(
                      '$label (${_countFor(code)})',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected ? AppColors.primary : colors.onSurface,
                      ),
                    ),
                    selected: selected,
                    selectedColor: AppColors.primary10,
                    side: BorderSide(
                      color: selected
                          ? AppColors.primary
                          : colors.outlineVariant,
                    ),
                    onSelected: (_) => setState(() => _filter = code),
                  ),
                );
              }).toList(),
            ),
          );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              18,
              horizontalPadding,
              28,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (desktop)
                        Row(
                          children: [
                            SizedBox(width: 340, child: searchBox),
                            const SizedBox(width: 14),
                            Expanded(child: filterChips),
                          ],
                        )
                      else ...[
                        searchBox,
                        const SizedBox(height: 10),
                        filterChips,
                      ],
                      const SizedBox(height: 16),
                      if (items.isEmpty)
                        _ManagerEmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: widget.items.isEmpty
                              ? 'Kho chưa có đơn hàng'
                              : 'Không tìm thấy đơn phù hợp',
                          subtitle: widget.items.isEmpty
                              ? 'Các đơn hàng đi, đến hoặc đang lưu tại kho sẽ hiển thị tại đây.'
                              : 'Thử đổi bộ lọc trạng thái hoặc từ khóa tìm kiếm.',
                        )
                      else if (desktop)
                        _buildDesktopOrdersTable(context, items)
                      else
                        ...items.map((item) {
                          final (statusLabel, statusColor) = _orderStatus(
                            '${item['tinh_trang_hoan'] ?? item['trang_thai'] ?? ''}',
                          );
                          final atWarehouse =
                              widget.warehouseId != null &&
                              (item['kho_hien_tai_id'] as num?)?.toInt() ==
                                  widget.warehouseId;
                          final updatedAt = _formatDate(item['ngay_cap_nhat']);
                          final cod = _formatMoney(item['cod']);

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                onTap: () => _showOrderDetails(item),
                                borderRadius: BorderRadius.circular(18),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: statusColor.withValues(
                                                alpha: 0.12,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Icon(
                                              Icons.inventory_2_rounded,
                                              color: statusColor,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${item['ma_van_don'] ?? ''}',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14.5,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${item['nguoi_gui_ten'] ?? '—'} → ${item['nguoi_nhan_ten'] ?? '—'}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: statusColor.withValues(
                                                alpha: 0.12,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              statusLabel,
                                              style: TextStyle(
                                                color: statusColor,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          _ManagerPillTag(
                                            icon: Icons.scale_outlined,
                                            label: '${item['can_nang'] ?? 0} kg',
                                            color: AppColors.primary,
                                          ),
                                          if (atWarehouse)
                                            const _ManagerPillTag(
                                              icon: Icons.warehouse_outlined,
                                              label: 'Đang ở kho này',
                                              color: AppColors.success,
                                            ),
                                          if (cod.isNotEmpty)
                                            _ManagerPillTag(
                                              icon: Icons.payments_outlined,
                                              label: 'COD $cod',
                                              color: AppColors.warning,
                                            ),
                                          if (updatedAt.isNotEmpty)
                                            _ManagerPillTag(
                                              icon: Icons.schedule_rounded,
                                              label: updatedAt,
                                              color: AppColors.textSecondary,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OrderDetailRow extends StatelessWidget {
  const _OrderDetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.subValue,
  });

  final IconData icon;
  final String label;
  final String value;
  final String subValue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              if (subValue.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subValue,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Employees extends StatefulWidget {
  const _Employees({
    required this.items,
    required this.onRefresh,
    this.warehouseLevel,
  });

  final List<Map<String, dynamic>> items;
  final Future<void> Function() onRefresh;
  final int? warehouseLevel;

  @override
  State<_Employees> createState() => _EmployeesState();
}

class _EmployeesState extends State<_Employees> {
  final _searchController = TextEditingController();
  String _roleFilter = 'ALL';
  String _query = '';

  static const _roles = [
    ('ALL', 'Tất cả'),
    ('NHAN_VIEN_KHO', 'NV kho'),
    ('VAN_CHUYEN', 'Tài xế'),
    ('NHAN_VIEN_LAY_HANG', 'Lấy hàng'),
    ('NHAN_VIEN_GIAO_HANG', 'Giao hàng'),
    ('QUAN_LY_KHO', 'Quản lý'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final needle = _query.trim().toLowerCase();
    return widget.items.where((item) {
      if (_roleFilter != 'ALL' && '${item['vai_tro']}' != _roleFilter) {
        return false;
      }
      if (needle.isEmpty) return true;
      final haystack = [
        item['ho_ten'],
        item['so_dien_thoai'],
        item['email'],
        item['bien_so_xe'],
      ].join(' ').toLowerCase();
      return haystack.contains(needle);
    }).toList();
  }

  int _countRole(String role) => role == 'ALL'
      ? widget.items.length
      : widget.items.where((item) => '${item['vai_tro']}' == role).length;

  (String, IconData, Color) _roleMeta(String role) => switch (role) {
    'QUAN_LY_KHO' => (
      widget.warehouseLevel == null
          ? 'Quản lý kho'
          : 'Quản lý kho cấp ${widget.warehouseLevel}',
      Icons.manage_accounts_rounded,
      const Color(0xFF7C4DFF),
    ),
    'VAN_CHUYEN' => (
      'Tài xế xe tải',
      Icons.local_shipping_rounded,
      AppColors.info,
    ),
    'NHAN_VIEN_LAY_HANG' => (
      'Nhân viên lấy hàng',
      Icons.inventory_2_rounded,
      AppColors.warning,
    ),
    'NHAN_VIEN_GIAO_HANG' => (
      'Nhân viên giao hàng',
      Icons.delivery_dining_rounded,
      AppColors.success,
    ),
    _ => ('Nhân viên kho', Icons.badge_rounded, AppColors.primary),
  };

  (String, Color) _statusMeta(String status) => switch (status) {
    'HOAT_DONG' => ('Hoạt động', AppColors.success),
    'TAM_KHOA' || 'BI_KHOA' => ('Tạm khóa', AppColors.error),
    'NGHI_VIEC' => ('Nghỉ việc', AppColors.textSecondary),
    _ => (status, AppColors.warning),
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = _filtered;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 820;
          final columns = constraints.maxWidth >= 1140
              ? 3
              : constraints.maxWidth >= 700
              ? 2
              : 1;
          final horizontalPadding = desktop ? 28.0 : 16.0;
          final searchBox = TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Tìm họ tên, SĐT, email, biển số xe...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              fillColor: colors.surfaceContainerLow,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
            ),
          );
          final roleChips = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _roles.map((entry) {
                final code = entry.$1;
                final label = entry.$2;
                final count = _countRole(code);
                if (code != 'ALL' && count == 0) {
                  return const SizedBox.shrink();
                }
                final selected = _roleFilter == code;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: Text(
                      '$label ($count)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected ? AppColors.primary : colors.onSurface,
                      ),
                    ),
                    selected: selected,
                    selectedColor: AppColors.primary10,
                    side: BorderSide(
                      color: selected
                          ? AppColors.primary
                          : colors.outlineVariant,
                    ),
                    onSelected: (_) => setState(() => _roleFilter = code),
                  ),
                );
              }).toList(),
            ),
          );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              18,
              horizontalPadding,
              desktop ? 32 : 96,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (desktop)
                        Row(
                          children: [
                            SizedBox(width: 340, child: searchBox),
                            const SizedBox(width: 14),
                            Expanded(child: roleChips),
                          ],
                        )
                      else ...[
                        searchBox,
                        const SizedBox(height: 10),
                        roleChips,
                      ],
                      const SizedBox(height: 16),
                      if (items.isEmpty)
                        _ManagerEmptyState(
                          icon: Icons.groups_outlined,
                          title: widget.items.isEmpty
                              ? 'Kho chưa có nhân viên'
                              : 'Không tìm thấy nhân sự phù hợp',
                          subtitle: widget.items.isEmpty
                              ? 'Bấm nút "Thêm nhân viên" để tạo tài khoản nhân sự cho kho.'
                              : 'Thử đổi bộ lọc vị trí hoặc từ khóa tìm kiếm.',
                        )
                      else
                        _ResponsiveCardGrid(
                          columns: columns,
                          equalRowHeights: true,
                          children: items.map((item) {
                            final role = '${item['vai_tro'] ?? ''}';
                            final (roleLabel, roleIcon, roleColor) = _roleMeta(
                              role,
                            );
                            final (statusLabel, statusColor) = _statusMeta(
                              '${item['trang_thai'] ?? ''}',
                            );
                            final driver = role == 'VAN_CHUYEN';
                            final phone = '${item['so_dien_thoai'] ?? ''}'
                                .trim();
                            final email = '${item['email'] ?? ''}'.trim();

                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: colors.outlineVariant,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: roleColor.withValues(
                                            alpha: 0.13,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                        ),
                                        child: Icon(
                                          roleIcon,
                                          color: roleColor,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${item['ho_ten'] ?? ''}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              roleLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: roleColor,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: statusColor.withValues(
                                            alpha: 0.12,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          statusLabel,
                                          style: TextStyle(
                                            color: statusColor,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (phone.isNotEmpty)
                                        _ManagerPillTag(
                                          icon: Icons.phone_outlined,
                                          label: phone,
                                          color: AppColors.textSecondary,
                                        ),
                                      if (email.isNotEmpty)
                                        _ManagerPillTag(
                                          icon: Icons.email_outlined,
                                          label: email,
                                          color: AppColors.textSecondary,
                                        ),
                                      if (driver && item['bien_so_xe'] != null)
                                        _ManagerPillTag(
                                          icon: Icons.local_shipping_outlined,
                                          label:
                                              '${item['bien_so_xe']} • ${item['tai_trong'] ?? 0} kg',
                                          color: AppColors.info,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WarehouseTrips extends StatefulWidget {
  const _WarehouseTrips({
    required this.items,
    required this.warehouseId,
    required this.onRefresh,
  });

  final List<Map<String, dynamic>> items;
  final int? warehouseId;
  final Future<void> Function() onRefresh;

  @override
  State<_WarehouseTrips> createState() => _WarehouseTripsState();
}

class _WarehouseTripsState extends State<_WarehouseTrips> {
  final _searchController = TextEditingController();
  String _filter = 'ALL';
  String _query = '';

  static const _filters = [
    ('ALL', 'Tất cả'),
    ('ACTIVE', 'Đang chạy'),
    ('LOADING', 'Chờ / Xếp hàng'),
    ('ARRIVED', 'Đã đến / Dỡ'),
    ('DONE', 'Hoàn thành'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesFilter(Map<String, dynamic> trip, String filter) {
    final status = '${trip['trang_thai'] ?? ''}';
    return switch (filter) {
      'ACTIVE' => status == 'DANG_DI',
      'LOADING' => status == 'CHO_KHOI_HANH' || status == 'DANG_XEP_HANG',
      'ARRIVED' => status == 'DA_DEN',
      'DONE' => status == 'DA_HOAN_THANH' || status == 'DA_HUY',
      _ => true,
    };
  }

  List<Map<String, dynamic>> get _filtered {
    final needle = _query.trim().toLowerCase();
    return widget.items.where((trip) {
      if (!_matchesFilter(trip, _filter)) return false;
      if (needle.isEmpty) return true;
      final haystack = [
        trip['ma_chuyen'],
        trip['bien_so_xe'],
        trip['ten_tai_xe'],
        trip['ten_kho_di'],
        trip['ten_kho_den'],
      ].join(' ').toLowerCase();
      return haystack.contains(needle);
    }).toList();
  }

  int _countFor(String filter) =>
      widget.items.where((trip) => _matchesFilter(trip, filter)).length;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = _filtered;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 820;
          final columns = constraints.maxWidth >= 780 ? 2 : 1;
          final horizontalPadding = desktop ? 28.0 : 16.0;
          final searchBox = TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Tìm mã chuyến, biển số xe, tài xế, tên kho...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              fillColor: colors.surfaceContainerLow,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
            ),
          );
          final filterChips = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _filters.map((entry) {
                final code = entry.$1;
                final label = entry.$2;
                final selected = _filter == code;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: Text(
                      '$label (${_countFor(code)})',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected ? AppColors.primary : colors.onSurface,
                      ),
                    ),
                    selected: selected,
                    selectedColor: AppColors.primary10,
                    side: BorderSide(
                      color: selected
                          ? AppColors.primary
                          : colors.outlineVariant,
                    ),
                    onSelected: (_) => setState(() => _filter = code),
                  ),
                );
              }).toList(),
            ),
          );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              18,
              horizontalPadding,
              desktop ? 32 : 96,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (desktop)
                        Row(
                          children: [
                            SizedBox(width: 340, child: searchBox),
                            const SizedBox(width: 14),
                            Expanded(child: filterChips),
                          ],
                        )
                      else ...[
                        searchBox,
                        const SizedBox(height: 10),
                        filterChips,
                      ],
                      const SizedBox(height: 16),
                      if (items.isEmpty)
                        _ManagerEmptyState(
                          icon: Icons.local_shipping_outlined,
                          title: widget.items.isEmpty
                              ? 'Chưa có chuyến xe của kho'
                              : 'Không tìm thấy chuyến xe phù hợp',
                          subtitle: widget.items.isEmpty
                              ? 'Bấm nút "Gán xe" để tạo chuyến vận chuyển mới.'
                              : 'Thử đổi bộ lọc trạng thái hoặc từ khóa tìm kiếm.',
                        )
                      else
                        _ResponsiveCardGrid(
                          columns: columns,
                          children: items
                              .map(
                                (trip) => _TripCard(
                                  trip: trip,
                                  warehouseId: widget.warehouseId,
                                ),
                              )
                              .toList(),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip, required this.warehouseId});

  final Map<String, dynamic> trip;
  final int? warehouseId;

  (String, Color) _statusMeta() {
    final status = '${trip['trang_thai']}';
    final destinationId = (trip['kho_den_id'] as num?)?.toInt();
    final originId = (trip['kho_di_id'] as num?)?.toInt();
    return switch (status) {
      'DA_DEN' when destinationId == warehouseId => (
        'Đang dỡ hàng',
        AppColors.warning,
      ),
      'DANG_XEP_HANG' when originId == warehouseId => (
        'Đang xếp hàng',
        AppColors.primary,
      ),
      'DANG_XEP_HANG' => ('Đang xếp hàng', AppColors.primary),
      'CHO_KHOI_HANH' => ('Chờ khởi hành', AppColors.warning),
      'DANG_DI' => ('Đang vận chuyển', AppColors.info),
      'DA_DEN' => ('Đã đến kho', AppColors.info),
      'DA_HOAN_THANH' => ('Hoàn thành', AppColors.success),
      'DA_HUY' => ('Đã hủy', AppColors.error),
      _ => (status, AppColors.textSecondary),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (statusLabel, statusColor) = _statusMeta();
    final isOutbound =
        warehouseId != null &&
        (trip['kho_di_id'] as num?)?.toInt() == warehouseId;
    final isInbound =
        warehouseId != null &&
        (trip['kho_den_id'] as num?)?.toInt() == warehouseId;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.local_shipping_rounded,
                  color: statusColor,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${trip['ma_chuyen'] ?? ''}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${trip['ten_kho_di'] ?? '—'} → ${trip['ten_kho_den'] ?? '—'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if ('${trip['bien_so_xe'] ?? ''}'.trim().isNotEmpty)
                _ManagerPillTag(
                  icon: Icons.directions_car_outlined,
                  label: '${trip['bien_so_xe']}',
                  color: AppColors.info,
                ),
              _ManagerPillTag(
                icon: Icons.person_outline_rounded,
                label: '${trip['ten_tai_xe'] ?? 'Chưa có tài xế'}',
                color: AppColors.textSecondary,
              ),
              _ManagerPillTag(
                icon: Icons.inventory_2_outlined,
                label: '${trip['so_kien'] ?? 0} kiện',
                color: AppColors.primary,
              ),
              if (isOutbound)
                const _ManagerPillTag(
                  icon: Icons.north_east_rounded,
                  label: 'Chuyến đi',
                  color: AppColors.primary,
                )
              else if (isInbound)
                const _ManagerPillTag(
                  icon: Icons.south_west_rounded,
                  label: 'Chuyến đến',
                  color: AppColors.warning,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ManagerPillTag extends StatelessWidget {
  const _ManagerPillTag({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

class _ManagerEmptyState extends StatelessWidget {
  const _ManagerEmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _CreateTripDialog extends StatefulWidget {
  const _CreateTripDialog({
    required this.service,
    required this.originWarehouseId,
    required this.warehouses,
    required this.vehicles,
  });
  final WarehouseManagerService service;
  final int originWarehouseId;
  final List<Map<String, dynamic>> warehouses;
  final List<Map<String, dynamic>> vehicles;
  @override
  State<_CreateTripDialog> createState() => _CreateTripDialogState();
}

class _CreateTripDialogState extends State<_CreateTripDialog> {
  int? _vehicleId;
  bool _returnTab = false;
  final List<int> _destinationIds = [];
  int? _requiredReturnWarehouseId;
  DateTime? _expectedAt;
  bool _saving = false;
  bool _loadingReturnWarehouse = false;
  String? _returnWarehouseError;

  bool _isSelectableInCurrentTab(Map<String, dynamic> item) {
    final st = '${item['trang_thai'] ?? ''}';
    return _returnTab ? st == 'CHO_CHANG_VE' : st == 'SAN_SANG';
  }

  List<Map<String, dynamic>> get _homeVehicles => widget.vehicles
      .where(
        (item) =>
            item['trang_thai'] == 'SAN_SANG' ||
            item['trang_thai'] == 'DANG_O_KHO_KHAC' ||
            item['trang_thai'] == 'DANG_CHAY',
      )
      .toList();
  List<Map<String, dynamic>> get _returnVehicles => widget.vehicles
      .where((item) => item['trang_thai'] == 'CHO_CHANG_VE')
      .toList();
  List<Map<String, dynamic>> get _selectableHomeVehicles => _homeVehicles
      .where((item) => item['trang_thai'] == 'SAN_SANG')
      .toList();
  List<Map<String, dynamic>> get _selectableReturnVehicles => _returnVehicles
      .where((item) => item['trang_thai'] == 'CHO_CHANG_VE')
      .toList();
  List<Map<String, dynamic>> get _availableVehicles =>
      _returnTab ? _returnVehicles : _homeVehicles;
  List<Map<String, dynamic>> get _selectableVehicles =>
      _returnTab ? _selectableReturnVehicles : _selectableHomeVehicles;
  Map<String, dynamic>? get _selectedVehicle => _availableVehicles
      .where((item) => (item['id'] as num).toInt() == _vehicleId)
      .firstOrNull;
  bool get _isReturnAssignment =>
      _returnTab || _selectedVehicle?['trang_thai'] == 'CHO_CHANG_VE';
  Map<String, dynamic>? get _requiredReturnWarehouse => widget.warehouses
      .where(
        (item) => (item['id'] as num).toInt() == _requiredReturnWarehouseId,
      )
      .firstOrNull;
  bool get _isLevel1Return =>
      _isReturnAssignment &&
      (_requiredReturnWarehouse?['cap_kho'] as num?)?.toInt() == 1;
  List<Map<String, dynamic>> get _destinations {
    return widget.warehouses
        .where(
          (item) => _isReturnAssignment && !_isLevel1Return
              ? (item['cap_kho'] as num?)?.toInt() == 2 &&
                    (item['kho_trung_tam_id'] as num?)?.toInt() ==
                        widget.originWarehouseId
              : (item['cap_kho'] as num?)?.toInt() == 1,
        )
        .toList();
  }

  void _switchTab(bool returnTab) {
    if (_returnTab == returnTab || _saving) return;
    setState(() {
      _returnTab = returnTab;
      _vehicleId = null;
      _destinationIds.clear();
      _requiredReturnWarehouseId = null;
      _loadingReturnWarehouse = false;
      _returnWarehouseError = null;
    });
    if (_selectableVehicles.length == 1) {
      _selectVehicle((_selectableVehicles.first['id'] as num).toInt());
    }
  }

  @override
  void initState() {
    super.initState();
    _returnTab =
        _selectableHomeVehicles.isEmpty && _selectableReturnVehicles.isNotEmpty;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_selectableVehicles.length == 1) {
        _selectVehicle((_selectableVehicles.first['id'] as num).toInt());
      }
    });
  }

  Future<void> _selectVehicle(int? value) async {
    final vehicle = _availableVehicles
        .where((item) => (item['id'] as num).toInt() == value)
        .firstOrNull;
    final isReturnVehicle = vehicle?['trang_thai'] == 'CHO_CHANG_VE';
    setState(() {
      _vehicleId = value;
      _destinationIds.clear();
      _requiredReturnWarehouseId = null;
      _loadingReturnWarehouse = isReturnVehicle;
      _returnWarehouseError = null;
    });
    if (value == null) return;
    if (!isReturnVehicle) return;
    try {
      var warehouseId = await widget.service.defaultReturnWarehouse(
        warehouseId: widget.originWarehouseId,
        vehicleId: value,
      );
      if (!mounted || _vehicleId != value) return;
      warehouseId ??= _destinations.length == 1
          ? (_destinations.single['id'] as num).toInt()
          : null;
      if (warehouseId == null) {
        setState(() {
          _returnWarehouseError =
              'Chưa xác định được kho cấp 2 mà xe trực thuộc.';
        });
        return;
      }
      final returnWarehouseId = warehouseId;
      final matchedWarehouse = widget.warehouses
          .where((item) => (item['id'] as num).toInt() == returnWarehouseId)
          .firstOrNull;
      final isValidTarget = matchedWarehouse != null &&
          ((matchedWarehouse['cap_kho'] as num?)?.toInt() == 1 ||
              ((matchedWarehouse['cap_kho'] as num?)?.toInt() == 2 &&
                  (matchedWarehouse['kho_trung_tam_id'] as num?)?.toInt() ==
                      widget.originWarehouseId));
      if (!isValidTarget) {
        setState(() {
          _returnWarehouseError =
              'Kho gốc của xe không thuộc danh sách kho điểm đến hợp lệ.';
        });
        return;
      }
      setState(() {
        _requiredReturnWarehouseId = returnWarehouseId;
        _destinationIds.add(returnWarehouseId);
      });
    } on WarehouseManagerException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: AppColors.error,
        ),
      );
      setState(() => _returnWarehouseError = error.message);
    } finally {
      if (mounted && _vehicleId == value) {
        setState(() => _loadingReturnWarehouse = false);
      }
    }
  }

  Future<void> _pickDate() async {
    final value = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: DateTime.now(),
    );
    if (value != null) setState(() => _expectedAt = value);
  }

  void _toggleDestination(int id, bool selected, {required bool isRequired}) {
    if (isRequired) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Đây là kho xe trực thuộc (điểm về cuối) nên không thể bỏ khỏi tuyến.',
          ),
        ),
      );
      return;
    }
    setState(() {
      if (!selected) {
        _destinationIds.remove(id);
        return;
      }
      _destinationIds.remove(id);
      final homeId = _requiredReturnWarehouseId;
      if (_isReturnAssignment &&
          homeId != null &&
          _destinationIds.contains(homeId)) {
        // Chuyến quay về: các kho ghé thêm chạy trước, kho gốc của xe luôn ở cuối tuyến.
        final homeIndex = _destinationIds.indexOf(homeId);
        _destinationIds.insert(homeIndex, id);
      } else {
        _destinationIds.add(id);
      }
    });
  }

  List<int> _orderedDestinationIds() {
    final ids = List<int>.from(_destinationIds);
    final homeId = _requiredReturnWarehouseId;
    if (_isReturnAssignment && homeId != null && ids.contains(homeId)) {
      ids.remove(homeId);
      ids.add(homeId);
    }
    return ids;
  }

  String _warehouseNameById(int id) {
    final found = widget.warehouses
        .where((item) => (item['id'] as num).toInt() == id)
        .firstOrNull;
    return '${found?['ten_kho'] ?? 'Kho #$id'}';
  }

  Future<void> _submit() async {
    final orderedIds = _orderedDestinationIds();
    if (_vehicleId == null || orderedIds.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Hãy chọn xe và kho đến')));
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.service.createTrip(
        originWarehouseId: widget.originWarehouseId,
        destinationWarehouseIds: orderedIds,
        vehicleId: _vehicleId!,
        expectedAt: _expectedAt,
      );
      if (mounted) Navigator.pop(context, true);
    } on WarehouseManagerException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final requiredWarehouse = _requiredReturnWarehouse;
    final colors = Theme.of(context).colorScheme;
    final orderedIds = _orderedDestinationIds();
    final canSubmit =
        !_saving &&
        _vehicleId != null &&
        _selectedVehicle != null &&
        _isSelectableInCurrentTab(_selectedVehicle!) &&
        !_loadingReturnWarehouse &&
        _returnWarehouseError == null &&
        _selectableVehicles.isNotEmpty &&
        _destinations.isNotEmpty &&
        orderedIds.isNotEmpty;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isReturnAssignment
                          ? 'Tạo chuyến quay về'
                          : 'Gán xe tạo chuyến',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 19,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Flexible(
              child: ClipRect(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
            // Thanh chuyển 2 nhóm: Xe thuộc kho vs Xe chờ quay về
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _switchTab(false),
                      borderRadius: BorderRadius.circular(9),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: !_returnTab
                              ? const Color(0xFF00796B)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          'Xe thuộc kho (${_homeVehicles.length})',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: !_returnTab
                                ? Colors.white
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => _switchTab(true),
                      borderRadius: BorderRadius.circular(9),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _returnTab
                              ? const Color(0xFF00796B)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          'Xe quay về (${_selectableReturnVehicles.length})',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: _returnTab
                                ? Colors.white
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: ValueKey('veh_${_returnTab}_$_vehicleId'),
              initialValue: _vehicleId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _returnTab
                    ? 'Chọn xe chờ quay về'
                    : 'Chọn xe thuộc kho',
                prefixIcon: const Icon(Icons.local_shipping_outlined),
              ),
              items: _availableVehicles.map((item) {
                final selectable = _isSelectableInCurrentTab(item);
                final st = '${item['trang_thai'] ?? ''}';
                final currentWh = '${item['ten_kho_hien_tai'] ?? 'kho khác'}';
                final levelLabel =
                    ((item['tai_trong'] as num?)?.toDouble() ?? 0) >= 5000
                    ? 'Cấp 1'
                    : 'Cấp 2';
                final statusSuffix = switch (st) {
                  'DANG_O_KHO_KHAC' =>
                    ' • Đang ở $currentWh (chưa về kho)',
                  'DANG_CHAY' => ' • Đang chạy chuyến',
                  'CHO_CHANG_VE' =>
                    ' • $levelLabel (${item['tai_trong']} kg) • Chờ quay về',
                  _ => ' • $levelLabel (${item['tai_trong']} kg)',
                };
                return DropdownMenuItem<int>(
                  value: (item['id'] as num).toInt(),
                  enabled: selectable,
                  child: Opacity(
                    opacity: selectable ? 1.0 : 0.42,
                    child: Text(
                      '${item['bien_so_xe']} • ${item['ten_tai_xe']}$statusSuffix',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                );
              }).toList(),
              onChanged: _saving
                  ? null
                  : (v) {
                      final picked = _availableVehicles
                          .where((e) => (e['id'] as num).toInt() == v)
                          .firstOrNull;
                      if (picked != null && !_isSelectableInCurrentTab(picked)) {
                        return;
                      }
                      _selectVehicle(v);
                    },
            ),
            if (!_returnTab &&
                _selectableHomeVehicles.isEmpty &&
                _homeVehicles.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Xe thuộc kho đang ở kho khác hoặc đang chạy chuyến nên tạm khóa chọn. Chuyến quay về sẽ do kho đang giữ xe tạo.',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            if (_isReturnAssignment) ...[
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _returnWarehouseError == null
                      ? AppColors.primary.withValues(alpha: 0.09)
                      : AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _returnWarehouseError == null
                        ? AppColors.primary.withValues(alpha: 0.55)
                        : AppColors.error.withValues(alpha: 0.55),
                  ),
                ),
                child: _loadingReturnWarehouse
                    ? const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Đang xác định kho xe trực thuộc',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          SizedBox(height: 10),
                          Center(
                            child: SizedBox.square(
                              dimension: 24,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: _returnWarehouseError == null
                                  ? AppColors.primary
                                  : AppColors.error,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _returnWarehouseError == null
                                  ? Icons.home_work_outlined
                                  : Icons.warning_amber_rounded,
                              color: AppColors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _returnWarehouseError == null
                                      ? 'Kho xe trực thuộc'
                                      : 'Không xác định được kho xe',
                                  style: TextStyle(
                                    color: _returnWarehouseError == null
                                        ? AppColors.primary
                                        : AppColors.error,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _returnWarehouseError ??
                                      '${requiredWarehouse?['ten_kho'] ?? 'Đang cập nhật'}',
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                if (_returnWarehouseError == null) ...[
                                  const SizedBox(height: 4),
                                  const Row(
                                    children: [
                                      Icon(
                                        Icons.flag_outlined,
                                        size: 16,
                                        color: AppColors.primary,
                                      ),
                                      SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          'Điểm về bắt buộc, luôn đứng cuối tuyến (sau các kho ghé thêm)',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
            ],
            InputDecorator(
              decoration: InputDecoration(
                labelText: _isReturnAssignment && !_isLevel1Return
                    ? 'Chọn thêm kho cấp 2 ghé trước khi về'
                    : _isReturnAssignment
                    ? 'Chọn thêm kho cấp 1 ghé trước khi về'
                    : 'Chọn các kho cấp 1 theo thứ tự xe ghé',
                prefixIcon: const Icon(Icons.route_outlined),
                alignLabelWithHint: true,
              ),
              child: _destinations.isEmpty
                  ? const Text('Chưa có kho cấp 2 phù hợp')
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _destinations.map((item) {
                        final id = (item['id'] as num).toInt();
                        final selectedIndex = orderedIds.indexOf(id);
                        final selected = selectedIndex >= 0;
                        final required = id == _requiredReturnWarehouseId;
                        return FilterChip(
                          selected: selected,
                          showCheckmark: false,
                          selectedColor: const Color(
                            0xFF00796B,
                          ).withValues(alpha: 0.14),
                          side: selected || required
                              ? const BorderSide(
                                  color: Color(0xFF00796B),
                                  width: 1.4,
                                )
                              : BorderSide(color: colors.outlineVariant),
                          labelStyle: TextStyle(
                            color: selected
                                ? const Color(0xFF005B4F)
                                : colors.onSurface,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                          onSelected: _saving
                              ? null
                              : (value) => _toggleDestination(
                                  id,
                                  value,
                                  isRequired: required,
                                ),
                          avatar: selected
                              ? CircleAvatar(
                                  backgroundColor: const Color(0xFF00796B),
                                  foregroundColor: Colors.white,
                                  child: Text(
                                    '${selectedIndex + 1}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                )
                              : const Icon(Icons.warehouse_outlined, size: 18),
                          label: Text(
                            '${item['ten_kho']}${required ? ' • Điểm về cuối' : ''}',
                          ),
                        );
                      }).toList(),
                    ),
            ),
            if (orderedIds.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00796B).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF00796B).withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.alt_route_rounded,
                        size: 16,
                        color: Color(0xFF00796B),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Thứ tự tài xế chạy: ${orderedIds.asMap().entries.map((e) => '${e.key + 1}. ${_warehouseNameById(e.value)}').join('  →  ')}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF005B4F),
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_destinations.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded, color: AppColors.warning),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Kho này chưa có tuyến hợp lệ. Nếu là kho cấp 2, hãy kiểm tra kho đã được gán đúng kho cấp 1 trực thuộc và kho cấp 1 đang hoạt động.',
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Material(
              color: colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colors.outline),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _saving ? null : _pickDate,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_outlined,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _expectedAt == null
                              ? 'Chọn ngày dự kiến (không bắt buộc)'
                              : 'Dự kiến: ${_expectedAt!.day}/${_expectedAt!.month}/${_expectedAt!.year}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: _expectedAt == null
                                ? FontWeight.w500
                                : FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      if (_expectedAt != null)
                        IconButton(
                          tooltip: 'Xóa ngày dự kiến',
                          visualDensity: VisualDensity.compact,
                          onPressed: _saving
                              ? null
                              : () => setState(() => _expectedAt = null),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (_availableVehicles.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Chưa có xe sẵn sàng tại kho. Hãy tải lại sau khi chuyến đến đã dỡ xong.',
                ),
              ),
                    ],
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text('Hủy'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: canSubmit ? _submit : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF00796B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _saving
                          ? 'Đang xử lý...'
                          : _isReturnAssignment
                          ? 'Tạo chuyến về'
                          : 'Tạo chuyến',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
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

class _CreateWarehouseEmployeeDialog extends StatefulWidget {
  const _CreateWarehouseEmployeeDialog({
    required this.service,
    required this.warehouses,
    required this.initialWarehouseId,
    required this.regions,
  });
  final WarehouseManagerService service;
  final List<Map<String, dynamic>> warehouses;
  final int initialWarehouseId;
  final List<Map<String, dynamic>> regions;
  @override
  State<_CreateWarehouseEmployeeDialog> createState() =>
      _CreateWarehouseEmployeeDialogState();
}

class _CreateWarehouseEmployeeDialogState
    extends State<_CreateWarehouseEmployeeDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _plate = TextEditingController();
  final _payload = TextEditingController();
  String _role = 'NHAN_VIEN_KHO';
  int? _regionId;
  late int _warehouseId;
  bool _saving = false;

  int get _selectedWarehouseLevel {
    final warehouse = widget.warehouses.firstWhere(
      (item) => (item['id'] as num).toInt() == _warehouseId,
    );
    return (warehouse['cap_kho'] as num).toInt();
  }

  bool get _isLevelOneManager =>
      widget.warehouses.any((item) => (item['cap_kho'] as num).toInt() == 1);

  bool get _isAreaEmployee =>
      _role == 'NHAN_VIEN_LAY_HANG' || _role == 'NHAN_VIEN_GIAO_HANG';

  void _syncWarehouseRegion() {
    final warehouse = widget.warehouses.firstWhere(
      (item) => (item['id'] as num).toInt() == _warehouseId,
    );
    final directId = (warehouse['khu_vuc_id'] as num?)?.toInt();
    if (directId != null) {
      _regionId = directId;
      return;
    }
    final address = '${warehouse['dia_chi'] ?? ''}'.toLowerCase();
    final match = widget.regions.where((region) {
      final ward = '${region['phuong_xa'] ?? ''}'.toLowerCase();
      final province = '${region['tinh_thanh'] ?? ''}'.toLowerCase();
      return ward.isNotEmpty &&
          province.isNotEmpty &&
          address.contains(ward) &&
          address.contains(province);
    }).firstOrNull;
    _regionId = (match?['id'] as num?)?.toInt();
  }

  @override
  void initState() {
    super.initState();
    _warehouseId = widget.initialWarehouseId;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    _plate.dispose();
    _payload.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Thêm nhân sự vào kho'),
    content: SizedBox(
      width: 480,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(_name, 'Họ và tên', Icons.person_outline),
              const SizedBox(height: 10),
              _field(_phone, 'Số điện thoại', Icons.phone_outlined),
              const SizedBox(height: 10),
              _field(_email, 'Email', Icons.email_outlined),
              const SizedBox(height: 10),
              _field(
                _password,
                'Mật khẩu ban đầu',
                Icons.lock_outline,
                obscure: true,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(
                  labelText: 'Vị trí',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                items: [
                  if (_isLevelOneManager && _selectedWarehouseLevel == 2)
                    const DropdownMenuItem(
                      value: 'QUAN_LY_KHO',
                      child: Text('Quản lý kho cấp 2'),
                    ),
                  const DropdownMenuItem(
                    value: 'NHAN_VIEN_KHO',
                    child: Text('Nhân viên kho'),
                  ),
                  const DropdownMenuItem(
                    value: 'VAN_CHUYEN',
                    child: Text('Tài xế xe tải'),
                  ),
                  const DropdownMenuItem(
                    value: 'NHAN_VIEN_LAY_HANG',
                    child: Text('Nhân viên lấy hàng'),
                  ),
                  const DropdownMenuItem(
                    value: 'NHAN_VIEN_GIAO_HANG',
                    child: Text('Nhân viên giao hàng'),
                  ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                        _role = value!;
                        if (_isAreaEmployee) _syncWarehouseRegion();
                      }),
              ),
              if (widget.warehouses.length > 1) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: _warehouseId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Kho làm việc',
                    prefixIcon: Icon(Icons.warehouse_outlined),
                  ),
                  items: widget.warehouses
                      .map(
                        (warehouse) => DropdownMenuItem(
                          value: (warehouse['id'] as num).toInt(),
                          child: Text(
                            '${warehouse['ten_kho']} • Cấp ${warehouse['cap_kho']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (value) => setState(() {
                          _warehouseId = value!;
                          if (_role == 'QUAN_LY_KHO' &&
                              _selectedWarehouseLevel != 2) {
                            _role = 'NHAN_VIEN_KHO';
                          }
                          if (_isAreaEmployee) _syncWarehouseRegion();
                        }),
                ),
              ],
              if (_role == 'NHAN_VIEN_LAY_HANG' ||
                  _role == 'NHAN_VIEN_GIAO_HANG') ...[
                const SizedBox(height: 10),
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Phường/Xã phụ trách',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                  child: Text(_automaticWarehouseWard),
                ),
              ],
              if (_role == 'VAN_CHUYEN') ...[
                const SizedBox(height: 10),
                _field(_plate, 'Biển số xe', Icons.local_shipping_outlined),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _payload,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Tải trọng (kg)',
                    prefixIcon: Icon(Icons.scale_outlined),
                  ),
                  validator: (value) {
                    final number = double.tryParse(
                      (value ?? '').replaceAll(',', '.'),
                    );
                    return _role == 'VAN_CHUYEN' &&
                            (number == null || number <= 0)
                        ? 'Tải trọng phải lớn hơn 0'
                        : null;
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: _saving ? null : _submit,
        child: Text(_saving ? 'Đang tạo...' : 'Tạo tài khoản'),
      ),
    ],
  );

  TextFormField _field(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool obscure = false,
  }) => TextFormField(
    controller: controller,
    obscureText: false,
    decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
    validator: (value) {
      if ((value ?? '').trim().isEmpty) return 'Không được để trống';
      if (obscure && (value ?? '').length < 6) return 'Tối thiểu 6 ký tự';
      return null;
    },
  );

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isAreaEmployee && _regionId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hãy chọn phường/xã phụ trách')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.service.createEmployee(
        fullName: _name.text,
        phone: _phone.text,
        email: _email.text,
        password: _password.text,
        role: _role,
        warehouseId: _warehouseId,
        regionId: _regionId,
        licensePlate: _role == 'VAN_CHUYEN' ? _plate.text : null,
        payloadKg: _role == 'VAN_CHUYEN'
            ? double.tryParse(_payload.text.replaceAll(',', '.'))
            : null,
      );
      if (mounted) Navigator.pop(context, true);
    } on WarehouseManagerException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: AppColors.error,
        ),
      );
      setState(() => _saving = false);
    }
  }

  String get _automaticWarehouseWard {
    final selected = widget.regions
        .where((item) => (item['id'] as num).toInt() == _regionId)
        .firstOrNull;
    if (selected != null) {
      return '${selected['phuong_xa']}, ${selected['tinh_thanh']}';
    }
    final warehouse = widget.warehouses.firstWhere(
      (item) => (item['id'] as num).toInt() == _warehouseId,
    );
    return '${warehouse['dia_chi'] ?? 'Kho chưa có khu vực'}';
  }
}

class _CreateManagedLevel2WarehouseDialog extends StatefulWidget {
  const _CreateManagedLevel2WarehouseDialog({
    required this.service,
    required this.parentName,
    required this.parentProvince,
  });
  final WarehouseManagerService service;
  final String parentName;
  final String parentProvince;
  @override
  State<_CreateManagedLevel2WarehouseDialog> createState() =>
      _CreateManagedLevel2WarehouseDialogState();
}

class _CreateManagedLevel2WarehouseDialogState
    extends State<_CreateManagedLevel2WarehouseDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  String? _province;
  String? _ward;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Thêm kho cấp 2 trực thuộc'),
    content: SizedBox(
      width: 520,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.hub_outlined,
                  color: AppColors.primary,
                ),
                title: const Text('Kho cấp 1 quản lý'),
                subtitle: Text(widget.parentName),
              ),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Tên kho cấp 2',
                  prefixIcon: Icon(Icons.warehouse_outlined),
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Hãy nhập tên kho' : null,
              ),
              const SizedBox(height: 12),
              AddressInput(
                controller: _address,
                label: 'Địa chỉ kho',
                hint: 'Chọn tỉnh/thành, phường/xã và nhập số nhà',
                fixedProvince: widget.parentProvince.isEmpty
                    ? null
                    : widget.parentProvince,
                includeSubArea: false,
                validator: (_) => _province == null || _ward == null
                    ? 'Hãy chọn địa chỉ hành chính'
                    : null,
                onAddressChanged: () {
                  if (_province != null || _ward != null) {
                    setState(() {
                      _province = null;
                      _ward = null;
                    });
                  }
                },
                onAdministrativeAddressSelected: (selection) => setState(() {
                  _province = selection.province;
                  _ward = selection.ward;
                }),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                decoration: const InputDecoration(
                  labelText: 'Số điện thoại (không bắt buộc)',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton.icon(
        onPressed: _saving ? null : _submit,
        icon: const Icon(Icons.add_business),
        label: Text(_saving ? 'Đang tạo...' : 'Tạo kho'),
      ),
    ],
  );

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.service.createLevel2Warehouse(
        name: _name.text,
        address: _address.text,
        province: _province!,
        ward: _ward!,
        phone: _phone.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on WarehouseManagerException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: AppColors.error,
        ),
      );
      setState(() => _saving = false);
    }
  }
}

class _Account extends StatelessWidget {
  const _Account({
    required this.data,
    required this.warehouses,
    required this.selectedWarehouseId,
    required this.onSelectWarehouse,
    required this.onRefresh,
    required this.onLogout,
  });

  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> warehouses;
  final int? selectedWarehouseId;
  final ValueChanged<int> onSelectWarehouse;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLogout;

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'QL';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _copyText(
    BuildContext context,
    String label,
    String value,
  ) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value.trim()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã sao chép $label'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất tài khoản'),
        content: const Text(
          'Bạn có chắc muốn đăng xuất khỏi tài khoản quản lý kho?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onLogout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final profile = CustomerAuthService.currentEmployee ?? const {};
    final managerName =
        '${data['quan_ly_ten'] ?? profile['ho_ten'] ?? 'Quản lý kho'}'.trim();
    final phone = '${profile['so_dien_thoai'] ?? ''}'.trim();
    final email = '${profile['email'] ?? ''}'.trim();
    final warehouseName = '${data['ten_kho'] ?? 'Chưa cập nhật kho'}'.trim();
    final warehouseCode = '${data['ma_kho'] ?? ''}'.trim();
    final warehouseLevel = data['cap_kho'];
    final address = '${data['dia_chi'] ?? 'Chưa cập nhật địa chỉ'}'.trim();

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 820;
          final horizontalPadding = desktop ? 28.0 : 16.0;

          final profileSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Hero Profile Card
              Container(
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryShadow,
                      blurRadius: 22,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -36,
                        top: -36,
                        child: Container(
                          width: 148,
                          height: 148,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(22),
                        child: Row(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 68,
                                  height: 68,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.22),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.85,
                                      ),
                                      width: 2.5,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _initials(managerName),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 2,
                                  bottom: 2,
                                  child: Container(
                                    width: 16,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF69F0AE),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.primary,
                                        width: 2.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    managerName.isEmpty
                                        ? 'Quản lý kho'
                                        : managerName,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      _ManagerHeroChip(
                                        icon: Icons.manage_accounts_rounded,
                                        label: warehouseLevel == null
                                            ? 'Quản lý kho'
                                            : 'Quản lý kho cấp $warehouseLevel',
                                      ),
                                      if (warehouses.length > 1)
                                        _ManagerHeroChip(
                                          icon: Icons.account_tree_outlined,
                                          label:
                                              '${warehouses.length} kho phụ trách',
                                        ),
                                    ],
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
              ),
              if (phone.isNotEmpty || email.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'Thông tin liên hệ',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      if (phone.isNotEmpty)
                        _ManagerInfoTile(
                          icon: Icons.phone_outlined,
                          iconColor: AppColors.success,
                          iconBackground: AppColors.success.withValues(
                            alpha: 0.12,
                          ),
                          label: 'Số điện thoại',
                          value: phone,
                          trailing: IconButton(
                            tooltip: 'Sao chép số điện thoại',
                            onPressed: () =>
                                _copyText(context, 'số điện thoại', phone),
                            icon: Icon(
                              Icons.copy_rounded,
                              size: 18,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (phone.isNotEmpty && email.isNotEmpty)
                        Divider(
                          height: 1,
                          indent: 68,
                          color: colors.outlineVariant.withValues(alpha: 0.7),
                        ),
                      if (email.isNotEmpty)
                        _ManagerInfoTile(
                          icon: Icons.email_outlined,
                          iconColor: AppColors.secondary,
                          iconBackground: AppColors.secondary.withValues(
                            alpha: 0.14,
                          ),
                          label: 'Email công việc',
                          value: email,
                          trailing: IconButton(
                            tooltip: 'Sao chép email',
                            onPressed: () => _copyText(context, 'email', email),
                            icon: Icon(
                              Icons.copy_rounded,
                              size: 18,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              const AccountSettingsCard(),
              const SizedBox(height: 20),
              SizedBox(
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: () => _confirmLogout(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    backgroundColor: AppColors.error.withValues(alpha: 0.06),
                    side: BorderSide(
                      color: AppColors.error.withValues(alpha: 0.35),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text(
                    'Đăng xuất',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          );

          final warehouseSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Kho đang quản lý',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (warehouseCode.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary10,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        warehouseLevel == null
                            ? warehouseCode
                            : '$warehouseCode • Cấp $warehouseLevel',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  children: [
                    _ManagerInfoTile(
                      icon: Icons.warehouse_rounded,
                      iconColor: AppColors.primary,
                      iconBackground: AppColors.primary10,
                      label: 'Tên kho',
                      value: warehouseName,
                    ),
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                    _ManagerInfoTile(
                      icon: Icons.location_on_outlined,
                      iconColor: AppColors.info,
                      iconBackground: AppColors.info.withValues(alpha: 0.12),
                      label: 'Địa chỉ',
                      value: address,
                    ),
                  ],
                ),
              ),
              if (warehouses.length > 1) ...[
                const SizedBox(height: 20),
                Text(
                  'Danh sách kho trong phạm vi (${warehouses.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < warehouses.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 64,
                            color: colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                        Builder(
                          builder: (_) {
                            final w = warehouses[i];
                            final wid = (w['id'] as num).toInt();
                            final active = wid == selectedWarehouseId;
                            return ListTile(
                              onTap: () => onSelectWarehouse(wid),
                              leading: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: active
                                      ? AppColors.primary
                                      : AppColors.primary10,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  Icons.warehouse_rounded,
                                  size: 19,
                                  color: active
                                      ? Colors.white
                                      : AppColors.primary,
                                ),
                              ),
                              title: Text(
                                '${w['ten_kho'] ?? ''}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: active
                                      ? AppColors.primary
                                      : colors.onSurface,
                                ),
                              ),
                              subtitle: Text(
                                'Kho cấp ${w['cap_kho'] ?? ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              trailing: active
                                  ? const Icon(
                                      Icons.check_circle_rounded,
                                      color: AppColors.primary,
                                    )
                                  : Icon(
                                      Icons.chevron_right_rounded,
                                      color: colors.onSurfaceVariant,
                                    ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              20,
              horizontalPadding,
              32,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: desktop ? 1120 : 720),
                  child: desktop
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: profileSection),
                            const SizedBox(width: 24),
                            Expanded(flex: 6, child: warehouseSection),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            profileSection,
                            const SizedBox(height: 20),
                            warehouseSection,
                          ],
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ManagerInfoTile extends StatelessWidget {
  const _ManagerInfoTile({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.label,
    required this.value,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
