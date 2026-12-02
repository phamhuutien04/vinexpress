import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/admin_service.dart';
import '../../services/customer_auth_service.dart';
import '../../widgets/address_input.dart';
import '../../widgets/evidence_image_dialog.dart';
import '../auth/login_screen.dart';
import 'admin_authenticator_settings_screen.dart';

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  final _service = AdminService();
  int _selected = 0;
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _overview = {};
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _warehouses = [];
  List<Map<String, dynamic>> _regions = [];
  List<Map<String, dynamic>> _walletRequests = [];
  List<Map<String, dynamic>> _transportIncidents = [];
  List<Map<String, dynamic>> _ratings = [];
  Map<String, dynamic> _shippingFeeConfig = const {
    'phi_xe_may_moi_km': 5000,
    'phi_xe_tai': 30000,
    'phi_moi_kg': 3000,
    'phan_tram_san': 20,
  };

  static const _titles = [
    'Tổng quan',
    'Nhân viên',
    'Khách hàng',
    'Đơn hàng',
    'Kho hàng',
    'Duyệt ví',
    'Sự cố',
    'Đánh giá',
    'Bảo mật',
  ];
  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.dashboard_outlined),
      selectedIcon: Icon(Icons.dashboard),
      label: 'Tổng quan',
    ),
    NavigationDestination(
      icon: Icon(Icons.badge_outlined),
      selectedIcon: Icon(Icons.badge),
      label: 'Nhân viên',
    ),
    NavigationDestination(
      icon: Icon(Icons.groups_outlined),
      selectedIcon: Icon(Icons.groups),
      label: 'Khách hàng',
    ),
    NavigationDestination(
      icon: Icon(Icons.local_shipping_outlined),
      selectedIcon: Icon(Icons.local_shipping),
      label: 'Đơn hàng',
    ),
    NavigationDestination(
      icon: Icon(Icons.warehouse_outlined),
      selectedIcon: Icon(Icons.warehouse),
      label: 'Kho hàng',
    ),
    NavigationDestination(
      icon: Icon(Icons.account_balance_wallet_outlined),
      selectedIcon: Icon(Icons.account_balance_wallet),
      label: 'Duyệt ví',
    ),
    NavigationDestination(
      icon: Icon(Icons.report_problem_outlined),
      selectedIcon: Icon(Icons.report_problem_rounded),
      label: 'Sự cố',
    ),
    NavigationDestination(
      icon: Icon(Icons.star_outline_rounded),
      selectedIcon: Icon(Icons.star_rounded),
      label: 'Đánh giá',
    ),
    NavigationDestination(
      icon: Icon(Icons.security_outlined),
      selectedIcon: Icon(Icons.security_rounded),
      label: 'Bảo mật',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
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
      ]);
      if (!mounted) return;
      setState(() {
        _overview = result[0] as Map<String, dynamic>;
        _employees = result[1] as List<Map<String, dynamic>>;
        _customers = result[2] as List<Map<String, dynamic>>;
        _orders = result[3] as List<Map<String, dynamic>>;
        _warehouses = result[4] as List<Map<String, dynamic>>;
        _regions = result[5] as List<Map<String, dynamic>>;
        _walletRequests = result[6] as List<Map<String, dynamic>>;
        _transportIncidents = result[7] as List<Map<String, dynamic>>;
        _shippingFeeConfig = result[8] as Map<String, dynamic>;
        _ratings = result[9] as List<Map<String, dynamic>>;
      });
    } on AdminServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 900;
        final colors = Theme.of(context).colorScheme;
        final pageScaffold = Scaffold(
          backgroundColor: colors.surface,
          appBar: AppBar(
            toolbarHeight: 76,
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            titleSpacing: desktop ? 28 : 20,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _selected == 0 ? 'Bảng điều hành' : _titles[_selected],
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (desktop)
                  Text(
                    'VinExpress · Quản trị vận hành',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
            actions: desktop
                ? const []
                : [
                    IconButton(
                      tooltip: 'Làm mới',
                      onPressed: _loading ? null : _loadAll,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: 'Đăng xuất',
                      onPressed: _confirmLogout,
                      icon: const Icon(Icons.logout_rounded),
                    ),
                  ],
          ),
          body: _body(),
          floatingActionButton: switch (_selected) {
            1 => FloatingActionButton.extended(
              onPressed: _showCreateEmployee,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Tạo nhân viên'),
            ),
            4 => FloatingActionButton.extended(
              onPressed: _showCreateWarehouse,
              icon: const Icon(Icons.add_business),
              label: const Text('Thêm kho'),
            ),
            _ => null,
          },
          bottomNavigationBar: desktop
              ? null
              : NavigationBar(
                  backgroundColor: colors.surface,
                  indicatorColor: AppColors.primary.withValues(alpha: .14),
                  labelBehavior:
                      NavigationDestinationLabelBehavior.onlyShowSelected,
                  selectedIndex: _selected,
                  onDestinationSelected: (value) {
                    setState(() => _selected = value);
                  },
                  destinations: _destinations,
                ),
        );
        if (!desktop) return pageScaffold;
        final expanded = constraints.maxWidth >= 1160;
        return Scaffold(
          backgroundColor: colors.surface,
          body: SafeArea(
            child: Row(
              children: [
                _AdminSidebar(
                  selectedIndex: _selected,
                  expanded: expanded,
                  destinations: _destinations,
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
    if (_loading) return const _AdminLoadingState();
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE3E9E9)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.admin_panel_settings_outlined, size: 52),
                const SizedBox(height: 14),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _loadAll,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tải lại dữ liệu'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return switch (_selected) {
      0 => _AdminOverview(
        data: _overview,
        orders: _orders,
        walletRequests: _walletRequests,
        shippingFeeConfig: _shippingFeeConfig,
        onRefresh: _loadAll,
        onEditCommission: _showShipperCommissionDialog,
      ),
      1 => _EmployeeList(employees: _employees, onAction: _updateEmployee),
      2 => _CustomerList(customers: _customers),
      3 => _OrderList(orders: _orders, service: _service),
      4 => _WarehouseList(warehouses: _warehouses, employees: _employees),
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
      7 => _AdminRatingList(ratings: _ratings),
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
    try {
      switch (action) {
        case 'approve':
          await _service.updateEmployee(
            employeeId: (employee['id'] as num).toInt(),
            approvalStatus: 'DA_DUYET',
          );
          break;
        case 'reject':
          await _service.updateEmployee(
            employeeId: (employee['id'] as num).toInt(),
            approvalStatus: 'TU_CHOI',
          );
          break;
        case 'lock':
          await _service.updateEmployee(
            employeeId: (employee['id'] as num).toInt(),
            accountStatus: 'TAM_KHOA',
          );
          break;
        case 'unlock':
          await _service.updateEmployee(
            employeeId: (employee['id'] as num).toInt(),
            accountStatus: 'HOAT_DONG',
          );
          break;
      }
      await _loadAll();
    } on AdminServiceException catch (error) {
      if (mounted) _showError(error.message);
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

class _AdminSidebar extends StatelessWidget {
  const _AdminSidebar({
    required this.selectedIndex,
    required this.expanded,
    required this.destinations,
    required this.onDestinationSelected,
    required this.onLogout,
  });

  final int selectedIndex;
  final bool expanded;
  final List<NavigationDestination> destinations;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final width = expanded ? 248.0 : 84.0;
    return Container(
      width: width,
      color: const Color(0xFF102B2D),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(expanded ? 20 : 14, 22, 14, 20),
            child: Row(
              mainAxisAlignment: expanded
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.local_shipping_rounded,
                    color: Colors.white,
                  ),
                ),
                if (expanded) ...[
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Text(
                      'VinExpress',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (expanded)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'QUẢN TRỊ VẬN HÀNH',
                  style: TextStyle(
                    color: Color(0xFF8FB2B1),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
            ),
          Expanded(
            child: ListView.separated(
              padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 11),
              itemCount: destinations.length,
              separatorBuilder: (_, _) => const SizedBox(height: 5),
              itemBuilder: (context, index) {
                final destination = destinations[index];
                final selected = selectedIndex == index;
                return Tooltip(
                  message: expanded ? '' : destination.label,
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onDestinationSelected(index),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 48,
                        padding: EdgeInsets.symmetric(
                          horizontal: expanded ? 12 : 0,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? Colors.white.withValues(alpha: .14)
                              : null,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: expanded
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.center,
                          children: [
                            IconTheme(
                              data: IconThemeData(
                                color: selected
                                    ? Colors.white
                                    : const Color(0xFFC2D3D2),
                                size: 22,
                              ),
                              child: selected
                                  ? (destination.selectedIcon ??
                                        destination.icon)
                                  : destination.icon,
                            ),
                            if (expanded) ...[
                              const SizedBox(width: 13),
                              Expanded(
                                child: Text(
                                  destination.label,
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : const Color(0xFFC2D3D2),
                                    fontSize: 14,
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.all(expanded ? 12 : 10),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onLogout,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 48,
                  padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 0),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .13),
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: expanded
                        ? MainAxisAlignment.start
                        : MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.logout_rounded,
                        color: Color(0xFFFFB5AA),
                        size: 21,
                      ),
                      if (expanded) ...[
                        const SizedBox(width: 12),
                        const Text(
                          'Đăng xuất',
                          style: TextStyle(
                            color: Color(0xFFFFCEC7),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminLoadingState extends StatelessWidget {
  const _AdminLoadingState();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const SizedBox(height: 4),
      for (final height in [150.0, 112.0, 280.0]) ...[
        Container(
          height: height,
          margin: const EdgeInsets.only(bottom: 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE7EEEE)),
          ),
        ),
      ],
    ],
  );
}

class _AdminOverview extends StatelessWidget {
  const _AdminOverview({
    required this.data,
    required this.orders,
    required this.walletRequests,
    required this.shippingFeeConfig,
    required this.onRefresh,
    required this.onEditCommission,
  });

  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> walletRequests;
  final Map<String, dynamic> shippingFeeConfig;
  final Future<void> Function() onRefresh;
  final VoidCallback onEditCommission;

  int _number(dynamic value) => (value as num?)?.toInt() ?? 0;

  List<int> get _lastSevenDays {
    final now = DateTime.now();
    return List.generate(7, (index) {
      final day = DateTime(now.year, now.month, now.day - (6 - index));
      return orders.where((order) {
        if (order['trang_thai'] == 'DA_HUY') return false;
        final createdAt = DateTime.tryParse(
          '${order['ngay_tao'] ?? ''}',
        )?.toLocal();
        return createdAt != null &&
            createdAt.year == day.year &&
            createdAt.month == day.month &&
            createdAt.day == day.day;
      }).length;
    });
  }

  List<String> get _lastSevenLabels {
    final now = DateTime.now();
    return List.generate(7, (index) {
      final day = DateTime(now.year, now.month, now.day - (6 - index));
      return '${day.day}/${day.month}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final name = CustomerAuthService.currentEmployee?['ho_ten'] ?? 'Admin';
    final pendingWallets = walletRequests
        .where((item) => item['trang_thai'] == 'CHO_DUYET')
        .length;
    final waiting = _number(data['don_cho_lay']);
    final delivering = _number(data['don_dang_giao']);
    final delivered = _number(data['don_da_giao']);
    final totalOrders = _number(data['tong_don_hang']);
    final revenue =
        (data['tong_doanh_thu_van_chuyen'] as num?)?.toDouble() ?? 0;
    final chartValues = _lastSevenDays;
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 110),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1320),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _OverviewHero(
                    name: '$name',
                    revenue: data['tong_doanh_thu_van_chuyen'],
                  ),
                  const SizedBox(height: 14),
                  _CommissionControl(
                    config: shippingFeeConfig,
                    onEdit: onEditCommission,
                  ),
                  const SizedBox(height: 28),
                  const _SectionTitle(
                    title: 'Sức khỏe hệ thống',
                    subtitle:
                        'Các chỉ số quan trọng được cập nhật theo dữ liệu mới nhất',
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 900
                          ? 4
                          : constraints.maxWidth >= 560
                          ? 2
                          : 1;
                      return GridView.count(
                        crossAxisCount: columns,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio: columns == 1 ? 3.15 : 1.8,
                        children: [
                          _SummaryCard(
                            label: 'Tổng đơn hàng',
                            value: '${data['tong_don_hang'] ?? 0}',
                            icon: Icons.inventory_2_outlined,
                            color: AppColors.primary,
                          ),
                          _SummaryCard(
                            label: 'Khách hàng',
                            value: '${data['tong_khach_hang'] ?? 0}',
                            icon: Icons.groups_outlined,
                            color: colors.secondary,
                          ),
                          _SummaryCard(
                            label: 'Nhân viên',
                            value: '${data['tong_nhan_vien'] ?? 0}',
                            icon: Icons.badge_outlined,
                            color: colors.tertiary,
                          ),
                          _SummaryCard(
                            label: 'Cần xử lý',
                            value:
                                '${_number(data['nhan_vien_cho_duyet']) + pendingWallets}',
                            icon: Icons.notification_important_outlined,
                            color: AppColors.warning,
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 30),
                  const _SectionTitle(
                    title: 'Phân tích vận hành',
                    subtitle: 'Xu hướng đơn mới và cơ cấu trạng thái giao hàng',
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 820;
                      final trend = _TrendChartCard(
                        values: chartValues,
                        labels: _lastSevenLabels,
                      );
                      final status = _StatusChartCard(
                        waiting: waiting,
                        delivering: delivering,
                        delivered: delivered,
                      );
                      if (!wide) {
                        return Column(
                          children: [trend, const SizedBox(height: 12), status],
                        );
                      }
                      return SizedBox(
                        height: 320,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 3, child: trend),
                            const SizedBox(width: 14),
                            Expanded(flex: 2, child: status),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 30),
                  _OperationalMetricsPanel(
                    totalOrders: totalOrders,
                    waiting: waiting,
                    delivering: delivering,
                    delivered: delivered,
                    revenue: revenue,
                  ),
                  const SizedBox(height: 30),
                  _AttentionPanel(
                    pendingEmployees: _number(data['nhan_vien_cho_duyet']),
                    pendingWallets: pendingWallets,
                    waitingOrders: waiting,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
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
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 23),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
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

class _OverviewHero extends StatelessWidget {
  const _OverviewHero({required this.name, required this.revenue});

  final String name;
  final dynamic revenue;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: const Color(0xFF113F40),
      borderRadius: BorderRadius.circular(18),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final greeting = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'TRUNG TÂM ĐIỀU HÀNH',
              style: TextStyle(
                color: Color(0xFFB9D9D6),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Chào $name',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Theo dõi đơn hàng, nhân sự và các việc cần xử lý.',
              style: TextStyle(color: Color(0xFFD3E9E7)),
            ),
          ],
        );
        final revenueBlock = Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFF0A5D5B),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF2B8B87)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Doanh thu đã giao',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                _money(revenue),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        );
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [greeting, const SizedBox(height: 18), revenueBlock],
          );
        }
        return Row(
          children: [
            Expanded(child: greeting),
            const SizedBox(width: 20),
            revenueBlock,
          ],
        );
      },
    ),
  );
}

class _CommissionControl extends StatelessWidget {
  const _CommissionControl({required this.config, required this.onEdit});

  final Map<String, dynamic> config;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final info = Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.percent_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cấu hình phí & chiết khấu',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      _feeSummary(config),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          );
          final action = OutlinedButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Chỉnh phí'),
          );
          return compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [info, const SizedBox(height: 12), action],
                )
              : Row(
                  children: [
                    Expanded(child: info),
                    const SizedBox(width: 18),
                    action,
                  ],
                );
        },
      ),
    );
  }
}

String _feeSummary(Map<String, dynamic> config) {
  int amount(String key, int fallback) =>
      (config[key] as num?)?.round() ?? fallback;
  final percent = (config['phan_tram_san'] as num?)?.toDouble() ?? 20;
  return '${_money(amount('phi_xe_may_moi_km', 5000))}/km · '
      '${_money(amount('phi_xe_tai', 30000))} xe tải · '
      '${_money(amount('phi_moi_kg', 3000))}/kg · '
      '${percent.toStringAsFixed(percent == percent.roundToDouble() ? 0 : 2)}% sàn';
}

class _TrendChartCard extends StatelessWidget {
  const _TrendChartCard({required this.values, required this.labels});

  final List<int> values;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final total = values.fold<int>(0, (sum, value) => sum + value);
    return _AnalyticsCard(
      title: 'Đơn hàng 7 ngày',
      subtitle: '$total đơn hợp lệ trong tuần gần nhất',
      child: SizedBox(
        height: 190,
        child: Semantics(
          label:
              'Biểu đồ đơn hàng 7 ngày: ${List.generate(values.length, (index) => '${labels[index]} ${values[index]} đơn').join(', ')}',
          child: _WeeklyBarChart(values: values, labels: labels),
        ),
      ),
    );
  }
}

class _WeeklyBarChart extends StatelessWidget {
  const _WeeklyBarChart({required this.values, required this.labels});
  final List<int> values;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final maxValue = math.max(1, values.fold<int>(0, math.max));
    final ceiling = maxValue * 1.25;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(values.length, (index) {
        final value = values[index];
        final selected = value == maxValue && value > 0;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                SizedBox(
                  height: 18,
                  child: value == 0
                      ? null
                      : Text(
                          '$value',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: selected
                                ? AppColors.primary
                                : colors.onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
                const SizedBox(height: 7),
                Expanded(
                  child: Container(
                    alignment: Alignment.bottomCenter,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: FractionallySizedBox(
                      heightFactor: value == 0 ? .05 : value / ceiling,
                      child: Container(
                        width: 28,
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.primary
                              : AppColors.primary.withValues(alpha: .42),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  labels[index],
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _StatusChartCard extends StatelessWidget {
  const _StatusChartCard({
    required this.waiting,
    required this.delivering,
    required this.delivered,
  });

  final int waiting;
  final int delivering;
  final int delivered;

  @override
  Widget build(BuildContext context) {
    final values = [waiting, delivering, delivered];
    const chartColors = [AppColors.warning, AppColors.info, AppColors.success];
    final total = values.fold<int>(0, (sum, value) => sum + value);
    return _AnalyticsCard(
      title: 'Trạng thái đơn',
      subtitle: '$total đơn trong luồng vận hành',
      child: SizedBox(
        height: 190,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final chartSize = math.min(
              150.0,
              math.max(106.0, constraints.maxWidth - 142),
            );
            return Row(
              children: [
                Expanded(
                  child: Center(
                    child: SizedBox.square(
                      dimension: chartSize,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(
                            child: Semantics(
                              label:
                                  'Chờ lấy $waiting, đang giao $delivering, đã giao $delivered',
                              child: CustomPaint(
                                painter: _DonutChartPainter(
                                  values: values,
                                  colors: chartColors,
                                  trackColor: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                                ),
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$total',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                'đơn',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ChartLegend(
                      color: chartColors[0],
                      label: 'Chờ lấy',
                      value: waiting,
                    ),
                    const SizedBox(height: 13),
                    _ChartLegend(
                      color: chartColors[1],
                      label: 'Đang giao',
                      value: delivering,
                    ),
                    const SizedBox(height: 13),
                    _ChartLegend(
                      color: chartColors[2],
                      label: 'Đã giao',
                      value: delivered,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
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
    final completion = totalOrders == 0 ? 0 : delivered * 100 / totalOrders;
    final averageFee = delivered == 0 ? 0 : revenue / delivered;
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
        AppColors.info,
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
        const Color(0xFF7165D8),
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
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
              const Text(
                'Chỉ số vận hành',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Không bao gồm đơn đã hủy',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: columns == 1 ? 4.2 : 2.25,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .06),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AnalyticsCard extends StatelessWidget {
  const _AnalyticsCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend({
    required this.color,
    required this.label,
    required this.value,
  });
  final Color color;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 8),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(width: 8),
      Text('$value', style: const TextStyle(fontWeight: FontWeight.w800)),
    ],
  );
}

class _AttentionPanel extends StatelessWidget {
  const _AttentionPanel({
    required this.pendingEmployees,
    required this.pendingWallets,
    required this.waitingOrders,
  });
  final int pendingEmployees;
  final int pendingWallets;
  final int waitingOrders;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Tài khoản chờ duyệt', pendingEmployees, Icons.badge_outlined),
      (
        'Yêu cầu ví chờ xử lý',
        pendingWallets,
        Icons.account_balance_wallet_outlined,
      ),
      ('Đơn đang chờ lấy', waitingOrders, Icons.schedule_outlined),
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: .08),
        border: Border.all(color: AppColors.warning.withValues(alpha: .28)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bolt_rounded, color: AppColors.warning),
              SizedBox(width: 9),
              Text(
                'Cần chú ý hôm nay',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 650;
              final widgets = items
                  .map(
                    (item) => _AttentionItem(
                      label: item.$1,
                      value: item.$2,
                      icon: item.$3,
                    ),
                  )
                  .toList();
              return compact
                  ? Column(
                      children: [
                        for (var i = 0; i < widgets.length; i++) ...[
                          widgets[i],
                          if (i < widgets.length - 1) const Divider(height: 22),
                        ],
                      ],
                    )
                  : Row(
                      children: [
                        for (var i = 0; i < widgets.length; i++) ...[
                          Expanded(child: widgets[i]),
                          if (i < widgets.length - 1) const SizedBox(width: 18),
                        ],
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
  });
  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        icon,
        size: 21,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: 10),
      Expanded(child: Text(label)),
      Text(
        '$value',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
      ),
    ],
  );
}

class _DonutChartPainter extends CustomPainter {
  const _DonutChartPainter({
    required this.values,
    required this.colors,
    required this.trackColor,
  });
  final List<int> values;
  final List<Color> colors;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * .36;
    final stroke = math.max(12.0, radius * .28);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final total = values.fold<int>(0, (sum, value) => sum + value);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (total == 0) return;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      if (values[i] == 0) continue;
      final sweep = math.pi * 2 * values[i] / total;
      canvas.drawArc(
        rect,
        start + .025,
        math.max(0, sweep - .05),
        false,
        Paint()
          ..color = colors[i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.trackColor != trackColor;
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
          child: TextField(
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
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Tất cả'),
                  selected: _roleFilter == null,
                  onSelected: (_) => setState(() => _roleFilter = null),
                ),
                ..._roles.map(
                  (role) => ChoiceChip(
                    label: Text(_role(role)),
                    selected: _roleFilter == role,
                    selectedColor: AppColors.primary.withValues(alpha: .18),
                    onSelected: (_) => setState(
                      () => _roleFilter = _roleFilter == role ? null : role,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              needle.isEmpty && _roleFilter == null
                  ? '${filtered.length} nhân viên'
                  : 'Tìm thấy ${filtered.length} nhân viên',
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? _EmployeeSearchEmpty(
                  onClear: () {
                    _searchController.clear();
                    setState(() {
                      _query = '';
                      _roleFilter = null;
                    });
                  },
                )
              : _AdminPagedList(
                  items: filtered,
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 100),
                  itemBuilder: (_, item) {
                    final pending = item['trang_thai_duyet'] == 'CHO_DUYET';
                    final locked = item['trang_thai'] != 'HOAT_DONG';
                    final name = '${item['ho_ten'] ?? ''}'.trim();
                    return Card(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Text(
                            name.isEmpty
                                ? '?'
                                : name.substring(0, 1).toUpperCase(),
                          ),
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${_role(item['vai_tro'])} • ${item['email']}\n'
                          '${item['so_dien_thoai']} • ${_approvalStatusLabel('${item['trang_thai_duyet'] ?? ''}')}'
                          '${item['ten_kho'] == null ? '' : '\nKho: ${item['ten_kho']}'}',
                        ),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) => widget.onAction(item, value),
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
                            PopupMenuItem(
                              value: locked ? 'unlock' : 'lock',
                              child: Text(
                                locked ? 'Mở khóa' : 'Khóa tài khoản',
                              ),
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

class _EmployeeSearchEmpty extends StatelessWidget {
  const _EmployeeSearchEmpty({required this.onClear});
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.person_search_outlined,
          size: 52,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 12),
        const Text('Không tìm thấy nhân viên phù hợp.'),
        TextButton(onPressed: onClear, child: const Text('Xóa bộ lọc')),
      ],
    ),
  );
}

String _approvalStatusLabel(String status) => switch (status) {
  'DA_DUYET' => 'Đã duyệt',
  'CHO_DUYET' => 'Chờ duyệt',
  'TU_CHOI' => 'Đã từ chối',
  'KHOA' => 'Đã khóa',
  _ => status.isEmpty ? 'Chưa xác định' : status.replaceAll('_', ' '),
};

class _CustomerList extends StatelessWidget {
  const _CustomerList({required this.customers});
  final List<Map<String, dynamic>> customers;

  @override
  Widget build(BuildContext context) => _AdminPagedList(
    items: customers,
    padding: const EdgeInsets.all(16),
    itemBuilder: (_, item) {
      return Card(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        margin: const EdgeInsets.only(bottom: 10),
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person_outline)),
          title: Text(
            '${item['ho_ten']}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text('${item['email']}\n${item['so_dien_thoai']}'),
          trailing: Text('${item['tong_don']} đơn'),
        ),
      );
    },
  );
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
    final colors = Theme.of(context).colorScheme;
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Tìm mã vận đơn, khách hàng, người nhận, shipper...',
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
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              needle.isEmpty && _statusFilter == null
                  ? '${filtered.length} đơn hàng'
                  : 'Tìm thấy ${filtered.length} đơn hàng',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ).copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Tất cả'),
                  selected: _statusFilter == null,
                  onSelected: (_) => setState(() => _statusFilter = null),
                ),
                ..._statuses.map(
                  (status) => ChoiceChip(
                    label: Text(_orderStatusLabel(status)),
                    selected: _statusFilter == status,
                    selectedColor: _orderStatusColor(
                      status,
                    ).withValues(alpha: .18),
                    onSelected: (_) => setState(
                      () => _statusFilter = _statusFilter == status
                          ? null
                          : status,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? _OrderSearchEmpty(
                  onClear: () {
                    _searchController.clear();
                    setState(() {
                      _query = '';
                      _statusFilter = null;
                    });
                  },
                )
              : _AdminPagedList(
                  items: filtered,
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                  itemBuilder: (_, item) {
                    return Card(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      child: ListTile(
                        onTap: () => _showOrderTimeline(context, item),
                        leading: const CircleAvatar(
                          child: Icon(Icons.local_shipping_outlined),
                        ),
                        title: Text(
                          '${item['ma_van_don']}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${item['khach_hang_ten']} → ${item['nguoi_nhan_ten']}',
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 7,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _OrderStatusBadge(
                                    status: '${item['trang_thai'] ?? ''}',
                                  ),
                                  Text(
                                    '${item['shipper_ten'] ?? 'Chưa có shipper'}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        isThreeLine: true,
                        trailing: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _money(item['phi_van_chuyen']),
                              style: const TextStyle(
                                color: AppColors.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.primary,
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

class _OrderSearchEmpty extends StatelessWidget {
  const _OrderSearchEmpty({required this.onClear});
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 52,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          const Text('Không tìm thấy đơn hàng phù hợp.'),
          const SizedBox(height: 12),
          TextButton(onPressed: onClear, child: const Text('Xóa bộ lọc')),
        ],
      ),
    ),
  );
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
          tooltip: 'Tải lại nhật ký',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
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
    onRefresh: onRefresh,
    child: incidents.isEmpty
        ? ListView(
            children: const [
              SizedBox(height: 150),
              Icon(Icons.verified_outlined, size: 60, color: AppColors.success),
              SizedBox(height: 12),
              Center(child: Text('Chưa có báo cáo sự cố vận chuyển')),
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
    final pending = incident['trang_thai'] == 'CHO_DUYET';
    final color = switch (incident['trang_thai']) {
      'DA_DUYET' => AppColors.success,
      'TU_CHOI' => AppColors.error,
      _ => AppColors.warning,
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: Card(
          margin: const EdgeInsets.only(bottom: 12),
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: color.withValues(alpha: .14),
                      child: Icon(Icons.report_problem_rounded, color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${incident['ma_chuyen']} • ${_incidentType(incident['loai_su_co'])}',
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          Text(
                            '${incident['tai_xe_ten']} • Xe ${incident['bien_so_xe']} • ${_dateTime(incident['ngay_tao'])}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        _incidentStatus(incident['trang_thai']),
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 26),
                Text(
                  '${incident['mo_ta']}',
                  style: const TextStyle(height: 1.45),
                ),
                if ('${incident['ghi_chu_admin'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Ghi chú Admin: ${incident['ghi_chu_admin']}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Xem minh chứng'),
                    ),
                    if (pending)
                      OutlinedButton(
                        onPressed: () => onProcess(incident, 'TU_CHOI'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                        ),
                        child: const Text('Từ chối'),
                      ),
                    if (pending)
                      FilledButton.icon(
                        onPressed: () => onProcess(incident, 'DUYET'),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Duyệt'),
                      ),
                  ],
                ),
              ],
            ),
          ),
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
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .18),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.price_check_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 13),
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
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Trạng thái',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      _filterChip('Chờ duyệt', 'CHO_DUYET'),
                      _filterChip('Đã duyệt', 'DA_DUYET'),
                      _filterChip('Từ chối', 'TU_CHOI'),
                      _filterChip('Tất cả', null),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          if (requests.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: _WalletEmptyState(),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
              sliver: SliverList.builder(
                itemCount: pageRequests.length,
                itemBuilder: (_, index) => _WalletRequestCard(
                  request: pageRequests[index],
                  onProcess: widget.onProcess,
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
    final isTopUp = request['loai'] == 'NAP_TIEN';
    final isPending = request['trang_thai'] == 'CHO_DUYET';
    final statusColor = switch (request['trang_thai']) {
      'DA_DUYET' => Colors.green,
      'TU_CHOI' => AppColors.error,
      _ => Colors.orange,
    };

    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: (isTopUp ? Colors.green : Colors.blue)
                      .withValues(alpha: .12),
                  child: Icon(
                    isTopUp
                        ? Icons.south_west_rounded
                        : Icons.north_east_rounded,
                    color: isTopUp ? Colors.green : Colors.blue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTopUp ? 'Nạp tiền vào ví' : 'Rút tiền khỏi ví',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '#${request['id']} • ${_dateTime(request['ngay_tao'])}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  _money(request['so_tien']),
                  style: TextStyle(
                    color: isTopUp ? Colors.green.shade700 : Colors.blue,
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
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
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    _walletStatus(request['trang_thai']),
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Spacer(),
                if (isPending) ...[
                  OutlinedButton.icon(
                    onPressed: () => _showWithdrawalQr(context, request),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                    label: const Text('Tạo QR'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => onProcess(request, 'TU_CHOI'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                    ),
                    child: const Text('Từ chối'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => onProcess(request, 'DUYET'),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Duyệt'),
                  ),
                ],
              ],
            ),
            if ('${request['ly_do_tu_choi'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Lý do: ${request['ly_do_tu_choi']}',
                style: const TextStyle(color: AppColors.error),
              ),
            ],
          ],
        ),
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

class _WalletEmptyState extends StatelessWidget {
  const _WalletEmptyState();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.task_alt_rounded,
            size: 58,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          const SizedBox(height: 12),
          const Text(
            'Không có yêu cầu phù hợp',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Các yêu cầu nạp và rút tiền sẽ xuất hiện tại đây.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
}

class _WarehouseList extends StatelessWidget {
  const _WarehouseList({required this.warehouses, required this.employees});
  final List<Map<String, dynamic>> warehouses;
  final List<Map<String, dynamic>> employees;

  void _showDetails(BuildContext context, Map<String, dynamic> warehouse) {
    final warehouseId = (warehouse['id'] as num).toInt();
    final staff = employees
        .where((item) => (item['kho_hang_id'] as num?)?.toInt() == warehouseId)
        .toList();
    final managers = staff
        .where((item) => item['vai_tro'] == 'QUAN_LY_KHO')
        .toList();
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('${warehouse['ten_kho']}'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.warehouse_outlined),
                  ),
                  title: Text(
                    '${warehouse['ma_kho']} • Kho cấp ${warehouse['cap_kho']}',
                  ),
                  subtitle: Text('${warehouse['dia_chi']}'),
                ),
                const Divider(),
                Text(
                  'Quản lý kho',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                if (managers.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.person_off_outlined),
                      title: Text('Kho chưa có quản lý'),
                    ),
                  )
                else
                  ...managers.map(
                    (manager) => Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.primary,
                          child: Icon(
                            Icons.manage_accounts,
                            color: Colors.white,
                          ),
                        ),
                        title: Text(
                          '${manager['ho_ten']}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${manager['email'] ?? 'Chưa có email'}\n'
                          '${manager['so_dien_thoai']} • ${manager['trang_thai_duyet']}',
                        ),
                        isThreeLine: true,
                        trailing: Text('${manager['trang_thai']}'),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Text('Tổng nhân sự thuộc kho: ${staff.length}'),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (warehouses.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warehouse_outlined, size: 58),
            SizedBox(height: 10),
            Text('Chưa có kho hàng'),
          ],
        ),
      );
    }
    return _AdminPagedList(
      items: warehouses,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      itemBuilder: (_, item) {
        final level = (item['cap_kho'] as num?)?.toInt() ?? 1;
        final color = level == 1 ? AppColors.primary : Colors.blue;
        return Card(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          margin: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _showDetails(context, item),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.warehouse_outlined, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${item['ten_kho']}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Cấp $level',
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text('${item['ma_kho']} • ${item['tinh_thanh']}'),
                        Text(
                          '${item['dia_chi']}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (level == 2) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Trực thuộc: ${item['ten_kho_trung_tam'] ?? 'Chưa xác định'}',
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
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

  void _syncWarehouseRegion() {
    if (_warehouseId == null) {
      _regionId = null;
      return;
    }
    final warehouse = widget.warehouses.firstWhere(
      (item) => (item['id'] as num).toInt() == _warehouseId,
    );
    _regionId = (warehouse['khu_vuc_id'] as num?)?.toInt();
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
                  initialValue: _warehouseId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Kho làm việc',
                    prefixIcon: Icon(Icons.warehouse_outlined),
                  ),
                  items: widget.warehouses.map((warehouse) {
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
    final average = widget.ratings.isEmpty
        ? 0.0
        : widget.ratings.fold<num>(
                0,
                (sum, item) => sum + ((item['diem_danh_gia'] as num?) ?? 0),
              ) /
              widget.ratings.length;
    final totalPages = items.isEmpty ? 1 : (items.length / _pageSize).ceil();
    final page = _page.clamp(0, totalPages - 1);
    final pageItems = items.skip(page * _pageSize).take(_pageSize).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.primary10,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.star_rounded,
                color: Color(0xFFFFA000),
                size: 42,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      average.toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${widget.ratings.length} lượt đánh giá từ khách hàng',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          onChanged: (value) => setState(() {
            _query = value;
            _page = 0;
          }),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'Tìm mã đơn, khách hàng, shipper hoặc nhận xét...',
          ),
        ),
        const SizedBox(height: 12),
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
                onSelected: (_) => setState(() {
                  _score = score;
                  _page = 0;
                }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          '${items.length} đánh giá',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: Text('Chưa có đánh giá phù hợp.')),
          )
        else
          ...pageItems.map((rating) => _RatingCard(rating: rating)),
        if (items.length > _pageSize) ...[
          const SizedBox(height: 8),
          Row(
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
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Trang ${page + 1}/$totalPages'),
              ),
              FilledButton.icon(
                onPressed: page >= totalPages - 1
                    ? null
                    : () => setState(() => _page = page + 1),
                icon: const Icon(Icons.chevron_right_rounded),
                label: const Text('Sau'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _RatingCard extends StatelessWidget {
  const _RatingCard({required this.rating});
  final Map<String, dynamic> rating;

  @override
  Widget build(BuildContext context) {
    final score = (rating['diem_danh_gia'] as num?)?.toInt() ?? 0;
    final note = '${rating['binh_luan'] ?? ''}'.trim();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${rating['shipper_ten'] ?? 'Chưa xác định shipper'}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                ...List.generate(
                  5,
                  (index) => Icon(
                    index < score
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: const Color(0xFFFFA000),
                    size: 19,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              '${rating['khach_hang_ten'] ?? 'Khách hàng'} · ${rating['ma_van_don'] ?? ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (note.isNotEmpty) ...[const SizedBox(height: 12), Text(note)],
            const SizedBox(height: 10),
            Text(
              _dateTime(rating['ngay_tao']),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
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
