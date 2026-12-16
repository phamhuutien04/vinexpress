import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../services/admin_service.dart';
import '../../services/customer_auth_service.dart';
import '../../services/support_chat_service.dart';
import '../../widgets/address_input.dart';
import '../../widgets/evidence_image_dialog.dart';
import '../../widgets/violation_sheets.dart';
import '../auth/login_screen.dart';
import 'admin_authenticator_settings_screen.dart';
import 'widgets/admin_design.dart';
import 'widgets/admin_portal_layout.dart';
import 'widgets/admin_saas_tables.dart';
import 'widgets/admin_support_chat_view.dart';
import 'widgets/admin_vip_charts.dart';

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  final _service = AdminService();
  final _supportService = SupportChatService();
  int _selected = 9;
  bool _loading = true;
  String? _error;
  int _unreadSupportCount = 0;
  RealtimeChannel? _supportChannel;
  Timer? _supportTimer;
  Map<String, dynamic> _overview = {};
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _warehouses = [];
  List<Map<String, dynamic>> _regions = [];
  List<Map<String, dynamic>> _walletRequests = [];
  List<Map<String, dynamic>> _topUpRequests = [];
  List<Map<String, dynamic>> _wallets = [];
  List<Map<String, dynamic>> _vouchers = [];
  List<Map<String, dynamic>> _transportIncidents = [];
  List<Map<String, dynamic>> _ratings = [];
  Map<String, dynamic> _shippingFeeConfig = const {
    'phi_xe_may_moi_km': 5000,
    'phi_xe_tai': 30000,
    'phi_moi_kg': 3000,
    'phan_tram_san': 20,
  };
  int? _selectedWarehouseId;
  Map<String, dynamic>? _selectedWarehouseStats;
  bool _loadingWarehouseStats = false;
  String? _warehouseStatsError;

  static const _titles = [
    'Tổng quan',
    'Nhân viên',
    'Khách hàng',
    'Đơn hàng hệ thống',
    'Kho hàng',
    'Yêu cầu rút tiền',
    'Báo cáo sự cố',
    'Đánh giá',
    'Cài đặt bảo mật',
    'Quản lý và xét duyệt',
    'Lịch sử nạp tiền',
    'Giao dịch ví',
    'Ví điện tử',
    'Voucher giảm giá',
    'Hỗ trợ CSKH',
    'Điểm vi phạm',
  ];

  @override
  void initState() {
    super.initState();
    _loadAll();
    _refreshSupportUnread();
    _supportChannel = _supportService.subscribeThread(
      userAuthId: '',
      onChanged: _refreshSupportUnread,
    );
    _supportTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _refreshSupportUnread(),
    );
  }

  @override
  void dispose() {
    _supportTimer?.cancel();
    if (_supportChannel != null) {
      Supabase.instance.client.removeChannel(_supportChannel!);
    }
    super.dispose();
  }

  Future<void> _refreshSupportUnread() async {
    final count = await _supportService.getAdminUnreadCount();
    if (!mounted || count == _unreadSupportCount) return;
    setState(() => _unreadSupportCount = count);
  }

  Future<void> _loadAll({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await Future.wait([
        _service.getOverview(),
        _service.getEmployees(),
        _service.getCustomers(),
        _service.getOrders(),
        _service.getWarehouses(),
        _service.getRegions(),
        _service.getWalletRequests(type: 'RUT_TIEN'),
        _service.getTransportIncidents(),
        _service.getShippingFeeConfig(),
        _service.getRatings(),
        _service.getWalletRequests(type: 'NAP_TIEN').catchError(
          (_) => <Map<String, dynamic>>[],
        ),
        _service.getVouchers(),
      ]);
      if (!mounted) return;
      final loadedWarehouses = result[4] as List<Map<String, dynamic>>;
      final loadedEmployees = result[1] as List<Map<String, dynamic>>;
      final validWarehouseIds = loadedWarehouses
          .map((w) => (w['id'] as num?)?.toInt())
          .whereType<int>()
          .toSet();
      final activeWhId =
          _selectedWarehouseId != null &&
              validWarehouseIds.contains(_selectedWarehouseId)
          ? _selectedWarehouseId
          : null;
      final loadedTopUps = result[10] as List<Map<String, dynamic>>;
      final loadedWithdrawals = result[6] as List<Map<String, dynamic>>;
      final loadedCustomers = result[2] as List<Map<String, dynamic>>;
      final loadedWallets = await _service.getWallets(
        customers: loadedCustomers,
        employees: loadedEmployees,
        walletRequests: [...loadedTopUps, ...loadedWithdrawals],
      );
      if (!mounted) return;
      setState(() {
        _overview = result[0] as Map<String, dynamic>;
        _employees = loadedEmployees;
        _customers = loadedCustomers;
        _orders = result[3] as List<Map<String, dynamic>>;
        _warehouses = loadedWarehouses;
        _regions = result[5] as List<Map<String, dynamic>>;
        _walletRequests = loadedWithdrawals;
        _transportIncidents = result[7] as List<Map<String, dynamic>>;
        _shippingFeeConfig = result[8] as Map<String, dynamic>;
        _ratings = result[9] as List<Map<String, dynamic>>;
        _topUpRequests = loadedTopUps;
        _wallets = loadedWallets;
        _vouchers = result[11] as List<Map<String, dynamic>>;
        _selectedWarehouseId = activeWhId;
        if (activeWhId == null) {
          _selectedWarehouseStats = null;
          _warehouseStatsError = null;
        }
      });
      if (activeWhId != null) {
        await _selectOverviewWarehouse(activeWhId);
      }
    } on AdminServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectOverviewWarehouse(int? warehouseId) async {
    if (warehouseId == null) {
      setState(() {
        _selectedWarehouseId = null;
        _selectedWarehouseStats = null;
        _loadingWarehouseStats = false;
        _warehouseStatsError = null;
      });
      return;
    }

    setState(() {
      _selectedWarehouseId = warehouseId;
      _loadingWarehouseStats = true;
      _warehouseStatsError = null;
    });
    try {
      final stats = await _service.getWarehouseStats(
        warehouseId,
        fallbackEmployees: _employees,
      );
      if (!mounted || _selectedWarehouseId != warehouseId) return;
      setState(() {
        _selectedWarehouseStats = stats;
        _warehouseStatsError = null;
      });
    } on AdminServiceException catch (error) {
      if (!mounted || _selectedWarehouseId != warehouseId) return;
      setState(() => _warehouseStatsError = error.message);
    } catch (_) {
      if (!mounted || _selectedWarehouseId != warehouseId) return;
      setState(() => _warehouseStatsError = 'Không thể tải thống kê của kho này.');
    } finally {
      if (mounted && _selectedWarehouseId == warehouseId) {
        setState(() => _loadingWarehouseStats = false);
      }
    }
  }

  final _scaffoldKey = GlobalKey<ScaffoldState>();

  int get _pendingEmployeesCount {
    final fromOverview = (_overview['nhan_vien_cho_duyet'] as num?)?.toInt();
    if (fromOverview != null) return fromOverview;
    return _employees
        .where((item) => item['trang_thai_duyet'] == 'CHO_DUYET')
        .length;
  }

  int get _pendingWalletsCount => _walletRequests
      .where((item) => item['trang_thai'] == 'CHO_DUYET')
      .length;

  int get _pendingIncidentsCount => _transportIncidents
      .where((item) => item['trang_thai'] == 'CHO_DUYET')
      .length;

  Map<int, int> get _sidebarBadges => {
    if (_pendingEmployeesCount > 0) 1: _pendingEmployeesCount,
    if (_pendingWalletsCount > 0) 5: _pendingWalletsCount,
    if (_pendingIncidentsCount > 0) 6: _pendingIncidentsCount,
    if (_pendingEmployeesCount + _pendingWalletsCount + _pendingIncidentsCount >
        0)
      9:
          _pendingEmployeesCount +
          _pendingWalletsCount +
          _pendingIncidentsCount,
    if (_unreadSupportCount > 0) 14: _unreadSupportCount,
  };

  int get _mobileNavIndex => switch (_selected) {
    0 => 0,
    3 => 1,
    5 => 2,
    6 => 3,
    _ => 4,
  };

  void _onMobileNavSelected(int navIndex) {
    switch (navIndex) {
      case 0:
        setState(() => _selected = 0);
      case 1:
        setState(() => _selected = 3);
      case 2:
        setState(() => _selected = 5);
      case 3:
        setState(() => _selected = 6);
      default:
        setState(() => _selected = 9);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 900;
        final wide = constraints.maxWidth >= 1180;
        final colors = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final adminName =
            CustomerAuthService.currentEmployee?['ho_ten'] as String? ??
            'Quản trị viên';

        final canvasBg = isDark
            ? const Color(0xFF0B1120)
            : const Color(0xFFF5F7FA);

        final pageScaffold = Scaffold(
          key: _scaffoldKey,
          backgroundColor: canvasBg,
          drawer: desktop
              ? null
              : Drawer(
                  width: 260,
                  backgroundColor: isDark
                      ? const Color(0xFF0F172A)
                      : Colors.white,
                  child: SafeArea(
                    child: AdminCleanSidebar(
                      selectedIndex: _selected,
                      expanded: true,
                      badges: _sidebarBadges,
                      adminName: adminName,
                      onDestinationSelected: (value) {
                        Navigator.of(context).pop();
                        setState(() => _selected = value);
                      },
                      onLogout: () {
                        Navigator.of(context).pop();
                        _confirmLogout();
                      },
                    ),
                  ),
                ),
          appBar: desktop && _selected == 9
              ? null
              : AppBar(
                  toolbarHeight: 68,
                  backgroundColor: isDark
                      ? const Color(0xFF0F172A)
                      : Colors.white,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  automaticallyImplyLeading: false,
                  leading: AdminCleanSidebar.hubSubTabs.contains(_selected)
                      ? IconButton(
                          tooltip: 'Quay lại Quản lý và xét duyệt',
                          onPressed: () => setState(() => _selected = 9),
                          icon: const Icon(Icons.arrow_back_rounded),
                        )
                      : (desktop
                            ? null
                            : IconButton(
                                tooltip: 'Mở danh mục quản trị',
                                onPressed: () =>
                                    _scaffoldKey.currentState?.openDrawer(),
                                icon: const Icon(Icons.menu_rounded),
                              )),
                  titleSpacing:
                      desktop && !AdminCleanSidebar.hubSubTabs.contains(_selected)
                      ? 28
                      : 6,
                  bottom: PreferredSize(
                    preferredSize: const Size.fromHeight(1),
                    child: Divider(
                      height: 1,
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFE5E7EB),
                    ),
                  ),
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _titles[_selected],
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Text(
                        'VinExpress · Quản trị hệ thống',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    if (wide)
                      const Padding(
                        padding: EdgeInsets.only(right: 12),
                        child: AdminBadgePill(
                          label: 'Hệ thống trực tuyến',
                          color: AppColors.primary,
                          showDot: true,
                        ),
                      ),
                    if (!desktop)
                      IconButton(
                        tooltip: 'Đăng xuất',
                        onPressed: _confirmLogout,
                        icon: const Icon(Icons.logout_rounded),
                      ),
                    SizedBox(width: desktop ? 16 : 6),
                  ],
                ),
          body: _body(),
          floatingActionButton: switch (_selected) {
            1 => FloatingActionButton.extended(
              onPressed: _showCreateEmployee,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text(
                'Tạo nhân viên',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            4 => FloatingActionButton.extended(
              onPressed: _showCreateWarehouse,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_business_rounded),
              label: const Text(
                'Thêm kho',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            _ => null,
          },
          bottomNavigationBar: desktop
              ? null
              : NavigationBar(
                  height: 68,
                  backgroundColor: colors.surface,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor: AppColors.primary.withValues(alpha: 0.14),
                  selectedIndex: _mobileNavIndex,
                  onDestinationSelected: _onMobileNavSelected,
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.dashboard_outlined),
                      selectedIcon: Icon(
                        Icons.dashboard_rounded,
                        color: AppColors.primary,
                      ),
                      label: 'Tổng quan',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.local_shipping_outlined),
                      selectedIcon: Icon(
                        Icons.local_shipping_rounded,
                        color: AppColors.primary,
                      ),
                      label: 'Đơn hàng',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: _pendingWalletsCount > 0,
                        label: Text('$_pendingWalletsCount'),
                        child: const Icon(
                          Icons.account_balance_wallet_outlined,
                        ),
                      ),
                      selectedIcon: Badge(
                        isLabelVisible: _pendingWalletsCount > 0,
                        label: Text('$_pendingWalletsCount'),
                        child: const Icon(
                          Icons.account_balance_wallet_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                      label: 'Duyệt ví',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: _pendingIncidentsCount > 0,
                        label: Text('$_pendingIncidentsCount'),
                        child: const Icon(Icons.report_problem_outlined),
                      ),
                      selectedIcon: Badge(
                        isLabelVisible: _pendingIncidentsCount > 0,
                        label: Text('$_pendingIncidentsCount'),
                        child: const Icon(
                          Icons.report_problem_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                      label: 'Sự cố',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.grid_view_rounded),
                      selectedIcon: Icon(
                        Icons.grid_view_rounded,
                        color: AppColors.primary,
                      ),
                      label: 'Quản lý',
                    ),
                  ],
                ),
        );
        if (!desktop) return pageScaffold;
        final expanded = constraints.maxWidth >= 1160;
        return Scaffold(
          backgroundColor: canvasBg,
          body: SafeArea(
            child: Row(
              children: [
                AdminCleanSidebar(
                  selectedIndex: _selected,
                  expanded: expanded,
                  badges: _sidebarBadges,
                  adminName: adminName,
                  onDestinationSelected: (value) =>
                      setState(() => _selected = value),
                  onLogout: _confirmLogout,
                ),
                Expanded(child: pageScaffold),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _body() {
    if (_loading) return const AdminLoadingSkeleton();
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: AdminEmptyState(
          icon: Icons.admin_panel_settings_outlined,
          title: 'Không thể tải dữ liệu quản trị',
          message: _error!,
          accentColor: AppColors.error,
          actionLabel: 'Tải lại dữ liệu',
          onAction: _loadAll,
        ),
      );
    }
    return switch (_selected) {
      0 => _AdminOverview(
        data: _overview,
        orders: _orders,
        employees: _employees,
        warehouses: _warehouses,
        walletRequests: _walletRequests,
        transportIncidents: _transportIncidents,
        ratings: _ratings,
        shippingFeeConfig: _shippingFeeConfig,
        selectedWarehouseId: _selectedWarehouseId,
        warehouseStats: _selectedWarehouseStats,
        loadingWarehouseStats: _loadingWarehouseStats,
        warehouseStatsError: _warehouseStatsError,
        onSelectWarehouse: _selectOverviewWarehouse,
        onRefresh: _loadAll,
        onEditCommission: _showShipperCommissionDialog,
        onNavigateTab: (tab) => setState(() => _selected = tab),
      ),
      1 => AdminEmployeesTable(employees: _employees, onAction: _updateEmployee),
      2 => AdminCustomersTable(
        customers: _customers,
        onToggleLock: _toggleCustomerLock,
      ),
      3 => _OrderList(orders: _orders, service: _service),
      4 => AdminWarehousesTable(
        warehouses: _warehouses,
        employees: _employees,
        onOpenInOverview: (warehouseId) {
          setState(() => _selected = 0);
          _selectOverviewWarehouse(warehouseId);
        },
      ),
      5 => _WalletRequestList(
        requests: _walletRequests,
        onProcess: _processWalletRequest,
        onRefresh: _loadAll,
      ),
      6 => _TransportIncidentList(
        incidents: _transportIncidents,
        onProcess: _processTransportIncident,
        onRefresh: _loadAll,
      ),
      7 => AdminRatingsTable(ratings: _ratings),
      9 => AdminManagementHub(
        employeesCount: _employees.length,
        customersCount: _customers.length,
        warehousesCount: _warehouses.length,
        pendingWalletsCount: _pendingWalletsCount,
        pendingIncidentsCount: _pendingIncidentsCount,
        ordersCount: _orders.length,
        vouchersCount: _vouchers.length,
        onNavigateTab: (tab) => setState(() => _selected = tab),
        onEditCommission: _showShipperCommissionDialog,
      ),
      10 => AdminFinanceView(
        topUpRequests: _topUpRequests,
        withdrawalRequests: _walletRequests,
        topUpOnly: true,
      ),
      11 => AdminFinanceView(
        topUpRequests: _topUpRequests,
        withdrawalRequests: _walletRequests,
        topUpOnly: false,
      ),
      12 => AdminWalletsView(
        wallets: _wallets,
        topUpRequests: _topUpRequests,
        withdrawalRequests: _walletRequests,
      ),
      13 => AdminVouchersTable(
        vouchers: _vouchers,
        onCreate: () => _showVoucherDialog(),
        onEdit: (v) => _showVoucherDialog(existing: v),
        onToggle: _toggleVoucher,
        onDelete: _deleteVoucher,
      ),
      14 => AdminSupportChatView(onThreadsChanged: _refreshSupportUnread),
      15 => AdminViolationsView(
        employees: _employees,
        onOpenEmployee: (emp) => _updateEmployee(emp, 'violations'),
        onChanged: () => _loadAll(silent: true),
      ),
      _ => const AdminAuthenticatorSettingsScreen(),
    };
  }

  Future<void> _showShipperCommissionDialog() async {
    String initial(String key) {
      final value = (_shippingFeeConfig[key] as num?)?.toDouble() ?? 0;
      return value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
    }

    final motorcycle = TextEditingController(
      text: initial('phi_xe_may_moi_km'),
    );
    final truck = TextEditingController(text: initial('phi_xe_tai'));
    final kilogram = TextEditingController(text: initial('phi_moi_kg'));
    final commission = TextEditingController(text: initial('phan_tram_san'));
    final result = await showDialog<Map<String, double>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cấu hình phí vận chuyển'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Dùng để tính giá đơn và thu nhập shipper cho các đơn mới.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: motorcycle,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Phí xe máy mỗi km',
                  suffixText: 'đ',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: truck,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Phí xe tải',
                  suffixText: 'đ',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: kilogram,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Phí mỗi kg',
                  suffixText: 'đ/kg',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: commission,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Phần trăm sàn',
                  suffixText: '%',
                  helperText:
                      'Từ 0 đến 100, áp dụng khi ghi nhận lương shipper.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              double? parse(TextEditingController controller) =>
                  double.tryParse(controller.text.trim().replaceAll(',', '.'));
              final m = parse(motorcycle);
              final t = parse(truck);
              final k = parse(kilogram);
              final c = parse(commission);
              if (m != null &&
                  m >= 0 &&
                  t != null &&
                  t >= 0 &&
                  k != null &&
                  k >= 0 &&
                  c != null &&
                  c >= 0 &&
                  c <= 100) {
                Navigator.pop(dialogContext, {'m': m, 't': t, 'k': k, 'c': c});
              }
            },
            child: const Text('Lưu cấu hình'),
          ),
        ],
      ),
    );
    motorcycle.dispose();
    truck.dispose();
    kilogram.dispose();
    commission.dispose();
    if (result == null) return;
    try {
      await _service.updateShippingFeeConfig(
        motorcyclePerKm: result['m']!,
        truckFee: result['t']!,
        pricePerKg: result['k']!,
        platformPercent: result['c']!,
      );
      await _loadAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã cập nhật cấu hình phí vận chuyển.')),
        );
      }
    } on AdminServiceException catch (error) {
      if (mounted) _showError(error.message);
    }
  }

  Future<void> _processTransportIncident(
    Map<String, dynamic> incident,
    String action,
  ) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          action == 'DUYET' ? 'Duyệt báo cáo sự cố' : 'Từ chối báo cáo',
        ),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: action == 'DUYET'
                ? 'Ghi chú xử lý (không bắt buộc)'
                : 'Lý do từ chối',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: action == 'TU_CHOI'
                ? FilledButton.styleFrom(backgroundColor: AppColors.error)
                : null,
            child: Text(
              action == 'DUYET' ? 'Duyệt báo cáo' : 'Xác nhận từ chối',
            ),
          ),
        ],
      ),
    );
    final note = controller.text;
    controller.dispose();
    if (confirmed != true) return;
    if (action == 'TU_CHOI' && note.trim().isEmpty) {
      _showError('Vui lòng nhập lý do từ chối.');
      return;
    }
    try {
      await _service.processTransportIncident(
        incidentId: (incident['id'] as num).toInt(),
        action: action,
        note: note,
      );
      await _loadAll();
    } on AdminServiceException catch (error) {
      if (mounted) _showError(error.message);
    }
  }

  Future<void> _processWalletRequest(
    Map<String, dynamic> request,
    String action,
  ) async {
    final requestId = (request['id'] as num).toInt();
    String? reason;
    if (action == 'TU_CHOI') {
      final controller = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Từ chối yêu cầu'),
          content: TextField(
            controller: controller,
            autofocus: true,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Lý do từ chối',
              hintText: 'Nhập lý do để người dùng biết',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Đóng'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isNotEmpty) Navigator.pop(dialogContext, value);
              },
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              child: const Text('Xác nhận từ chối'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (reason == null) return;
    } else {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            request['loai'] == 'NAP_TIEN' ? 'Duyệt nạp tiền' : 'Duyệt rút tiền',
          ),
          content: Text(
            'Xác nhận duyệt ${_money(request['so_tien'])} cho '
            '${request['chu_vi']}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Duyệt yêu cầu'),
            ),
          ],
        ),
      );
      if (accepted != true) return;
    }

    try {
      await _service.processWalletRequest(
        requestId: requestId,
        action: action,
        rejectionReason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            action == 'DUYET'
                ? 'Đã duyệt yêu cầu #$requestId'
                : 'Đã từ chối yêu cầu #$requestId',
          ),
        ),
      );
      await _loadAll();
    } on AdminServiceException catch (error) {
      if (mounted) _showError(error.message);
    }
  }

  Future<void> _updateEmployee(
    Map<String, dynamic> employee,
    String action,
  ) async {
    final empId = (employee['id'] as num?)?.toInt();
    if (empId == null) return;
    final previousEmployees = _employees
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    // Cập nhật trạng thái tức thì trên giao diện (không giật / không hiện skeleton)
    if (action == 'violations') {
      await showAdminEmployeeViolationsSheet(
        context,
        employeeId: empId,
        employeeName: '${employee['ho_ten'] ?? 'Nhân viên'}',
        onChanged: () => unawaited(_loadAll(silent: true)),
      );
      return;
    }

    setState(() {
      _employees = _employees.map((e) {
        if ((e['id'] as num?)?.toInt() != empId) return e;
        final updated = Map<String, dynamic>.from(e);
        switch (action) {
          case 'approve':
            updated['trang_thai_duyet'] = 'DA_DUYET';
          case 'reject':
            updated['trang_thai_duyet'] = 'TU_CHOI';
          case 'lock':
            updated['trang_thai'] = 'TAM_KHOA';
          case 'unlock':
            updated['trang_thai'] = 'HOAT_DONG';
        }
        return updated;
      }).toList();
    });

    try {
      switch (action) {
        case 'approve':
          await _service.updateEmployee(
            employeeId: empId,
            approvalStatus: 'DA_DUYET',
          );
          break;
        case 'reject':
          await _service.updateEmployee(
            employeeId: empId,
            approvalStatus: 'TU_CHOI',
          );
          break;
        case 'lock':
          await _service.updateEmployee(
            employeeId: empId,
            accountStatus: 'TAM_KHOA',
          );
          break;
        case 'unlock':
          await _service.updateEmployee(
            employeeId: empId,
            accountStatus: 'HOAT_DONG',
          );
          break;
      }
      await _loadAll(silent: true);
    } on AdminServiceException catch (error) {
      if (mounted) {
        setState(() => _employees = previousEmployees);
        _showError(error.message);
      }
    }
  }

  Future<void> _toggleCustomerLock(
    Map<String, dynamic> customer,
    bool active,
  ) async {
    final customerId = (customer['id'] as num?)?.toInt();
    if (customerId == null) return;
    final nextStatus = active ? 'HOAT_DONG' : 'TAM_KHOA';
    final previousCustomers = _customers
        .map((c) => Map<String, dynamic>.from(c))
        .toList();

    setState(() {
      _customers = _customers.map((c) {
        if ((c['id'] as num?)?.toInt() != customerId) return c;
        final updated = Map<String, dynamic>.from(c);
        updated['trang_thai'] = nextStatus;
        return updated;
      }).toList();
    });

    try {
      await _service.updateCustomerStatus(
        customerId: customerId,
        accountStatus: nextStatus,
      );
      await _loadAll(silent: true);
    } on AdminServiceException catch (error) {
      if (mounted) {
        setState(() => _customers = previousCustomers);
        _showError(error.message);
      }
    }
  }

  Future<void> _toggleVoucher(Map<String, dynamic> voucher, bool active) async {
    final id = (voucher['id'] as num?)?.toInt();
    if (id == null) return;
    final previous = _vouchers
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    setState(() {
      _vouchers = _vouchers.map((e) {
        if ((e['id'] as num?)?.toInt() != id) return e;
        return {...e, 'dang_hoat_dong': active};
      }).toList();
    });
    try {
      await _service.toggleVoucher(voucherId: id, active: active);
      await _loadAll(silent: true);
    } on AdminServiceException catch (error) {
      if (mounted) {
        setState(() => _vouchers = previous);
        _showError(error.message);
      }
    }
  }

  Future<void> _deleteVoucher(Map<String, dynamic> voucher) async {
    final id = (voucher['id'] as num?)?.toInt();
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa voucher?'),
        content: Text(
          'Bạn có chắc muốn xóa mã "${voucher['ma_voucher']}" không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _service.deleteVoucher(id);
      await _loadAll(silent: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã xóa voucher giảm giá.')),
        );
      }
    } on AdminServiceException catch (error) {
      if (mounted) _showError(error.message);
    }
  }

  Future<void> _showVoucherDialog({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final codeCtrl = TextEditingController(
      text: '${existing?['ma_voucher'] ?? ''}',
    );
    final nameCtrl = TextEditingController(
      text: '${existing?['ten_voucher'] ?? ''}',
    );
    final pctCtrl = TextEditingController(
      text: existing?['phan_tram_giam'] == null
          ? '10'
          : '${existing!['phan_tram_giam']}',
    );
    final maxCapCtrl = TextEditingController(
      text: existing?['giam_toi_da'] == null
          ? ''
          : '${(existing!['giam_toi_da'] as num).round()}',
    );
    final minFeeCtrl = TextEditingController(
      text: existing?['don_toi_thieu'] == null
          ? '0'
          : '${(existing!['don_toi_thieu'] as num).round()}',
    );
    final limitCtrl = TextEditingController(
      text: existing?['so_luong_toi_da'] == null
          ? ''
          : '${existing!['so_luong_toi_da']}',
    );
    var active = existing?['dang_hoat_dong'] as bool? ?? true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isEdit ? 'Chỉnh sửa voucher %' : 'Tạo voucher giảm giá %'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Mã voucher (VD: GIAM10, VIN20)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tên chương trình ưu đãi',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pctCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Phần trăm giảm (%) — từ 1 đến 100',
                      suffixText: '%',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: maxCapCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Giảm tối đa (đ, để trống nếu không giới hạn)',
                      suffixText: 'đ',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: minFeeCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Cước đơn tối thiểu (đ)',
                      suffixText: 'đ',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: limitCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Giới hạn lượt dùng (để trống = không giới hạn)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Kích hoạt voucher ngay'),
                    value: active,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) => setDialogState(() => active = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () async {
                final code = codeCtrl.text.trim().toUpperCase();
                final name = nameCtrl.text.trim();
                final pct = double.tryParse(pctCtrl.text.trim().replaceAll(',', '.'));
                final maxCap = maxCapCtrl.text.trim().isEmpty
                    ? null
                    : double.tryParse(maxCapCtrl.text.trim());
                final minFee = double.tryParse(minFeeCtrl.text.trim()) ?? 0;
                final limit = limitCtrl.text.trim().isEmpty
                    ? null
                    : int.tryParse(limitCtrl.text.trim());
                if (code.length < 3 || name.isEmpty || pct == null || pct <= 0 || pct > 100) {
                  _showError('Nhập mã >= 3 ký tự, tên voucher và % giảm từ 1–100%.');
                  return;
                }
                try {
                  await _service.saveVoucher(
                    id: (existing?['id'] as num?)?.toInt(),
                    code: code,
                    name: name,
                    percent: pct,
                    maxDiscount: maxCap,
                    minOrderFee: minFee,
                    maxUsage: limit,
                    active: active,
                  );
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } on AdminServiceException catch (error) {
                  if (mounted) _showError(error.message);
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: Text(isEdit ? 'Lưu thay đổi' : 'Tạo voucher'),
            ),
          ],
        ),
      ),
    );
    codeCtrl.dispose();
    nameCtrl.dispose();
    pctCtrl.dispose();
    maxCapCtrl.dispose();
    minFeeCtrl.dispose();
    limitCtrl.dispose();
    if (saved == true) {
      await _loadAll(silent: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEdit ? 'Đã cập nhật voucher.' : 'Đã tạo voucher giảm giá mới.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _showCreateEmployee() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateEmployeeDialog(
        service: _service,
        warehouses: _warehouses,
        regions: _regions,
      ),
    );
    if (created == true) await _loadAll();
  }

  Future<void> _showCreateWarehouse() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _CreateWarehouseDialog(service: _service, warehouses: _warehouses),
    );
    if (created == true) await _loadAll();
  }

  Future<void> _logout() async {
    await CustomerAuthService().logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(
          Icons.logout_rounded,
          color: Theme.of(dialogContext).colorScheme.error,
        ),
        title: const Text('Đăng xuất khỏi hệ thống?'),
        content: const Text(
          'Bạn sẽ cần đăng nhập lại để tiếp tục quản trị VinExpress.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Ở lại'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Đăng xuất'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) await _logout();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }
}

class _AdminOverview extends StatelessWidget {
  const _AdminOverview({
    required this.data,
    required this.orders,
    required this.employees,
    required this.warehouses,
    required this.walletRequests,
    required this.transportIncidents,
    required this.ratings,
    required this.shippingFeeConfig,
    required this.selectedWarehouseId,
    required this.warehouseStats,
    required this.loadingWarehouseStats,
    required this.warehouseStatsError,
    required this.onSelectWarehouse,
    required this.onRefresh,
    required this.onEditCommission,
    required this.onNavigateTab,
  });

  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> warehouses;
  final List<Map<String, dynamic>> walletRequests;
  final List<Map<String, dynamic>> transportIncidents;
  final List<Map<String, dynamic>> ratings;
  final Map<String, dynamic> shippingFeeConfig;
  final int? selectedWarehouseId;
  final Map<String, dynamic>? warehouseStats;
  final bool loadingWarehouseStats;
  final String? warehouseStatsError;
  final ValueChanged<int?> onSelectWarehouse;
  final Future<void> Function() onRefresh;
  final VoidCallback onEditCommission;
  final ValueChanged<int> onNavigateTab;

  int _number(dynamic value) => (value as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    final name = CustomerAuthService.currentEmployee?['ho_ten'] ?? 'Admin';
    final selectedWarehouse = selectedWarehouseId == null
        ? null
        : warehouses
              .where((w) => (w['id'] as num?)?.toInt() == selectedWarehouseId)
              .firstOrNull;
    final isWarehouseMode = selectedWarehouse != null && warehouseStats != null;
    final activeData = isWarehouseMode ? warehouseStats! : data;

    final rawWarehouseOrders = warehouseStats?['don_hang'];
    final activeOrders = isWarehouseMode && rawWarehouseOrders is List
        ? rawWarehouseOrders
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
        : orders;

    final activeEmployees = selectedWarehouse == null
        ? employees
        : employees
              .where(
                (e) => (e['kho_hang_id'] as num?)?.toInt() == selectedWarehouseId,
              )
              .toList();

    final activeWarehouses = selectedWarehouse == null
        ? warehouses
        : warehouses
              .where(
                (w) =>
                    (w['id'] as num?)?.toInt() == selectedWarehouseId ||
                    (w['kho_trung_tam_id'] as num?)?.toInt() ==
                        selectedWarehouseId,
              )
              .toList();

    final pendingEmployees = selectedWarehouse == null
        ? _number(data['nhan_vien_cho_duyet'])
        : activeEmployees
              .where((e) => e['trang_thai_duyet'] == 'CHO_DUYET')
              .length;
    final pendingWallets = walletRequests
        .where((item) => item['trang_thai'] == 'CHO_DUYET')
        .length;
    final pendingIncidents = transportIncidents
        .where((item) => item['trang_thai'] == 'CHO_DUYET')
        .length;

    final waiting = _number(activeData['don_cho_lay']);
    final delivering = _number(activeData['don_dang_giao']);
    final delivered = _number(activeData['don_da_giao']);
    final totalOrders = _number(activeData['tong_don_hang']);
    final atWarehouse = _number(activeData['don_tai_kho']);
    final pendingProcessing = _number(activeData['don_cho_xu_ly']);
    final warehouseVehicles = _number(activeData['so_xe']);
    final warehouseTrips = _number(activeData['so_chuyen_xe']);
    final warehouseCod =
        (activeData['tong_cod'] as num?)?.toDouble() ?? 0;

    final failedOrCancelled = isWarehouseMode
        ? _number(activeData['don_that_bai_hoac_huy'])
        : orders.where((o) {
            final st = '${o['trang_thai'] ?? ''}';
            return st == 'DA_HUY' ||
                st == 'GIAO_HANG_THAT_BAI' ||
                st == 'HOAN_HANG';
          }).length;
    final revenue =
        (activeData['tong_doanh_thu_van_chuyen'] as num?)?.toDouble() ?? 0;
    final completionRate = totalOrders == 0
        ? 0.0
        : (delivered * 100 / totalOrders).clamp(0.0, 100.0);
    final totalAttention = pendingEmployees + pendingWallets + pendingIncidents;

    final weekSeries = buildAdminChartSeries(
      activeOrders,
      range: AdminChartRange.days7,
    );
    final orderSparkline = weekSeries.buckets
        .map((b) => b.orderCount.toDouble())
        .toList();
    final revenueSparkline = weekSeries.buckets
        .map((b) => b.revenue)
        .toList();
    final ordersDelta = weekSeries.ordersGrowthPercent;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: AdminUi.pagePadding(constraints.maxWidth, bottom: 110),
            children: [
              AdminConstrained(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _OverviewHero(
                      name: '$name',
                      revenue: revenue,
                      deliveredCount: delivered,
                      completionRate: completionRate,
                      pendingAttention: totalAttention,
                      selectedWarehouse: selectedWarehouse,
                      onEditCommission: onEditCommission,
                      onRefresh: onRefresh,
                    ),
                    const SizedBox(height: 14),
                    _WarehouseScopeBar(
                      warehouses: warehouses,
                      selectedWarehouseId: selectedWarehouseId,
                      loading: loadingWarehouseStats,
                      error: warehouseStatsError,
                      onChanged: onSelectWarehouse,
                      onRetry: selectedWarehouseId == null
                          ? null
                          : () => onSelectWarehouse(selectedWarehouseId),
                    ),
                    const SizedBox(height: 22),
                    AdminSectionHeader(
                      title: selectedWarehouse == null
                          ? 'Chỉ số tổng quan'
                          : ('${selectedWarehouse['ten_kho'] ?? ''}'
                                    .toLowerCase()
                                    .startsWith('kho ')
                                ? 'Chỉ số ${selectedWarehouse['ten_kho']}'
                                : 'Chỉ số kho ${selectedWarehouse['ten_kho']}'),
                      subtitle: selectedWarehouse == null
                          ? 'Chạm vào từng thẻ để đi thẳng tới phân hệ quản lý tương ứng'
                          : '${selectedWarehouse['ma_kho']} · ${selectedWarehouse['dia_chi']}',
                      trailing: selectedWarehouse == null
                          ? null
                          : AdminBadgePill(
                              label:
                                  'Cấp ${selectedWarehouse['cap_kho'] ?? 1}',
                              color: AppColors.primary,
                              icon: Icons.warehouse_outlined,
                            ),
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, box) {
                        final cols = box.maxWidth >= 1020
                            ? 4
                            : box.maxWidth >= 560
                            ? 2
                            : 1;
                        final kpiCards = isWarehouseMode
                            ? [
                                AdminKpiCard(
                                  label: 'Tổng đơn qua kho',
                                  value: '$totalOrders',
                                  icon: Icons.inventory_2_rounded,
                                  color: AppColors.primary,
                                  trendLabel: ordersDelta != null
                                      ? '${ordersDelta >= 0 ? '+' : ''}${ordersDelta.toStringAsFixed(0)}% tuần này'
                                      : '${weekSeries.totalOrders} đơn 7 ngày',
                                  trendPositive: ordersDelta != null
                                      ? ordersDelta >= 0
                                      : null,
                                  sparkline: orderSparkline,
                                  onTap: () => onNavigateTab(3),
                                ),
                                AdminKpiCard(
                                  label: 'Đơn đang tại kho',
                                  value: '$atWarehouse',
                                  icon: Icons.warehouse_rounded,
                                  color: AdminUi.blue,
                                  trendLabel: '$pendingProcessing chờ xử lý',
                                  sparkline: revenueSparkline,
                                  onTap: () => onNavigateTab(4),
                                ),
                                AdminKpiCard(
                                  label: 'Nhân sự & Đội xe',
                                  value: '${activeEmployees.length}',
                                  icon: Icons.badge_rounded,
                                  color: AdminUi.indigo,
                                  trendLabel:
                                      '$warehouseVehicles xe · $warehouseTrips chuyến',
                                  onTap: () => onNavigateTab(1),
                                ),
                                AdminKpiCard(
                                  label: 'Tổng COD qua kho',
                                  value: AdminUi.formatCompactMoney(
                                    warehouseCod,
                                  ),
                                  icon: Icons.payments_rounded,
                                  color: AdminUi.amber,
                                  subtitle: _money(warehouseCod),
                                ),
                              ]
                            : [
                                AdminKpiCard(
                                  label: 'Tổng đơn hàng',
                                  value: '${data['tong_don_hang'] ?? 0}',
                                  icon: Icons.inventory_2_rounded,
                                  color: AppColors.primary,
                                  trendLabel: ordersDelta != null
                                      ? '${ordersDelta >= 0 ? '+' : ''}${ordersDelta.toStringAsFixed(0)}% tuần này'
                                      : '${weekSeries.totalOrders} đơn 7 ngày',
                                  trendPositive: ordersDelta != null
                                      ? ordersDelta >= 0
                                      : null,
                                  sparkline: orderSparkline,
                                  onTap: () => onNavigateTab(3),
                                ),
                                AdminKpiCard(
                                  label: 'Khách hàng',
                                  value: '${data['tong_khach_hang'] ?? 0}',
                                  icon: Icons.groups_rounded,
                                  color: AdminUi.blue,
                                  subtitle: 'Tài khoản đã đăng ký',
                                  sparkline: revenueSparkline,
                                  onTap: () => onNavigateTab(2),
                                ),
                                AdminKpiCard(
                                  label: 'Nhân sự hệ thống',
                                  value: '${data['tong_nhan_vien'] ?? 0}',
                                  icon: Icons.badge_rounded,
                                  color: AdminUi.indigo,
                                  trendLabel: pendingEmployees > 0
                                      ? '$pendingEmployees chờ duyệt'
                                      : '${warehouses.length} kho hoạt động',
                                  onTap: () => onNavigateTab(1),
                                ),
                                AdminKpiCard(
                                  label: 'Cần xử lý ngay',
                                  value: '$totalAttention',
                                  icon: Icons.notification_important_rounded,
                                  color: totalAttention > 0
                                      ? AdminUi.amber
                                      : AppColors.success,
                                  trendLabel: totalAttention > 0
                                      ? '$pendingWallets ví · $pendingIncidents sự cố'
                                      : 'Mọi mục đã xử lý',
                                  trendPositive:
                                      totalAttention == 0 ? true : null,
                                  onTap: () => onNavigateTab(
                                    pendingWallets > 0
                                        ? 5
                                        : pendingIncidents > 0
                                        ? 6
                                        : 1,
                                  ),
                                ),
                              ];
                        return _ResponsiveGrid(
                          columns: cols,
                          spacing: 14,
                          children: kpiCards,
                        );
                      },
                    ),
                    const SizedBox(height: 28),
                    AdminSectionHeader(
                      title: selectedWarehouse == null
                          ? 'Phân tích chuyên sâu'
                          : 'Phân tích kho · ${selectedWarehouse['ten_kho']}',
                      subtitle:
                          'Di chuột hoặc chạm vào biểu đồ để xem chi tiết doanh thu, sản lượng và tỷ trọng trạng thái',
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, box) {
                        final wide = box.maxWidth >= 980;
                        final trendChart = AdminVipRevenueOrderChart(
                          key: ValueKey(
                            'trend-${selectedWarehouseId ?? 'all'}',
                          ),
                          orders: activeOrders,
                        );
                        final statusDonut = AdminVipOrderStatusDonut(
                          key: ValueKey(
                            'donut-${selectedWarehouseId ?? 'all'}',
                          ),
                          waiting: waiting,
                          delivering: delivering,
                          delivered: delivered,
                          failedOrCancelled: failedOrCancelled,
                        );
                        if (!wide) {
                          return Column(
                            children: [
                              trendChart,
                              const SizedBox(height: 16),
                              statusDonut,
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 7, child: trendChart),
                            const SizedBox(width: 16),
                            Expanded(flex: 5, child: statusDonut),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, box) {
                        final wide = box.maxWidth >= 900;
                        final ratingChart = AdminVipServiceRatingChart(
                          ratings: ratings,
                          onViewAll: () => onNavigateTab(7),
                        );
                        final networkChart = AdminVipNetworkCapacityChart(
                          employees: activeEmployees,
                          warehouses: activeWarehouses,
                          onViewEmployees: () => onNavigateTab(1),
                          onViewWarehouses: () => onNavigateTab(4),
                        );
                        if (!wide) {
                          return Column(
                            children: [
                              ratingChart,
                              const SizedBox(height: 16),
                              networkChart,
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: ratingChart),
                            const SizedBox(width: 16),
                            Expanded(child: networkChart),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 26),
                    _OperationalMetricsPanel(
                      totalOrders: totalOrders,
                      waiting: waiting,
                      delivering: delivering,
                      delivered: delivered,
                      revenue: revenue,
                    ),
                    const SizedBox(height: 18),
                    _AttentionPanel(
                      pendingEmployees: pendingEmployees,
                      pendingWallets: pendingWallets,
                      pendingIncidents: pendingIncidents,
                      waitingOrders: waiting,
                      onNavigateTab: onNavigateTab,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WarehouseScopeBar extends StatelessWidget {
  const _WarehouseScopeBar({
    required this.warehouses,
    required this.selectedWarehouseId,
    required this.loading,
    required this.error,
    required this.onChanged,
    this.onRetry,
  });

  final List<Map<String, dynamic>> warehouses;
  final int? selectedWarehouseId;
  final bool loading;
  final String? error;
  final ValueChanged<int?> onChanged;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dropdownValue = warehouses.any(
      (w) => (w['id'] as num?)?.toInt() == selectedWarehouseId,
    )
        ? selectedWarehouseId
        : null;

    return AdminSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      borderColor: selectedWarehouseId != null
          ? AppColors.primary.withValues(alpha: 0.45)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 640;
              final title = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.warehouse_rounded,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 11),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Phạm vi thống kê',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'Xem toàn hệ thống hoặc lọc riêng 1 kho',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ],
                  ),
                ],
              );

              final selector = DropdownButtonFormField<int?>(
                key: ValueKey('scope-dropdown-${dropdownValue ?? 'all'}'),
                initialValue: dropdownValue,
                isExpanded: true,
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: [
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(
                      'Toàn hệ thống (${warehouses.length} kho)',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  ...warehouses.map((w) {
                    final id = (w['id'] as num).toInt();
                    final level = (w['cap_kho'] as num?)?.toInt() ?? 1;
                    return DropdownMenuItem<int?>(
                      value: id,
                      child: Text(
                        '[Cấp $level] ${w['ten_kho']} · ${w['tinh_thanh'] ?? ''}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }),
                ],
                onChanged: onChanged,
              );

              final resetButton = selectedWarehouseId == null
                  ? null
                  : OutlinedButton.icon(
                      onPressed: () => onChanged(null),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.public_rounded, size: 17),
                      label: const Text(
                        'Toàn hệ thống',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: title),
                        if (resetButton != null) resetButton,
                      ],
                    ),
                    const SizedBox(height: 12),
                    selector,
                  ],
                );
              }
              return Row(
                children: [
                  title,
                  const SizedBox(width: 20),
                  Expanded(child: selector),
                  if (resetButton != null) ...[
                    const SizedBox(width: 10),
                    resetButton,
                  ],
                ],
              );
            },
          ),
          if (loading) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: const LinearProgressIndicator(
                minHeight: 4,
                color: AppColors.primary,
              ),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: AdminUi.coral,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    error!,
                    style: const TextStyle(
                      color: AdminUi.coral,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (onRetry != null)
                  TextButton(
                    onPressed: onRetry,
                    child: const Text('Thử lại'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ResponsiveGrid extends StatelessWidget {
  const _ResponsiveGrid({
    required this.columns,
    required this.spacing,
    required this.children,
  });

  final int columns;
  final double spacing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final slice = children.skip(i).take(columns).toList();
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                Expanded(
                  child: j < slice.length ? slice[j] : const SizedBox.shrink(),
                ),
                if (j < columns - 1) SizedBox(width: spacing),
              ],
            ],
          ),
        ),
      );
      if (i + columns < children.length) {
        rows.add(SizedBox(height: spacing));
      }
    }
    return Column(children: rows);
  }
}

class _OverviewHero extends StatelessWidget {
  const _OverviewHero({
    required this.name,
    required this.revenue,
    required this.deliveredCount,
    required this.completionRate,
    required this.pendingAttention,
    this.selectedWarehouse,
    required this.onEditCommission,
    required this.onRefresh,
  });

  final String name;
  final double revenue;
  final int deliveredCount;
  final double completionRate;
  final int pendingAttention;
  final Map<String, dynamic>? selectedWarehouse;
  final VoidCallback onEditCommission;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final averageFee = deliveredCount == 0 ? 0.0 : revenue / deliveredCount;
    final now = DateTime.now();
    final dateText =
        'Hôm nay, ${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';

    return Container(
      decoration: BoxDecoration(
        gradient: AdminUi.heroGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A2427).withValues(alpha: 0.28),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned(
              right: -46,
              top: -54,
              child: Container(
                width: 210,
                height: 210,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.primary.withValues(alpha: 0.28),
                      AppColors.primary.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: -30,
              bottom: -60,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.secondary.withValues(alpha: 0.08),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 720;
                  final greeting = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: AppColors.primary.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF64FFDA),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  selectedWarehouse == null
                                      ? 'TRUNG TÂM ĐIỀU HÀNH'
                                      : 'THỐNG KÊ KHO · ${selectedWarehouse!['ma_kho'] ?? ''}',
                                  style: const TextStyle(
                                    color: Color(0xFFA7F3E8),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.09),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              dateText,
                              style: const TextStyle(
                                color: Color(0xFFCDE7E5),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        selectedWarehouse == null
                            ? 'Xin chào, $name'
                            : '${selectedWarehouse!['ten_kho'] ?? 'Kho hàng'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        selectedWarehouse == null
                            ? 'Giám sát doanh thu vận chuyển, hiệu suất giao hàng và các yêu cầu cần phê duyệt theo thời gian thực.'
                            : '${selectedWarehouse!['dia_chi'] ?? ''} · Kho cấp ${selectedWarehouse!['cap_kho'] ?? 1}',
                        style: const TextStyle(
                          color: Color(0xFFC8E3E1),
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          _HeroQuickChip(
                            icon: Icons.verified_rounded,
                            label:
                                'Hoàn thành ${completionRate.toStringAsFixed(1)}%',
                          ),
                          _HeroQuickChip(
                            icon: pendingAttention > 0
                                ? Icons.bolt_rounded
                                : Icons.check_circle_outline_rounded,
                            label: pendingAttention > 0
                                ? '$pendingAttention việc chờ duyệt'
                                : 'Hệ thống ổn định',
                            highlight: pendingAttention > 0,
                          ),
                        ],
                      ),
                    ],
                  );

                  final revenueBlock = Container(
                    constraints: BoxConstraints(
                      minWidth: compact ? double.infinity : 272,
                    ),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.payments_rounded,
                                color: Color(0xFF64FFDA),
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 9),
                            const Text(
                              'Doanh thu đã giao',
                              style: TextStyle(
                                color: Color(0xFFCDE7E5),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _money(revenue),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.6,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$deliveredCount đơn · TB ${_money(averageFee)}/đơn',
                          style: const TextStyle(
                            color: Color(0xFF9ED5D0),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  );

                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        greeting,
                        const SizedBox(height: 18),
                        revenueBlock,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: greeting),
                      const SizedBox(width: 24),
                      revenueBlock,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroQuickChip extends StatelessWidget {
  const _HeroQuickChip({
    required this.icon,
    required this.label,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: highlight
            ? AdminUi.amber.withValues(alpha: 0.2)
            : Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight
              ? AdminUi.amber.withValues(alpha: 0.48)
              : Colors.white.withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14.5,
            color: highlight ? const Color(0xFFFFD54F) : const Color(0xFF64FFDA),
          ),
          const SizedBox(width: 6),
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
}

// ignore: unused_element
class _CommissionControl extends StatelessWidget {
  const _CommissionControl({required this.config, required this.onEdit});

  final Map<String, dynamic> config;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    int amount(String key, int fallback) =>
        (config[key] as num?)?.round() ?? fallback;
    final percent = (config['phan_tram_san'] as num?)?.toDouble() ?? 20;
    final percentStr =
        '${percent.toStringAsFixed(percent == percent.roundToDouble() ? 0 : 2)}%';

    final pills = [
      (
        Icons.two_wheeler_rounded,
        '${_money(amount('phi_xe_may_moi_km', 5000))}/km',
        AppColors.primary,
      ),
      (
        Icons.local_shipping_outlined,
        '${_money(amount('phi_xe_tai', 30000))} xe tải',
        AdminUi.blue,
      ),
      (
        Icons.scale_outlined,
        '${_money(amount('phi_moi_kg', 3000))}/kg',
        AdminUi.indigo,
      ),
      (Icons.percent_rounded, '$percentStr sàn', AdminUi.amber),
    ];

    return AdminSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 680;
          final header = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Biểu phí & Chiết khấu',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    'Áp dụng tự động cho đơn mới',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ],
              ),
            ],
          );

          final chipsWrap = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in pills)
                AdminBadgePill(label: p.$2, color: p.$3, icon: p.$1),
            ],
          );

          final action = OutlinedButton.icon(
            onPressed: onEdit,
            style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: const Text(
              'Chỉnh phí',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: header),
                    action,
                  ],
                ),
                const SizedBox(height: 12),
                chipsWrap,
              ],
            );
          }

          return Row(
            children: [
              header,
              const SizedBox(width: 20),
              Expanded(child: chipsWrap),
              const SizedBox(width: 12),
              action,
            ],
          );
        },
      ),
    );
  }
}

class _OperationalMetricsPanel extends StatelessWidget {
  const _OperationalMetricsPanel({
    required this.totalOrders,
    required this.waiting,
    required this.delivering,
    required this.delivered,
    required this.revenue,
  });

  final int totalOrders;
  final int waiting;
  final int delivering;
  final int delivered;
  final double revenue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final completion = totalOrders == 0 ? 0.0 : delivered * 100 / totalOrders;
    final averageFee = delivered == 0 ? 0.0 : revenue / delivered;
    final values = [
      (
        'Đã hoàn thành',
        '$delivered đơn',
        Icons.task_alt_rounded,
        AppColors.success,
      ),
      (
        'Đang xử lý',
        '${waiting + delivering} đơn',
        Icons.timelapse_rounded,
        AdminUi.blue,
      ),
      (
        'Tỷ lệ hoàn thành',
        '${completion.toStringAsFixed(1)}%',
        Icons.insights_rounded,
        AppColors.primary,
      ),
      (
        'Phí TB mỗi đơn',
        _money(averageFee),
        Icons.receipt_long_outlined,
        AdminUi.indigo,
      ),
    ];

    return AdminSurfaceCard(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 820
              ? 4
              : constraints.maxWidth >= 500
              ? 2
              : 1;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Hiệu suất Vận hành',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    'Không bao gồm đơn đã hủy',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _ResponsiveGrid(
                columns: columns,
                spacing: 12,
                children: values
                    .map(
                      (item) => _OperationalMetricTile(
                        label: item.$1,
                        value: item.$2,
                        icon: item.$3,
                        color: item.$4,
                      ),
                    )
                    .toList(),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OperationalMetricTile extends StatelessWidget {
  const _OperationalMetricTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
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

class _AttentionPanel extends StatelessWidget {
  const _AttentionPanel({
    required this.pendingEmployees,
    required this.pendingWallets,
    required this.pendingIncidents,
    required this.waitingOrders,
    required this.onNavigateTab,
  });

  final int pendingEmployees;
  final int pendingWallets;
  final int pendingIncidents;
  final int waitingOrders;
  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        'Tài khoản chờ duyệt',
        pendingEmployees,
        Icons.badge_outlined,
        AdminUi.indigo,
        1,
      ),
      (
        'Yêu cầu rút ví chờ duyệt',
        pendingWallets,
        Icons.account_balance_wallet_outlined,
        AdminUi.amber,
        5,
      ),
      (
        'Sự cố vận chuyển chờ xử lý',
        pendingIncidents,
        Icons.report_problem_outlined,
        AdminUi.coral,
        6,
      ),
      (
        'Đơn đang chờ lấy hàng',
        waitingOrders,
        Icons.schedule_outlined,
        AppColors.primary,
        3,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AdminUi.amber.withValues(alpha: 0.08),
        border: Border.all(color: AdminUi.amber.withValues(alpha: 0.28)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AdminUi.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: AdminUi.amber,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Cần chú ý hôm nay',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              const Text(
                'Chạm để mở',
                style: TextStyle(
                  color: AdminUi.amber,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 860
                  ? 4
                  : constraints.maxWidth >= 520
                  ? 2
                  : 1;
              return _ResponsiveGrid(
                columns: cols,
                spacing: 10,
                children: [
                  for (final item in items)
                    _AttentionItem(
                      label: item.$1,
                      value: item.$2,
                      icon: item.$3,
                      color: item.$4,
                      onTap: () => onNavigateTab(item.$5),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AttentionItem extends StatelessWidget {
  const _AttentionItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? colors.surfaceContainerLow : colors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: value > 0
                  ? color.withValues(alpha: 0.35)
                  : colors.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: value > 0 ? color : colors.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmployeeList extends StatefulWidget {
  const _EmployeeList({required this.employees, required this.onAction});
  final List<Map<String, dynamic>> employees;
  final void Function(Map<String, dynamic>, String) onAction;

  @override
  State<_EmployeeList> createState() => _EmployeeListState();
}

class _EmployeeListState extends State<_EmployeeList> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _roleFilter;

  static const _roles = [
    'ADMIN',
    'QUAN_LY_KHO',
    'NHAN_VIEN_KHO',
    'VAN_CHUYEN',
    'NHAN_VIEN_LAY_HANG',
    'NHAN_VIEN_GIAO_HANG',
    'SHIPPER',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final needle = _query.trim().toLowerCase();
    final filtered = widget.employees.where((item) {
      final matchesText =
          needle.isEmpty ||
          [
            item['ho_ten'],
            item['email'],
            item['so_dien_thoai'],
            item['ten_kho'],
          ].join(' ').toLowerCase().contains(needle);
      final matchesRole = _roleFilter == null || item['vai_tro'] == _roleFilter;
      return matchesText && matchesRole;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: AdminConstrained(
            child: AdminSurfaceCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Tìm tên, email, số điện thoại hoặc kho...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Xóa tìm kiếm',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                      filled: true,
                      fillColor: colors.surfaceContainerHighest.withValues(
                        alpha: 0.45,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 7),
                          child: ChoiceChip(
                            label: const Text('Tất cả'),
                            selected: _roleFilter == null,
                            onSelected: (_) =>
                                setState(() => _roleFilter = null),
                          ),
                        ),
                        ..._roles.map(
                          (role) => Padding(
                            padding: const EdgeInsets.only(right: 7),
                            child: ChoiceChip(
                              label: Text(_role(role)),
                              selected: _roleFilter == role,
                              selectedColor: AppColors.primary.withValues(
                                alpha: 0.18,
                              ),
                              onSelected: (_) => setState(
                                () => _roleFilter = _roleFilter == role
                                    ? null
                                    : role,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
          child: AdminConstrained(
            child: Row(
              children: [
                Text(
                  needle.isEmpty && _roleFilter == null
                      ? '${filtered.length} nhân viên'
                      : 'Tìm thấy ${filtered.length} nhân viên',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: AdminEmptyState(
                    icon: Icons.person_search_outlined,
                    title: 'Không tìm thấy nhân viên phù hợp',
                    message:
                        'Hãy thử đổi từ khóa tìm kiếm hoặc chọn lại vai trò lọc.',
                    actionLabel: 'Xóa bộ lọc',
                    actionIcon: Icons.filter_alt_off_rounded,
                    onAction: () {
                      _searchController.clear();
                      setState(() {
                        _query = '';
                        _roleFilter = null;
                      });
                    },
                  ),
                )
              : _AdminPagedList(
                  items: filtered,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  itemBuilder: (_, item) {
                    final pending = item['trang_thai_duyet'] == 'CHO_DUYET';
                    final locked = item['trang_thai'] != 'HOAT_DONG';
                    final name = '${item['ho_ten'] ?? ''}'.trim();
                    final approvalStatus = '${item['trang_thai_duyet'] ?? ''}';
                    final statusColor = locked
                        ? AdminUi.coral
                        : approvalStatus == 'DA_DUYET'
                        ? AppColors.success
                        : approvalStatus == 'TU_CHOI'
                        ? AdminUi.coral
                        : AdminUi.amber;

                    return AdminConstrained(
                      child: AdminSurfaceCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                gradient: AdminUi.accentGradient,
                                borderRadius: BorderRadius.circular(13),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                name.isEmpty
                                    ? '?'
                                    : name.substring(0, 1).toUpperCase(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 17,
                                ),
                              ),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                        ),
                                      ),
                                      AdminBadgePill(
                                        label: _role(item['vai_tro']),
                                        color: AppColors.primary,
                                      ),
                                      AdminBadgePill(
                                        label: locked
                                            ? 'Tạm khóa'
                                            : _approvalStatusLabel(
                                                approvalStatus,
                                              ),
                                        color: statusColor,
                                        showDot: true,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${item['email'] ?? ''} · ${item['so_dien_thoai'] ?? ''}',
                                    style: TextStyle(
                                      color: colors.onSurfaceVariant,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  if (item['ten_kho'] != null) ...[
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.warehouse_outlined,
                                          size: 14,
                                          color: colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(
                                            'Kho: ${item['ten_kho']}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: colors.onSurfaceVariant,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (value) =>
                                  widget.onAction(item, value),
                              itemBuilder: (_) => [
                                if (pending)
                                  const PopupMenuItem(
                                    value: 'approve',
                                    child: Text('Duyệt tài khoản'),
                                  ),
                                if (pending)
                                  const PopupMenuItem(
                                    value: 'reject',
                                    child: Text('Từ chối'),
                                  ),
                                if (item['vai_tro'] != 'ADMIN')
                                  const PopupMenuItem(
                                    value: 'violations',
                                    child: Text('Điểm vi phạm'),
                                  ),
                                PopupMenuItem(
                                  value: locked ? 'unlock' : 'lock',
                                  child: Text(
                                    locked ? 'Mở khóa' : 'Khóa tài khoản',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

String _approvalStatusLabel(String status) => switch (status) {
  'DA_DUYET' => 'Đã duyệt',
  'CHO_DUYET' => 'Chờ duyệt',
  'TU_CHOI' => 'Đã từ chối',
  'KHOA' => 'Đã khóa',
  _ => status.isEmpty ? 'Chưa xác định' : status.replaceAll('_', ' '),
};

class _CustomerList extends StatefulWidget {
  const _CustomerList({required this.customers});
  final List<Map<String, dynamic>> customers;

  @override
  State<_CustomerList> createState() => _CustomerListState();
}

class _CustomerListState extends State<_CustomerList> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final needle = _query.trim().toLowerCase();
    final filtered = widget.customers.where((item) {
      if (needle.isEmpty) return true;
      return [
        item['ho_ten'],
        item['email'],
        item['so_dien_thoai'],
      ].join(' ').toLowerCase().contains(needle);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: AdminConstrained(
            child: AdminSurfaceCard(
              padding: const EdgeInsets.all(14),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Tìm tên khách hàng, email hoặc số điện thoại...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Xóa tìm kiếm',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(13),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
          child: AdminConstrained(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${filtered.length} khách hàng',
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: AdminEmptyState(
                    icon: Icons.groups_outlined,
                    title: 'Không tìm thấy khách hàng',
                    message: 'Hãy thử từ khóa khác để tìm kiếm tài khoản.',
                  ),
                )
              : _AdminPagedList(
                  items: filtered,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  itemBuilder: (_, item) {
                    final name = '${item['ho_ten'] ?? ''}'.trim();
                    return AdminConstrained(
                      child: AdminSurfaceCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AdminUi.blue.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                name.isEmpty
                                    ? '?'
                                    : name.substring(0, 1).toUpperCase(),
                                style: const TextStyle(
                                  color: AdminUi.blue,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 17,
                                ),
                              ),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${item['email'] ?? ''} · ${item['so_dien_thoai'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.onSurfaceVariant,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            AdminBadgePill(
                              label: '${item['tong_don'] ?? 0} đơn',
                              color: AppColors.primary,
                              icon: Icons.inventory_2_outlined,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _OrderList extends StatefulWidget {
  const _OrderList({required this.orders, required this.service});
  final List<Map<String, dynamic>> orders;
  final AdminService service;

  @override
  State<_OrderList> createState() => _OrderListState();
}

class _OrderListState extends State<_OrderList> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _statusFilter;
  int _page = 1;
  int _pageSize = 10;

  static const _statuses = [
    'CHO_XAC_NHAN',
    'CHO_LAY_HANG',
    'DA_LAY_HANG',
    'DA_XEP_HANG',
    'DANG_VAN_CHUYEN',
    'DEN_KHO_TRUNG_CHUYEN',
    'DEN_KHO_DICH',
    'GIAO_CHO_SHIPPER',
    'DANG_GIAO_HANG',
    'DA_GIAO_HANG',
    'GIAO_HANG_THAT_BAI',
    'HOAN_HANG',
    'DA_HUY',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1F2937)
        : const Color(0xFFE5E7EB);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final needle = _query.trim().toLowerCase();
    final filtered = widget.orders
        .where((item) {
          if (needle.isEmpty) return true;
          final searchable = [
            item['ma_van_don'],
            item['khach_hang_ten'],
            item['nguoi_gui_dia_chi'],
            item['nguoi_nhan_ten'],
            item['nguoi_nhan_dia_chi'],
            item['shipper_ten'],
            item['trang_thai'],
          ].join(' ').toLowerCase();
          return searchable.contains(needle);
        })
        .where((item) {
          return _statusFilter == null || item['trang_thai'] == _statusFilter;
        })
        .toList();

    final totalPages = (filtered.length / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _page.clamp(1, totalPages);
    final startIdx = (currentPage - 1) * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, filtered.length);
    final pageItems = filtered.isEmpty
        ? const <Map<String, dynamic>>[]
        : filtered.sublist(startIdx, endIdx);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) => setState(() {
                          _query = value;
                          _page = 1;
                        }),
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText:
                              'Tìm mã vận đơn, khách hàng, người nhận...',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Xóa tìm kiếm',
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {
                                      _query = '';
                                      _page = 1;
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => setState(() {
                        _query = _searchController.text;
                        _page = 1;
                      }),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      child: const Text(
                        'Tìm',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DropdownButton<String?>(
                      value: _statusFilter,
                      underline: Container(height: 1, color: borderColor),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Tất cả trạng thái'),
                        ),
                        ..._statuses.map(
                          (status) => DropdownMenuItem<String?>(
                            value: status,
                            child: Text(_orderStatusLabel(status)),
                          ),
                        ),
                      ],
                      onChanged: (value) => setState(() {
                        _statusFilter = value;
                        _page = 1;
                      }),
                    ),
                    if (needle.isNotEmpty || _statusFilter != null)
                      TextButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _query = '';
                            _statusFilter = null;
                            _page = 1;
                          });
                        },
                        child: const Text('Xóa lọc'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (filtered.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 48,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.search_off_rounded, size: 46, color: muted),
                      const SizedBox(height: 10),
                      const Text(
                        'Không tìm thấy đơn hàng phù hợp',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, tableBox) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minWidth: tableBox.maxWidth.clamp(780, 2000),
                            ),
                            child: DataTable(
                              headingRowHeight: 46,
                              dataRowMinHeight: 52,
                              dataRowMaxHeight: 62,
                              horizontalMargin: 16,
                              columnSpacing: 20,
                              dividerThickness: 0.7,
                              headingRowColor: WidgetStatePropertyAll(
                                isDark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFEAF7F5),
                              ),
                              headingTextStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFFF8FAFC)
                                    : const Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                              columns: const [
                                DataColumn(label: Text('Mã vận đơn')),
                                DataColumn(label: Text('Người gửi → Người nhận')),
                                DataColumn(label: Text('Phụ trách')),
                                DataColumn(label: Text('Cước phí')),
                                DataColumn(label: Text('Trạng thái')),
                                DataColumn(label: Text('Chi tiết')),
                              ],
                              rows: pageItems.map((item) {
                                final status = '${item['trang_thai'] ?? ''}';
                                final statusColor = _orderStatusColor(status);
                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Text(
                                        '${item['ma_van_don'] ?? ''}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      onTap: () =>
                                          _showOrderTimeline(context, item),
                                    ),
                                    DataCell(
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 260,
                                        ),
                                        child: Text(
                                          '${item['khach_hang_ten'] ?? '---'} → ${item['nguoi_nhan_ten'] ?? '---'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                      onTap: () =>
                                          _showOrderTimeline(context, item),
                                    ),
                                    DataCell(
                                      Text(
                                        '${item['shipper_ten'] ?? 'Chưa phân công'}',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                      onTap: () =>
                                          _showOrderTimeline(context, item),
                                    ),
                                    DataCell(
                                      Text(
                                        _money(item['phi_van_chuyen']),
                                        style: const TextStyle(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      onTap: () =>
                                          _showOrderTimeline(context, item),
                                    ),
                                    DataCell(
                                      Text(
                                        _orderStatusLabel(status),
                                        style: TextStyle(
                                          color: statusColor,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      onTap: () =>
                                          _showOrderTimeline(context, item),
                                    ),
                                    DataCell(
                                      IconButton(
                                        tooltip: 'Xem hành trình đơn',
                                        onPressed: () =>
                                            _showOrderTimeline(context, item),
                                        icon: Icon(
                                          Icons.chevron_right_rounded,
                                          color: muted,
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
                      if (filtered.length > 10 || totalPages > 1) ...[
                        const SizedBox(height: 8),
                        Divider(height: 1, color: borderColor),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 12, 8, 2),
                          child: Wrap(
                            spacing: 12,
                            runSpacing: 10,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Hiển thị ${startIdx + 1}–$endIdx / ${filtered.length} đơn hàng',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  DropdownButton<int>(
                                    value: _pageSize,
                                    isDense: true,
                                    underline: const SizedBox.shrink(),
                                    items: const [10, 20, 50]
                                        .map(
                                          (size) => DropdownMenuItem<int>(
                                            value: size,
                                            child: Text(
                                              '$size / trang',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (value) {
                                      if (value == null) return;
                                      setState(() {
                                        _pageSize = value;
                                        _page = 1;
                                      });
                                    },
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: currentPage > 1
                                        ? () => setState(
                                            () => _page = currentPage - 1,
                                          )
                                        : null,
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      shape: const StadiumBorder(),
                                    ),
                                    icon: const Icon(
                                      Icons.chevron_left_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Trước'),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Text(
                                      'Trang $currentPage / $totalPages',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: currentPage < totalPages
                                        ? () => setState(
                                            () => _page = currentPage + 1,
                                          )
                                        : null,
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      shape: const StadiumBorder(),
                                    ),
                                    iconAlignment: IconAlignment.end,
                                    icon: const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Sau'),
                                  ),
                                ],
                              ),
                            ],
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
    );
  }

  void _showOrderTimeline(BuildContext context, Map<String, dynamic> order) {
    final id = (order['id'] as num?)?.toInt();
    if (id == null) return;
    showDialog<void>(
      context: context,
      builder: (_) =>
          _AdminOrderTimelineDialog(order: order, service: widget.service),
    );
  }
}

class _AdminOrderTimelineDialog extends StatefulWidget {
  const _AdminOrderTimelineDialog({required this.order, required this.service});

  final Map<String, dynamic> order;
  final AdminService service;

  @override
  State<_AdminOrderTimelineDialog> createState() =>
      _AdminOrderTimelineDialogState();
}

class _AdminOrderTimelineDialogState extends State<_AdminOrderTimelineDialog> {
  List<Map<String, dynamic>> _events = const [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final events = await widget.service.getOrderTimeline(
        (widget.order['id'] as num).toInt(),
      );
      if (!mounted) return;
      setState(() => _events = events);
    } on AdminServiceException catch (error) {
      if (!mounted) return;
      setState(() => _loadError = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'Không thể tải nhật ký đơn hàng.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(18),
      clipBehavior: Clip.antiAlias,
      backgroundColor: colors.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 760),
        child: Column(
          children: [
            _header(context),
            Divider(height: 1, color: colors.outlineVariant),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Đang tải nhật ký đơn hàng...'),
          ],
        ),
      );
    }
    if (_loadError != null) {
      return _TimelineError(message: _loadError!, onRetry: _load);
    }
    if (_events.isEmpty) return const _TimelineEmpty();
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
      itemCount: _events.length,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (context, index) =>
          _OrderTimelineEvent(event: _events[index]),
    );
  }

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 18, 12, 16),
    child: Row(
      children: [
        const CircleAvatar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          child: Icon(Icons.manage_search_rounded),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Nhật ký đơn ${widget.order['ma_van_don']}',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              Text(
                '${widget.order['khach_hang_ten']} → ${widget.order['nguoi_nhan_ten']}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Đóng',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );
}

class _OrderTimelineEvent extends StatelessWidget {
  const _OrderTimelineEvent({required this.event});

  final Map<String, dynamic> event;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final evidence = '${event['minh_chung'] ?? ''}'.trim();
    final actor = '${event['ten_nhan_vien'] ?? ''}'.trim();
    final role = '${event['vai_tro'] ?? ''}'.trim();
    final warehouse = '${event['ten_kho'] ?? ''}'.trim();
    final warehouseCode = '${event['ma_kho'] ?? ''}'.trim();
    final note = '${event['ghi_chu'] ?? ''}'.trim();
    final from = '${event['trang_thai_cu'] ?? ''}'.trim();
    final to = '${event['trang_thai_moi'] ?? ''}'.trim();
    final trip = '${event['ma_chuyen'] ?? ''}'.trim();
    final plate = '${event['bien_so_xe'] ?? ''}'.trim();
    final details = <Widget>[
      _TimelineInfo(
        icon: Icons.person_outline_rounded,
        label: actor.isEmpty
            ? 'Thực hiện bởi hệ thống'
            : '$actor${role.isEmpty ? '' : ' · ${_role(role)}'}',
      ),
      if (warehouse.isNotEmpty)
        _TimelineInfo(
          icon: Icons.warehouse_outlined,
          label:
              '$warehouse${warehouseCode.isEmpty ? '' : ' · $warehouseCode'}',
        ),
      if (trip.isNotEmpty)
        _TimelineInfo(
          icon: Icons.local_shipping_outlined,
          label: '$trip${plate.isEmpty ? '' : ' · $plate'}',
        ),
      if (from.isNotEmpty || to.isNotEmpty)
        _TimelineInfo(
          icon: Icons.sync_alt_rounded,
          label:
              '${from.isEmpty ? 'Khởi tạo' : _orderStatusLabel(from)} → ${to.isEmpty ? 'Cập nhật' : _orderStatusLabel(to)}',
        ),
      if (note.isNotEmpty)
        _TimelineInfo(icon: Icons.notes_rounded, label: note),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 16,
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  child: Icon(Icons.check_rounded, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${event['hanh_dong'] ?? 'Cập nhật đơn hàng'}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _dateTime(event['thoi_gian']),
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (details.isNotEmpty) const Divider(height: 22),
            ...details,
            if (evidence.isNotEmpty) ...[
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: () => showEvidenceImageDialog(
                  context,
                  imageUrl: evidence,
                  title: 'Minh chứng · ${event['hanh_dong'] ?? 'đơn hàng'}',
                ),
                icon: const Icon(Icons.photo_outlined),
                label: const Text('Xem ảnh minh chứng'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TimelineInfo extends StatelessWidget {
  const _TimelineInfo({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: colors.onSurfaceVariant),
          const SizedBox(width: 7),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

class _TimelineEmpty extends StatelessWidget {
  const _TimelineEmpty();
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.history_toggle_off_outlined,
            size: 52,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          const Text('Đơn này chưa có nhật ký thao tác.'),
        ],
      ),
    ),
  );
}

class _TimelineError extends StatelessWidget {
  const _TimelineError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 48,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Thử lại'),
          ),
        ],
      ),
    ),
  );
}

class _OrderStatusBadge extends StatelessWidget {
  const _OrderStatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = _orderStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _orderStatusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

Color _orderStatusColor(String status) => switch (status) {
  'DA_GIAO_HANG' || 'HOAN_THANH' => AppColors.success,
  'DA_HUY' || 'GIAO_HANG_THAT_BAI' || 'HOAN_HANG' => AppColors.error,
  'DANG_GIAO_HANG' || 'DANG_VAN_CHUYEN' || 'GIAO_CHO_SHIPPER' => AppColors.info,
  'CHO_XAC_NHAN' ||
  'CHO_LAY_HANG' ||
  'DA_LAY_HANG' ||
  'DA_XEP_HANG' => AppColors.warning,
  'DEN_KHO_TRUNG_CHUYEN' || 'DEN_KHO_DICH' => const Color(0xFF7165D8),
  _ => const Color(0xFF6B7A7B),
};

String _orderStatusLabel(String status) => switch (status) {
  'CHO_XAC_NHAN' => 'Chờ xác nhận',
  'CHO_LAY_HANG' => 'Chờ lấy hàng',
  'DA_LAY_HANG' => 'Đã lấy hàng',
  'DA_XEP_HANG' => 'Đã xếp hàng',
  'DANG_VAN_CHUYEN' => 'Đang vận chuyển',
  'DANG_GIAO_HANG' => 'Đang giao hàng',
  'DEN_KHO_TRUNG_CHUYEN' => 'Đến kho trung chuyển',
  'DEN_KHO_DICH' => 'Đến kho đích',
  'GIAO_CHO_SHIPPER' => 'Đã giao shipper',
  'DA_GIAO_HANG' || 'HOAN_THANH' => 'Đã giao hàng',
  'GIAO_HANG_THAT_BAI' => 'Giao thất bại',
  'HOAN_HANG' => 'Hoàn hàng',
  'DA_HUY' => 'Đã hủy',
  _ => status.isEmpty ? 'Chưa xác định' : status.replaceAll('_', ' '),
};

class _TransportIncidentList extends StatelessWidget {
  const _TransportIncidentList({
    required this.incidents,
    required this.onProcess,
    required this.onRefresh,
  });

  final List<Map<String, dynamic>> incidents;
  final Future<void> Function(Map<String, dynamic>, String) onProcess;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    color: AppColors.primary,
    onRefresh: onRefresh,
    child: incidents.isEmpty
        ? ListView(
            padding: const EdgeInsets.all(24),
            children: const [
              SizedBox(height: 60),
              AdminEmptyState(
                icon: Icons.verified_outlined,
                title: 'Không có báo cáo sự cố',
                message: 'Các tuyến vận chuyển hiện đang hoạt động ổn định.',
                accentColor: AppColors.success,
              ),
            ],
          )
        : _AdminPagedList(
            items: incidents,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            itemBuilder: (context, incident) => _TransportIncidentCard(
              incident: incident,
              onProcess: onProcess,
            ),
          ),
  );
}

class _TransportIncidentCard extends StatelessWidget {
  const _TransportIncidentCard({
    required this.incident,
    required this.onProcess,
  });
  final Map<String, dynamic> incident;
  final Future<void> Function(Map<String, dynamic>, String) onProcess;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pending = incident['trang_thai'] == 'CHO_DUYET';
    final color = switch (incident['trang_thai']) {
      'DA_DUYET' => AppColors.success,
      'TU_CHOI' => AdminUi.coral,
      _ => AdminUi.amber,
    };
    return AdminConstrained(
      maxWidth: 980,
      child: AdminSurfaceCard(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        borderColor: pending ? color.withValues(alpha: 0.35) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(Icons.report_problem_rounded, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${incident['ma_chuyen']} • ${_incidentType(incident['loai_su_co'])}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${incident['tai_xe_ten']} • Xe ${incident['bien_so_xe']} • ${_dateTime(incident['ngay_tao'])}',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AdminBadgePill(
                  label: _incidentStatus(incident['trang_thai']),
                  color: color,
                  showDot: true,
                ),
              ],
            ),
            Divider(
              height: 24,
              color: colors.outlineVariant.withValues(alpha: 0.5),
            ),
            Text(
              '${incident['mo_ta']}',
              style: const TextStyle(height: 1.45, fontSize: 13.5),
            ),
            if ('${incident['ghi_chu_admin'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  'Ghi chú Admin: ${incident['ghi_chu_admin']}',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => showEvidenceImageDialog(
                    context,
                    imageUrl: '${incident['anh_minh_chung_url']}',
                    title: 'Minh chứng ${incident['ma_chuyen']}',
                  ),
                  icon: const Icon(Icons.image_outlined, size: 18),
                  label: const Text('Xem minh chứng'),
                ),
                if (pending)
                  OutlinedButton(
                    onPressed: () => onProcess(incident, 'TU_CHOI'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AdminUi.coral,
                    ),
                    child: const Text('Từ chối'),
                  ),
                if (pending)
                  FilledButton.icon(
                    onPressed: () => onProcess(incident, 'DUYET'),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Duyệt'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _incidentType(dynamic value) => switch ('$value') {
  'HONG_XE' => 'Hỏng xe',
  'TAI_NAN' => 'Tai nạn giao thông',
  'UN_TAC' => 'Ùn tắc nghiêm trọng',
  'HU_HONG_HANG' => 'Hư hỏng hàng hóa',
  'MAT_NIEM_PHONG' => 'Mất hoặc hỏng niêm phong',
  'THOI_TIET' => 'Thời tiết nguy hiểm',
  _ => 'Sự cố khác',
};

String _incidentStatus(dynamic value) => switch ('$value') {
  'DA_DUYET' => 'Đã duyệt',
  'TU_CHOI' => 'Từ chối',
  _ => 'Chờ duyệt',
};

class _WalletRequestList extends StatefulWidget {
  const _WalletRequestList({
    required this.requests,
    required this.onProcess,
    required this.onRefresh,
  });

  final List<Map<String, dynamic>> requests;
  final Future<void> Function(Map<String, dynamic>, String) onProcess;
  final Future<void> Function() onRefresh;

  @override
  State<_WalletRequestList> createState() => _WalletRequestListState();
}

class _WalletRequestListState extends State<_WalletRequestList> {
  static const _pageSize = 10;
  String? _status = 'CHO_DUYET';
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final requests = widget.requests.where((item) {
      final statusMatches = _status == null || item['trang_thai'] == _status;
      return statusMatches;
    }).toList();
    final pending = widget.requests
        .where((item) => item['trang_thai'] == 'CHO_DUYET')
        .length;
    final totalPages = requests.isEmpty
        ? 1
        : (requests.length / _pageSize).ceil();
    final page = _page.clamp(0, totalPages - 1);
    final pageRequests = requests
        .skip(page * _pageSize)
        .take(_pageSize)
        .toList();

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: AdminConstrained(
                maxWidth: 980,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: AdminUi.heroGradient,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.24),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.price_check_rounded,
                              color: Color(0xFF64FFDA),
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Duyệt yêu cầu rút tiền',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '$pending yêu cầu đang chờ xử lý',
                                  style: const TextStyle(
                                    color: Color(0xFFB7DFDB),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (pending > 0)
                            AdminBadgePill(
                              label: '$pending chờ duyệt',
                              color: AdminUi.amber,
                              filled: true,
                              foregroundColor: const Color(0xFF1A1400),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _filterChip('Chờ duyệt', 'CHO_DUYET'),
                        _filterChip('Đã duyệt', 'DA_DUYET'),
                        _filterChip('Từ chối', 'TU_CHOI'),
                        _filterChip('Tất cả', null),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            ),
          ),
          if (requests.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.all(24),
                child: AdminEmptyState(
                  icon: Icons.task_alt_rounded,
                  title: 'Không có yêu cầu phù hợp',
                  message: 'Các yêu cầu rút tiền theo trạng thái lọc sẽ xuất hiện tại đây.',
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
              sliver: SliverList.builder(
                itemCount: pageRequests.length,
                itemBuilder: (_, index) => AdminConstrained(
                  maxWidth: 980,
                  child: _WalletRequestCard(
                    request: pageRequests[index],
                    onProcess: widget.onProcess,
                  ),
                ),
              ),
            ),
          if (totalPages > 1)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 100),
                child: _AdminPaginationControls(
                  page: page,
                  totalPages: totalPages,
                  onPrevious: page == 0
                      ? null
                      : () => setState(() => _page = page - 1),
                  onNext: page >= totalPages - 1
                      ? null
                      : () => setState(() => _page = page + 1),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String? value) {
    final selected = _status == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() {
        _status = value;
        _page = 0;
      }),
    );
  }
}

class _WalletRequestCard extends StatelessWidget {
  const _WalletRequestCard({required this.request, required this.onProcess});

  final Map<String, dynamic> request;
  final Future<void> Function(Map<String, dynamic>, String) onProcess;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isTopUp = request['loai'] == 'NAP_TIEN';
    final isPending = request['trang_thai'] == 'CHO_DUYET';
    final statusColor = switch (request['trang_thai']) {
      'DA_DUYET' => AppColors.success,
      'TU_CHOI' => AdminUi.coral,
      _ => AdminUi.amber,
    };

    return AdminSurfaceCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      borderColor: isPending ? statusColor.withValues(alpha: 0.35) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: (isTopUp ? AppColors.success : AdminUi.blue)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  isTopUp
                      ? Icons.south_west_rounded
                      : Icons.north_east_rounded,
                  color: isTopUp ? AppColors.success : AdminUi.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isTopUp ? 'Nạp tiền vào ví' : 'Rút tiền khỏi ví',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '#${request['id']} • ${_dateTime(request['ngay_tao'])}',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                _money(request['so_tien']),
                style: TextStyle(
                  color: isTopUp ? AppColors.success : AdminUi.blue,
                  fontWeight: FontWeight.w900,
                  fontSize: 17.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          Divider(
            height: 24,
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
          _WalletInfoLine(
            icon: Icons.person_outline,
            label:
                '${request['chu_vi']} • ${_ownerType(request['loai_chu_vi'])}',
          ),
          if ('${request['so_dien_thoai'] ?? ''}'.isNotEmpty)
            _WalletInfoLine(
              icon: Icons.phone_outlined,
              label: '${request['so_dien_thoai']}',
            ),
          if (isTopUp)
            _WalletInfoLine(
              icon: Icons.payments_outlined,
              label: 'Phương thức: ${_paymentMethod(request['phuong_thuc'])}',
            )
          else ...[
            _WalletInfoLine(
              icon: Icons.account_balance_outlined,
              label: '${request['ngan_hang']} • ${request['so_tai_khoan']}',
            ),
            _WalletInfoLine(
              icon: Icons.badge_outlined,
              label: 'Chủ tài khoản: ${request['chu_tai_khoan']}',
            ),
          ],
          _WalletInfoLine(
            icon: Icons.account_balance_wallet_outlined,
            label: 'Số dư hiện tại: ${_money(request['so_du_hien_tai'])}',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              AdminBadgePill(
                label: _walletStatus(request['trang_thai']),
                color: statusColor,
                showDot: true,
              ),
              if (isPending)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _showWithdrawalQr(context, request),
                      icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                      label: const Text('Tạo QR'),
                    ),
                    OutlinedButton(
                      onPressed: () => onProcess(request, 'TU_CHOI'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AdminUi.coral,
                      ),
                      child: const Text('Từ chối'),
                    ),
                    FilledButton.icon(
                      onPressed: () => onProcess(request, 'DUYET'),
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Duyệt'),
                    ),
                  ],
                ),
            ],
          ),
          if ('${request['ly_do_tu_choi'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Lý do: ${request['ly_do_tu_choi']}',
              style: const TextStyle(color: AdminUi.coral),
            ),
          ],
        ],
      ),
    );
  }
}

void _showWithdrawalQr(BuildContext context, Map<String, dynamic> request) {
  final amount = (request['so_tien'] as num?)?.round() ?? 0;
  final bank = '${request['ngan_hang'] ?? ''}';
  final account = '${request['so_tai_khoan'] ?? ''}'.replaceAll(' ', '');
  final owner = '${request['chu_tai_khoan'] ?? ''}';
  final reference = 'VEX RUT ${request['id']}';
  final qrUrl = _withdrawalQrUrl(
    bank: bank,
    account: account,
    amount: amount,
    owner: owner,
    reference: reference,
  );
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('QR chuyển tiền'),
      content: SizedBox(
        width: 370,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _money(amount),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                qrUrl,
                width: 260,
                height: 260,
                fit: BoxFit.cover,
                // VietQR is an external image. Render it as a browser image on
                // Flutter Web so the browser can display it without a canvas
                // cross-origin fetch.
                webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
                errorBuilder: (_, _, _) => Container(
                  width: 260,
                  height: 260,
                  alignment: Alignment.center,
                  color: const Color(0xFFF3F6F6),
                  child: const Padding(
                    padding: EdgeInsets.all(18),
                    child: Text(
                      'Không thể tạo mã QR. Hãy chuyển theo thông tin tài khoản bên dưới.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _WithdrawalQrLine(label: 'Ngân hàng', value: bank),
            _WithdrawalQrLine(label: 'Số tài khoản', value: account),
            _WithdrawalQrLine(label: 'Chủ tài khoản', value: owner),
            _WithdrawalQrLine(label: 'Nội dung', value: reference),
            const SizedBox(height: 10),
            const Text(
              'Sau khi chuyển khoản thành công, quay lại yêu cầu này và bấm Duyệt.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF6B7A7B), fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Đóng'),
        ),
      ],
    ),
  );
}

class _WithdrawalQrLine extends StatelessWidget {
  const _WithdrawalQrLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

String _withdrawalQrUrl({
  required String bank,
  required String account,
  required int amount,
  required String owner,
  required String reference,
}) {
  final code = _vietQrBankCode(bank);
  return Uri.https('img.vietqr.io', '/image/$code-$account-compact2.png', {
    'amount': '$amount',
    'addInfo': reference,
    'accountName': owner,
  }).toString();
}

String _vietQrBankCode(String bank) {
  final normalized = bank.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return switch (normalized) {
    // VietQR image endpoint needs the NAPAS bank BIN, not the display name.
    'MBBANK' || 'MB' => '970422',
    'VIETCOMBANK' || 'VCB' => '970436',
    'TECHCOMBANK' || 'TCB' => '970407',
    'ACB' => '970416',
    'BIDV' => '970418',
    'VPBANK' || 'VPB' => '970432',
    'AGRIBANK' => '970405',
    'SACOMBANK' || 'STB' => '970403',
    _ => normalized,
  };
}

class _WalletInfoLine extends StatelessWidget {
  const _WalletInfoLine({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.outline),
        const SizedBox(width: 9),
        Expanded(child: Text(label)),
      ],
    ),
  );
}

// ignore: unused_element
class _WarehouseList extends StatelessWidget {
  const _WarehouseList({
    required this.warehouses,
    required this.employees,
    required this.service,
    required this.onOpenInOverview,
  });

  final List<Map<String, dynamic>> warehouses;
  final List<Map<String, dynamic>> employees;
  final AdminService service;
  final ValueChanged<int> onOpenInOverview;

  void _showStats(BuildContext context, Map<String, dynamic> warehouse) {
    final warehouseId = (warehouse['id'] as num).toInt();
    final staff = employees
        .where((item) => (item['kho_hang_id'] as num?)?.toInt() == warehouseId)
        .toList();
    showDialog<void>(
      context: context,
      builder: (_) => _AdminWarehouseStatsDialog(
        warehouse: warehouse,
        staff: staff,
        service: service,
        onOpenInOverview: () {
          Navigator.of(context).pop();
          onOpenInOverview(warehouseId);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (warehouses.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: AdminEmptyState(
          icon: Icons.warehouse_outlined,
          title: 'Chưa có kho hàng',
          message: 'Nhấn nút Thêm kho để khởi tạo mạng lưới kho vận hành.',
        ),
      );
    }
    return _AdminPagedList(
      items: warehouses,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      itemBuilder: (_, item) {
        final warehouseId = (item['id'] as num).toInt();
        final level = (item['cap_kho'] as num?)?.toInt() ?? 1;
        final color = level == 1 ? AppColors.primary : AdminUi.blue;
        final staffCount = employees
            .where((e) => (e['kho_hang_id'] as num?)?.toInt() == warehouseId)
            .length;
        return AdminConstrained(
          child: AdminSurfaceCard(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            onTap: () => _showStats(context, item),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.warehouse_outlined, color: color),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${item['ten_kho']}',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          AdminBadgePill(
                            label: level == 1
                                ? 'Cấp 1 · Trung tâm'
                                : 'Cấp 2 · Chi nhánh',
                            color: color,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item['ma_kho']} • ${item['tinh_thanh']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item['dia_chi']}',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12.5,
                        ),
                      ),
                      if (level == 2) ...[
                        const SizedBox(height: 5),
                        Text(
                          'Trực thuộc: ${item['ten_kho_trung_tam'] ?? 'Chưa xác định'}',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          AdminBadgePill(
                            label: '$staffCount nhân sự',
                            color: AdminUi.indigo,
                            icon: Icons.badge_outlined,
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () => _showStats(context, item),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary.withValues(
                                alpha: 0.12,
                              ),
                              foregroundColor: AppColors.primary,
                              visualDensity: VisualDensity.compact,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(
                              Icons.bar_chart_rounded,
                              size: 17,
                            ),
                            label: const Text(
                              'Xem thống kê kho',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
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
      },
    );
  }
}

class _AdminWarehouseStatsDialog extends StatefulWidget {
  const _AdminWarehouseStatsDialog({
    required this.warehouse,
    required this.staff,
    required this.service,
    required this.onOpenInOverview,
  });

  final Map<String, dynamic> warehouse;
  final List<Map<String, dynamic>> staff;
  final AdminService service;
  final VoidCallback onOpenInOverview;

  @override
  State<_AdminWarehouseStatsDialog> createState() =>
      _AdminWarehouseStatsDialogState();
}

class _AdminWarehouseStatsDialogState
    extends State<_AdminWarehouseStatsDialog> {
  Map<String, dynamic>? _stats;
  bool _loading = true;
  String? _error;

  int get _warehouseId => (widget.warehouse['id'] as num).toInt();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final stats = await widget.service.getWarehouseStats(
        _warehouseId,
        fallbackEmployees: widget.staff,
      );
      if (!mounted) return;
      setState(() => _stats = stats);
    } on AdminServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải thống kê cho kho này.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _int(String key) => (_stats?[key] as num?)?.toInt() ?? 0;
  double _double(String key) => (_stats?[key] as num?)?.toDouble() ?? 0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final level = (widget.warehouse['cap_kho'] as num?)?.toInt() ?? 1;
    final managers = widget.staff
        .where((item) => item['vai_tro'] == 'QUAN_LY_KHO')
        .toList();

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 820),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 18),
              decoration: const BoxDecoration(gradient: AdminUi.heroGradient),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.24),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.warehouse_rounded,
                      color: Color(0xFF64FFDA),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${widget.warehouse['ten_kho']}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            AdminBadgePill(
                              label: level == 1
                                  ? 'Cấp 1 · Trung tâm'
                                  : 'Cấp 2 · Chi nhánh',
                              color: AppColors.primary,
                              filled: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${widget.warehouse['ma_kho']} · ${widget.warehouse['dia_chi']}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFBFE3E0),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (MediaQuery.sizeOf(context).width >= 680)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilledButton.icon(
                        onPressed: widget.onOpenInOverview,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        icon: const Icon(Icons.dashboard_rounded, size: 17),
                        label: const Text('Mở Tổng quan'),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Tải lại thống kê',
                    onPressed: _loading ? null : _load,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 14),
                          Text('Đang tổng hợp thống kê kho...'),
                        ],
                      ),
                    )
                  : _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: AdminEmptyState(
                        icon: Icons.error_outline_rounded,
                        title: 'Không tải được thống kê kho',
                        message: _error!,
                        accentColor: AdminUi.coral,
                        actionLabel: 'Thử lại',
                        onAction: _load,
                      ),
                    )
                  : _buildContent(context, managers),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<Map<String, dynamic>> managers,
  ) {
    final colors = Theme.of(context).colorScheme;
    final rawOrders = _stats?['don_hang'];
    final orders = rawOrders is List
        ? rawOrders
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
        : const <Map<String, dynamic>>[];

    final totalOrders = _int('tong_don_hang');
    final atWarehouse = _int('don_tai_kho');
    final waiting = _int('don_cho_lay');
    final pendingProcessing = _int('don_cho_xu_ly');
    final delivering = _int('don_dang_giao');
    final delivered = _int('don_da_giao');
    final failedOrCancelled = _int('don_that_bai_hoac_huy');
    final revenue = _double('tong_doanh_thu_van_chuyen');
    final totalCod = _double('tong_cod');
    final vehicles = _int('so_xe');
    final trips = _int('so_chuyen_xe');
    final weekSeries = buildAdminChartSeries(
      orders,
      range: AdminChartRange.days7,
    );
    final orderSparkline = weekSeries.buckets
        .map((b) => b.orderCount.toDouble())
        .toList();
    final revenueSparkline = weekSeries.buckets
        .map((b) => b.revenue)
        .toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;
        final kpiCols = constraints.maxWidth >= 820
            ? 4
            : constraints.maxWidth >= 480
            ? 2
            : 1;

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (MediaQuery.sizeOf(context).width < 680) ...[
              FilledButton.icon(
                onPressed: widget.onOpenInOverview,
                icon: const Icon(Icons.dashboard_rounded, size: 18),
                label: const Text('Mở thống kê kho trên Tổng quan'),
              ),
              const SizedBox(height: 14),
            ],
            _ResponsiveGrid(
              columns: kpiCols,
              spacing: 12,
              children: [
                AdminKpiCard(
                  label: 'Tổng đơn qua kho',
                  value: '$totalOrders',
                  icon: Icons.inventory_2_rounded,
                  color: AppColors.primary,
                  trendLabel: '${weekSeries.totalOrders} đơn 7 ngày',
                  sparkline: orderSparkline,
                ),
                AdminKpiCard(
                  label: 'Đang tại kho',
                  value: '$atWarehouse',
                  icon: Icons.warehouse_rounded,
                  color: AdminUi.blue,
                  trendLabel: '$pendingProcessing chờ xử lý',
                ),
                AdminKpiCard(
                  label: 'Đã giao thành công',
                  value: '$delivered',
                  icon: Icons.verified_rounded,
                  color: AppColors.success,
                  trendLabel: totalOrders == 0
                      ? '0% hoàn thành'
                      : '${(delivered * 100 / totalOrders).toStringAsFixed(1)}% hoàn thành',
                  trendPositive: true,
                ),
                AdminKpiCard(
                  label: 'Doanh thu qua kho',
                  value: AdminUi.formatCompactMoney(revenue),
                  icon: Icons.payments_rounded,
                  color: AdminUi.indigo,
                  subtitle: _money(revenue),
                  sparkline: revenueSparkline,
                ),
              ],
            ),
            const SizedBox(height: 14),
            AdminSurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  AdminBadgePill(
                    label: '${widget.staff.length} nhân sự kho',
                    color: AdminUi.indigo,
                    icon: Icons.badge_outlined,
                  ),
                  AdminBadgePill(
                    label: '$vehicles xe vận chuyển',
                    color: AdminUi.blue,
                    icon: Icons.local_shipping_outlined,
                  ),
                  AdminBadgePill(
                    label: '$trips chuyến xe',
                    color: AppColors.primary,
                    icon: Icons.route_rounded,
                  ),
                  AdminBadgePill(
                    label: 'Tổng COD: ${_money(totalCod)}',
                    color: AdminUi.amber,
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 7,
                    child: AdminVipRevenueOrderChart(orders: orders),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 5,
                    child: AdminVipOrderStatusDonut(
                      waiting: waiting,
                      delivering: delivering,
                      delivered: delivered,
                      failedOrCancelled: failedOrCancelled,
                    ),
                  ),
                ],
              )
            else ...[
              AdminVipRevenueOrderChart(orders: orders),
              const SizedBox(height: 14),
              AdminVipOrderStatusDonut(
                waiting: waiting,
                delivering: delivering,
                delivered: delivered,
                failedOrCancelled: failedOrCancelled,
              ),
            ],
            const SizedBox(height: 18),
            AdminSurfaceCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Quản lý & Nhân sự kho',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      AdminBadgePill(
                        label: '${widget.staff.length} người',
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (managers.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest.withValues(
                          alpha: 0.45,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.person_off_outlined, size: 20),
                          SizedBox(width: 10),
                          Text('Kho chưa có quản lý được phân công'),
                        ],
                      ),
                    )
                  else
                    for (final manager in managers)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: AppColors.primary,
                              child: Icon(
                                Icons.manage_accounts_rounded,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${manager['ho_ten']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${manager['email'] ?? 'Chưa có email'} · ${manager['so_dien_thoai'] ?? ''}',
                                    style: TextStyle(
                                      color: colors.onSurfaceVariant,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            AdminBadgePill(
                              label: _approvalStatusLabel(
                                '${manager['trang_thai_duyet'] ?? ''}',
                              ),
                              color: AppColors.success,
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AdminSurfaceCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Đơn hàng gần đây qua kho',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      AdminBadgePill(
                        label: '${orders.length} đơn',
                        color: AdminUi.blue,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (orders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Text(
                          'Kho này chưa có đơn hàng nào được ghi nhận.',
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    for (final order in orders.take(10)) ...[
                      InkWell(
                        onTap: () {
                          final id = (order['id'] as num?)?.toInt();
                          if (id == null) return;
                          showDialog<void>(
                            context: context,
                            builder: (_) => _AdminOrderTimelineDialog(
                              order: order,
                              service: widget.service,
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 8,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${order['ma_van_don'] ?? ''}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${order['khach_hang_ten'] ?? order['nguoi_gui_ten'] ?? ''} → ${order['nguoi_nhan_ten'] ?? ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              _OrderStatusBadge(
                                status: '${order['trang_thai'] ?? ''}',
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _money(order['phi_van_chuyen']),
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Divider(
                        height: 1,
                        color: colors.outlineVariant.withValues(alpha: 0.45),
                      ),
                    ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CreateWarehouseDialog extends StatefulWidget {
  const _CreateWarehouseDialog({
    required this.service,
    required this.warehouses,
  });
  final AdminService service;
  final List<Map<String, dynamic>> warehouses;

  @override
  State<_CreateWarehouseDialog> createState() => _CreateWarehouseDialogState();
}

class _CreateWarehouseDialogState extends State<_CreateWarehouseDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  int _level = 1;
  String? _province;
  String? _ward;
  int? _parentId;
  bool _saving = false;

  List<Map<String, dynamic>> get _availableParents {
    return widget.warehouses.where((item) {
      return item['cap_kho'] == 1 &&
          (_province == null || item['tinh_thanh'] == _province);
    }).toList();
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Thêm kho hàng'),
    content: SizedBox(
      width: 520,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.hub_outlined),
                    label: Text('Kho cấp 1'),
                  ),
                  ButtonSegment(
                    value: 2,
                    icon: Icon(Icons.account_tree_outlined),
                    label: Text('Kho cấp 2'),
                  ),
                ],
                selected: {_level},
                onSelectionChanged: _saving
                    ? null
                    : (value) => setState(() {
                        _level = value.first;
                        _parentId = null;
                      }),
              ),
              const SizedBox(height: 16),
              _warehouseField(_name, 'Tên kho', Icons.warehouse_outlined),
              const SizedBox(height: 6),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Mã kho được hệ thống tạo tự động khi lưu.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(height: 12),
              AddressInput(
                controller: _address,
                label: 'Địa chỉ kho',
                hint: 'Chọn Tỉnh/Thành, Phường/Xã và nhập số nhà',
                validator: (_) => _province == null || _ward == null
                    ? 'Hãy chọn địa chỉ bằng nút bên dưới'
                    : null,
                onAddressChanged: () {
                  if (_province != null || _ward != null) {
                    setState(() {
                      _province = null;
                      _ward = null;
                      _parentId = null;
                    });
                  }
                },
                onAdministrativeAddressSelected: (selection) {
                  setState(() {
                    _province = selection.province;
                    _ward = selection.ward;
                    _parentId = null;
                  });
                },
              ),
              const SizedBox(height: 12),
              _warehouseField(
                _phone,
                'Số điện thoại (không bắt buộc)',
                Icons.phone_outlined,
                required: false,
              ),
              if (_level == 2) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _parentId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Kho cấp 1 trực thuộc',
                    prefixIcon: Icon(Icons.account_tree_outlined),
                  ),
                  items: _availableParents.map((item) {
                    return DropdownMenuItem(
                      value: (item['id'] as num).toInt(),
                      child: Text(
                        '${item['ten_kho']} (${item['ma_kho']})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  validator: (value) => _level == 2 && value == null
                      ? 'Hãy chọn kho cấp 1'
                      : null,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _parentId = value),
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
      FilledButton.icon(
        onPressed: _saving ? null : _create,
        icon: _saving
            ? const SizedBox.square(
                dimension: 17,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add_business),
        label: const Text('Tạo kho'),
      ),
    ],
  );

  TextFormField _warehouseField(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool required = true,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
      validator: required
          ? (value) =>
                (value?.trim().isEmpty ?? true) ? 'Không được để trống' : null
          : null,
    );
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.service.createWarehouse(
        name: _name.text,
        address: _address.text,
        province: _province!,
        ward: _ward!,
        level: _level,
        phone: _phone.text,
        parentWarehouseId: _parentId,
      );
      if (mounted) Navigator.pop(context, true);
    } on AdminServiceException catch (error) {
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

class _CreateEmployeeDialog extends StatefulWidget {
  const _CreateEmployeeDialog({
    required this.service,
    required this.warehouses,
    required this.regions,
  });
  final AdminService service;
  final List<Map<String, dynamic>> warehouses;
  final List<Map<String, dynamic>> regions;

  @override
  State<_CreateEmployeeDialog> createState() => _CreateEmployeeDialogState();
}

class _CreateEmployeeDialogState extends State<_CreateEmployeeDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _licensePlate = TextEditingController();
  final _payload = TextEditingController();
  String _role = 'SHIPPER';
  int? _warehouseId;
  int? _regionId;
  bool _saving = false;

  bool get _isAreaEmployee =>
      _role == 'NHAN_VIEN_LAY_HANG' || _role == 'NHAN_VIEN_GIAO_HANG';

  List<Map<String, dynamic>> get _eligibleWarehouses => _isAreaEmployee
      ? widget.warehouses
            .where((item) => (item['cap_kho'] as num?)?.toInt() == 2)
            .toList()
      : widget.warehouses;

  void _syncWarehouseRegion() {
    if (_warehouseId == null) {
      _regionId = null;
      return;
    }
    final warehouse = _eligibleWarehouses
        .where((item) => (item['id'] as num).toInt() == _warehouseId)
        .firstOrNull;
    if (warehouse == null) {
      _warehouseId = null;
      _regionId = null;
      return;
    }
    final directId = (warehouse['khu_vuc_id'] as num?)?.toInt();
    if (directId != null) {
      _regionId = directId;
      return;
    }
    final address = '${warehouse['dia_chi'] ?? ''}'.toLowerCase();
    final wardName = '${warehouse['phuong_xa'] ?? ''}'.toLowerCase();
    final provinceName = '${warehouse['tinh_thanh'] ?? ''}'.toLowerCase();
    final match = widget.regions.where((region) {
      final ward = '${region['phuong_xa'] ?? ''}'.toLowerCase();
      final province = '${region['tinh_thanh'] ?? ''}'.toLowerCase();
      if (ward.isEmpty || province.isEmpty) return false;
      if (wardName.isNotEmpty && provinceName.isNotEmpty) {
        return ward == wardName && province == provinceName;
      }
      return address.contains(ward) && address.contains(province);
    }).firstOrNull;
    _regionId = (match?['id'] as num?)?.toInt();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    _licensePlate.dispose();
    _payload.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tạo tài khoản nhân viên'),
    content: SizedBox(
      width: 480,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(_name, 'Họ và tên', Icons.person_outline),
              const SizedBox(height: 12),
              _field(_phone, 'Số điện thoại', Icons.phone_outlined),
              const SizedBox(height: 12),
              _field(_email, 'Email', Icons.email_outlined),
              const SizedBox(height: 12),
              _field(
                _password,
                'Mật khẩu ban đầu',
                Icons.lock_outline,
                obscure: true,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(
                  labelText: 'Vai trò',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                items: const [
                  DropdownMenuItem(value: 'SHIPPER', child: Text('Shipper')),
                  DropdownMenuItem(
                    value: 'VAN_CHUYEN',
                    child: Text('Tài xế xe tải'),
                  ),
                  DropdownMenuItem(
                    value: 'NHAN_VIEN_KHO',
                    child: Text('Nhân viên kho'),
                  ),
                  DropdownMenuItem(
                    value: 'QUAN_LY_KHO',
                    child: Text('Quản lý kho'),
                  ),
                  DropdownMenuItem(
                    value: 'NHAN_VIEN_LAY_HANG',
                    child: Text('Nhân viên lấy hàng'),
                  ),
                  DropdownMenuItem(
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
              if (_role == 'QUAN_LY_KHO' ||
                  _role == 'NHAN_VIEN_KHO' ||
                  _role == 'NHAN_VIEN_LAY_HANG' ||
                  _role == 'NHAN_VIEN_GIAO_HANG') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  key: ValueKey('${_role}_$_warehouseId'),
                  initialValue: _warehouseId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _isAreaEmployee
                        ? 'Kho cấp 2 phụ trách'
                        : 'Kho làm việc',
                    prefixIcon: const Icon(Icons.warehouse_outlined),
                  ),
                  items: _eligibleWarehouses.map((warehouse) {
                    return DropdownMenuItem(
                      value: (warehouse['id'] as num).toInt(),
                      child: Text(
                        '${warehouse['ten_kho']} (${warehouse['ma_kho']})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  validator: (value) =>
                      (_role == 'QUAN_LY_KHO' ||
                              _role == 'NHAN_VIEN_KHO' ||
                              _role == 'NHAN_VIEN_LAY_HANG' ||
                              _role == 'NHAN_VIEN_GIAO_HANG') &&
                          value == null
                      ? 'Hãy chọn kho làm việc'
                      : null,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() {
                          _warehouseId = value;
                          if (_isAreaEmployee) _syncWarehouseRegion();
                        }),
                ),
              ],
              if (_role == 'NHAN_VIEN_LAY_HANG' ||
                  _role == 'NHAN_VIEN_GIAO_HANG') ...[
                const SizedBox(height: 12),
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Phường/Xã phụ trách',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                  child: Text(_automaticWarehouseWard),
                ),
              ],
              if (_role == 'VAN_CHUYEN') ...[
                const SizedBox(height: 12),
                _field(
                  _licensePlate,
                  'Biển số xe tải',
                  Icons.local_shipping_outlined,
                ),
                const SizedBox(height: 12),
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
                    if (_role != 'VAN_CHUYEN') return null;
                    final number = double.tryParse(
                      (value ?? '').replaceAll(',', '.'),
                    );
                    return number == null || number <= 0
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
        child: _saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Tạo tài khoản'),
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
    obscureText: obscure,
    decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
    validator: (value) {
      final text = value?.trim() ?? '';
      if (text.isEmpty) return 'Không được để trống';
      if (obscure && text.length < 6) return 'Tối thiểu 6 ký tự';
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
        warehouseId:
            _role == 'QUAN_LY_KHO' ||
                _role == 'NHAN_VIEN_KHO' ||
                _role == 'NHAN_VIEN_LAY_HANG' ||
                _role == 'NHAN_VIEN_GIAO_HANG'
            ? _warehouseId
            : null,
        regionId: _regionId,
        licensePlate: _role == 'VAN_CHUYEN' ? _licensePlate.text : null,
        payloadKg: _role == 'VAN_CHUYEN'
            ? double.tryParse(_payload.text.replaceAll(',', '.'))
            : null,
      );
      if (mounted) Navigator.pop(context, true);
    } on AdminServiceException catch (error) {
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
    if (_warehouseId == null) return 'Hãy chọn kho làm việc';
    final warehouse = widget.warehouses.firstWhere(
      (item) => (item['id'] as num).toInt() == _warehouseId,
    );
    return '${warehouse['phuong_xa'] ?? ''}, ${warehouse['tinh_thanh'] ?? ''}';
  }
}

class _AdminPaginationControls extends StatelessWidget {
  const _AdminPaginationControls({
    required this.page,
    required this.totalPages,
    required this.onPrevious,
    required this.onNext,
  });

  final int page;
  final int totalPages;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      OutlinedButton.icon(
        onPressed: onPrevious,
        icon: const Icon(Icons.chevron_left_rounded),
        label: const Text('Trước'),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Text('Trang ${page + 1}/$totalPages'),
      ),
      FilledButton.icon(
        onPressed: onNext,
        icon: const Icon(Icons.chevron_right_rounded),
        label: const Text('Sau'),
      ),
    ],
  );
}

class _AdminPagedList extends StatefulWidget {
  const _AdminPagedList({
    required this.items,
    required this.itemBuilder,
    required this.padding,
  });

  final List<Map<String, dynamic>> items;
  final Widget Function(BuildContext context, Map<String, dynamic> item)
  itemBuilder;
  final EdgeInsets padding;

  @override
  State<_AdminPagedList> createState() => _AdminPagedListState();
}

class _AdminPagedListState extends State<_AdminPagedList> {
  static const _pageSize = 15;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final pages = widget.items.isEmpty
        ? 1
        : (widget.items.length / _pageSize).ceil();
    final page = _page.clamp(0, pages - 1);
    final visible = widget.items
        .skip(page * _pageSize)
        .take(_pageSize)
        .toList();
    return ListView.builder(
      padding: widget.padding,
      itemCount: visible.length + (pages > 1 ? 1 : 0),
      itemBuilder: (context, index) {
        if (index < visible.length) {
          return widget.itemBuilder(context, visible[index]);
        }
        return Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: page == 0
                    ? null
                    : () => setState(() => _page = page - 1),
                icon: const Icon(Icons.chevron_left_rounded),
                label: const Text('Trước'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text('Trang ${page + 1}/$pages'),
              ),
              FilledButton.icon(
                onPressed: page >= pages - 1
                    ? null
                    : () => setState(() => _page = page + 1),
                icon: const Icon(Icons.chevron_right_rounded),
                label: const Text('Sau'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AdminRatingList extends StatefulWidget {
  const _AdminRatingList({required this.ratings});

  final List<Map<String, dynamic>> ratings;

  @override
  State<_AdminRatingList> createState() => _AdminRatingListState();
}

class _AdminRatingListState extends State<_AdminRatingList> {
  static const _pageSize = 10;
  String _query = '';
  int? _score;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final normalized = _query.trim().toLowerCase();
    final items = widget.ratings.where((rating) {
      final matchesScore = _score == null || rating['diem_danh_gia'] == _score;
      final haystack = [
        rating['ma_van_don'],
        rating['khach_hang_ten'],
        rating['shipper_ten'],
        rating['binh_luan'],
      ].join(' ').toLowerCase();
      return matchesScore &&
          (normalized.isEmpty || haystack.contains(normalized));
    }).toList();
    final colors = Theme.of(context).colorScheme;
    final totalPages = items.isEmpty ? 1 : (items.length / _pageSize).ceil();
    final page = _page.clamp(0, totalPages - 1);
    final pageItems = items.skip(page * _pageSize).take(_pageSize).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
      children: [
        AdminConstrained(
          maxWidth: 980,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdminVipServiceRatingChart(ratings: widget.ratings),
              const SizedBox(height: 16),
              AdminSurfaceCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      onChanged: (value) => setState(() {
                        _query = value;
                        _page = 0;
                      }),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText:
                            'Tìm mã đơn, khách hàng, shipper hoặc nhận xét...',
                        filled: true,
                        fillColor: colors.surfaceContainerHighest.withValues(
                          alpha: 0.45,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Tất cả'),
                          selected: _score == null,
                          onSelected: (_) => setState(() {
                            _score = null;
                            _page = 0;
                          }),
                        ),
                        for (var score = 5; score >= 1; score--)
                          ChoiceChip(
                            label: Text('$score sao'),
                            selected: _score == score,
                            selectedColor: AdminUi.amber.withValues(alpha: 0.18),
                            onSelected: (_) => setState(() {
                              _score = score;
                              _page = 0;
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '${items.length} đánh giá',
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: AdminEmptyState(
                    icon: Icons.star_outline_rounded,
                    title: 'Chưa có đánh giá phù hợp',
                    message:
                        'Hãy thử đổi bộ lọc số sao hoặc từ khóa tìm kiếm.',
                    accentColor: AdminUi.amber,
                  ),
                )
              else
                ...pageItems.map((rating) => _RatingCard(rating: rating)),
              if (items.length > _pageSize) ...[
                const SizedBox(height: 10),
                _AdminPaginationControls(
                  page: page,
                  totalPages: totalPages,
                  onPrevious: page == 0
                      ? null
                      : () => setState(() => _page = page - 1),
                  onNext: page >= totalPages - 1
                      ? null
                      : () => setState(() => _page = page + 1),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RatingCard extends StatelessWidget {
  const _RatingCard({required this.rating});
  final Map<String, dynamic> rating;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final score = (rating['diem_danh_gia'] as num?)?.toInt() ?? 0;
    final note = '${rating['binh_luan'] ?? ''}'.trim();
    return AdminSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${rating['shipper_ten'] ?? 'Chưa xác định shipper'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              ...List.generate(
                5,
                (index) => Icon(
                  index < score
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: AdminUi.amber,
                  size: 19,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${rating['khach_hang_ten'] ?? 'Khách hàng'} · ${rating['ma_van_don'] ?? ''}',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12.5),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(note, style: const TextStyle(height: 1.45)),
          ],
          const SizedBox(height: 10),
          Text(
            _dateTime(rating['ngay_tao']),
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

String _role(dynamic value) => switch ('$value') {
  'ADMIN' => 'Quản trị viên',
  'KHACH_HANG' => 'Khách hàng',
  'QUAN_LY_KHO' => 'Quản lý kho',
  'NHAN_VIEN_KHO' => 'Nhân viên kho',
  'VAN_CHUYEN' => 'Vận chuyển',
  'NHAN_VIEN_LAY_HANG' => 'Nhân viên lấy hàng',
  'NHAN_VIEN_GIAO_HANG' => 'Nhân viên giao hàng',
  _ => 'Shipper',
};

String _money(dynamic value) {
  final amount = (value as num?)?.round() ?? 0;
  return '${amount.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]}.')}đ';
}

String _walletStatus(dynamic value) => switch ('$value') {
  'DA_DUYET' => 'Đã duyệt',
  'TU_CHOI' => 'Đã từ chối',
  _ => 'Chờ duyệt',
};

String _ownerType(dynamic value) => switch ('$value') {
  'KHACH_HANG' => 'Khách hàng',
  'NHAN_VIEN_LAY_HANG' => 'Nhân viên lấy hàng',
  'NHAN_VIEN_GIAO_HANG' => 'Nhân viên giao hàng',
  'VAN_CHUYEN' => 'Nhân viên vận chuyển',
  'QUAN_LY_KHO' => 'Quản lý kho',
  'NHAN_VIEN_KHO' => 'Nhân viên kho',
  _ => 'Nhân viên',
};

String _paymentMethod(dynamic value) => switch ('$value') {
  'CHUYEN_KHOAN' => 'Chuyển khoản',
  'TIEN_MAT' => 'Tiền mặt',
  _ => '$value',
};

String _dateTime(dynamic value) {
  final parsed = DateTime.tryParse('$value')?.toLocal();
  if (parsed == null) return 'Không rõ thời gian';
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(parsed.hour)}:${two(parsed.minute)} '
      '${two(parsed.day)}/${two(parsed.month)}/${parsed.year}';
}
