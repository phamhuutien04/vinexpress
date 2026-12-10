import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../core/theme/theme_provider.dart';
import '../../services/customer_auth_service.dart';
import '../../services/transport_driver_service.dart';
import '../../widgets/account_settings_card.dart';
import '../../widgets/evidence_image_dialog.dart';
import '../auth/login_screen.dart';
import '../shared/employee_notifications_screen.dart';
import '../shared/support_chat_screen.dart';
import 'transport_driver_navigation_screen.dart';
import 'transport_incident_report_screen.dart';
import 'widgets/transport_driver_design.dart';

class TransportDriverHomeScreen extends StatefulWidget {
  const TransportDriverHomeScreen({super.key});

  @override
  State<TransportDriverHomeScreen> createState() =>
      _TransportDriverHomeScreenState();
}

class _TransportDriverHomeScreenState extends State<TransportDriverHomeScreen> {
  final _service = TransportDriverService();
  int _tab = 0;
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _profile = {};
  List<Map<String, dynamic>> _trips = [];
  List<Map<String, dynamic>> _incidents = [];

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
      final result = await Future.wait([
        _service.getProfile(),
        _service.getTrips(),
        _service.getIncidents(),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = result[0] as Map<String, dynamic>;
        _trips = result[1] as List<Map<String, dynamic>>;
        _incidents = result[2] as List<Map<String, dynamic>>;
      });
    } on TransportDriverException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static const _titles = <String>[
    'Lộ trình vận chuyển',
    'Lịch sử chuyến',
    'Báo cáo sự cố',
    'Tài khoản tài xế',
  ];

  static const _subtitles = <String>[
    'Theo dõi chặng đường và cập nhật tiến độ xe tải',
    'Tra cứu các chuyến liên kho đã hoàn thành hoặc hủy',
    'Theo dõi phản hồi Admin cho các sự cố đã gửi',
    'Thông tin cá nhân và phương tiện được phân công',
  ];

  Future<void> _confirmAndLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout_rounded, color: AppColors.error),
        title: const Text('Đăng xuất tài khoản'),
        content: const Text(
          'Bạn có chắc muốn đăng xuất khỏi tài khoản tài xế vận chuyển?',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Ở lại'),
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

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final name = '${_profile['ho_ten'] ?? 'Tài xế xe tải'}';
    final activeTrips = _trips
        .where(
          (trip) => !['DA_HOAN_THANH', 'DA_HUY'].contains(trip['trang_thai']),
        )
        .toList();
    final historyTrips = _trips
        .where(
          (trip) => ['DA_HOAN_THANH', 'DA_HUY'].contains(trip['trang_thai']),
        )
        .toList();
    final pendingIncidentsCount = _incidents
        .where(
          (item) =>
              item['trang_thai'] != 'DA_DUYET' &&
              item['trang_thai'] != 'TU_CHOI',
        )
        .length;

    Widget buildBody() {
      if (_loading) return const DriverLoadingSkeleton();
      if (_error != null) {
        return _ErrorView(message: _error!, onRetry: _load);
      }
      return IndexedStack(
        index: _tab,
        children: [
          _TripsView(
            profile: _profile,
            trips: activeTrips,
            onUpdate: _updateTrip,
            onRefresh: _load,
          ),
          _TripHistoryView(trips: historyTrips, onRefresh: _load),
          _DriverIncidentView(incidents: _incidents, onRefresh: _load),
          _DriverAccount(
            profile: _profile,
            name: name,
            trips: _trips,
            incidentsCount: _incidents.length,
            onRefresh: _load,
            onLogout: _confirmAndLogout,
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
                _DriverDesktopSidebar(
                  width: wide ? 264 : 232,
                  selectedTab: _tab,
                  driverName: name,
                  plate: _profile['bien_so_xe']?.toString(),
                  activeTripsCount: activeTrips.length,
                  pendingIncidentsCount: pendingIncidentsCount,
                  onSelectTab: (v) => setState(() => _tab = v),
                  onLogout: _confirmAndLogout,
                ),
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        height: 74,
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          border: Border(
                            bottom: BorderSide(
                              color: colors.outlineVariant.withValues(
                                alpha: isDark ? 0.45 : 0.65,
                              ),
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
                                    _titles[_tab],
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
                                    _subtitles[_tab],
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
                            if (_profile['bien_so_xe'] != null)
                              DriverStatusBadge(
                                label: DriverUi.vehicleStatusLabel(
                                  _profile['xe_trang_thai'],
                                ),
                                color: DriverUi.vehicleStatusColor(
                                  _profile['xe_trang_thai'],
                                ),
                                showDot: true,
                              ),
                          ],
                        ),
                      ),
                      Expanded(child: buildBody()),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: colors.surfaceContainerLowest,
          appBar: AppBar(
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleSpacing: 16,
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(
                height: 1,
                color: colors.outlineVariant.withValues(
                  alpha: isDark ? 0.4 : 0.65,
                ),
              ),
            ),
            title: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: DriverUi.accentGradient,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.local_shipping_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _titles[_tab],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Text(
                        _profile['bien_so_xe'] != null
                            ? 'VinExpress · ${_profile['bien_so_xe']}'
                            : 'VinExpress · Vận chuyển',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: const [
              SupportChatButton(),
              EmployeeNotificationBellButton(),
              SizedBox(width: 6),
            ],
          ),
          body: buildBody(),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            indicatorColor: AppColors.primary.withValues(alpha: 0.16),
            onDestinationSelected: (value) => setState(() => _tab = value),
            destinations: [
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: activeTrips.isNotEmpty,
                  label: Text('${activeTrips.length}'),
                  backgroundColor: AppColors.primary,
                  child: const Icon(Icons.local_shipping_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: activeTrips.isNotEmpty,
                  label: Text('${activeTrips.length}'),
                  backgroundColor: AppColors.primary,
                  child: const Icon(
                    Icons.local_shipping_rounded,
                    color: AppColors.primary,
                  ),
                ),
                label: 'Chuyến xe',
              ),
              const NavigationDestination(
                icon: Icon(Icons.history_rounded),
                selectedIcon: Icon(
                  Icons.manage_history_rounded,
                  color: AppColors.primary,
                ),
                label: 'Lịch sử',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: pendingIncidentsCount > 0,
                  label: Text('$pendingIncidentsCount'),
                  backgroundColor: DriverUi.amber,
                  child: const Icon(Icons.report_problem_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: pendingIncidentsCount > 0,
                  label: Text('$pendingIncidentsCount'),
                  backgroundColor: DriverUi.amber,
                  child: const Icon(
                    Icons.report_problem_rounded,
                    color: AppColors.primary,
                  ),
                ),
                label: 'Sự cố',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(
                  Icons.person_rounded,
                  color: AppColors.primary,
                ),
                label: 'Tài khoản',
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _updateTrip(int id, String status) async {
    try {
      await _service.updateTrip(id, status);
      await _load();
    } on TransportDriverException catch (error) {
      if (!mounted) return;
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

class _DriverDesktopSidebar extends StatelessWidget {
  const _DriverDesktopSidebar({
    required this.width,
    required this.selectedTab,
    required this.driverName,
    required this.plate,
    required this.activeTripsCount,
    required this.pendingIncidentsCount,
    required this.onSelectTab,
    required this.onLogout,
  });

  final double width;
  final int selectedTab;
  final String driverName;
  final String? plate;
  final int activeTripsCount;
  final int pendingIncidentsCount;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        0,
        Icons.local_shipping_outlined,
        Icons.local_shipping_rounded,
        'Chuyến xe',
        activeTripsCount > 0 ? '$activeTripsCount' : null,
      ),
      (
        1,
        Icons.history_rounded,
        Icons.manage_history_rounded,
        'Lịch sử chuyến',
        null,
      ),
      (
        2,
        Icons.report_problem_outlined,
        Icons.report_problem_rounded,
        'Báo cáo sự cố',
        pendingIncidentsCount > 0 ? '$pendingIncidentsCount' : null,
      ),
      (
        3,
        Icons.person_outline_rounded,
        Icons.person_rounded,
        'Tài khoản',
        null,
      ),
    ];

    final colors = Theme.of(context).colorScheme;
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
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: DriverUi.accentGradient,
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryShadow,
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.local_shipping_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'VinExpress',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          'Cổng tài xế xe tải',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (plate != null && plate!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DriverLicensePlateBadge(plate: plate),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                'ĐIỀU HƯỚNG',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: items.map((entry) {
                  final idx = entry.$1;
                  final selected = selectedTab == idx;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: selected ? AppColors.primary10 : Colors.transparent,
                      borderRadius: BorderRadius.circular(13),
                      child: InkWell(
                        onTap: () => onSelectTab(idx),
                        borderRadius: BorderRadius.circular(13),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(13),
                            border: selected
                                ? Border.all(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.35,
                                    ),
                                  )
                                : null,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                selected ? entry.$3 : entry.$2,
                                size: 20,
                                color: selected
                                    ? AppColors.primary
                                    : colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Text(
                                  entry.$4,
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
                              if (entry.$5 != null)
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
                                    entry.$5!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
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
                    decoration: const BoxDecoration(
                      gradient: DriverUi.accentGradient,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      DriverUi.initials(driverName),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          driverName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Text(
                          'Tài xế vận chuyển',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 11,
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

class _TripsView extends StatelessWidget {
  const _TripsView({
    required this.profile,
    required this.trips,
    required this.onUpdate,
    required this.onRefresh,
  });

  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> trips;
  final Future<void> Function(int, String) onUpdate;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final waitingCount = trips
        .where(
          (t) =>
              t['trang_thai'] == 'CHO_KHOI_HANH' ||
              t['trang_thai'] == 'DANG_XEP_HANG',
        )
        .length;
    final movingCount = trips.where((t) => t['trang_thai'] == 'DANG_DI').length;
    final arrivedCount = trips.where((t) => t['trang_thai'] == 'DA_DEN').length;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: DriverUi.pagePadding(constraints.maxWidth),
            children: [
              DriverConstrained(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DriverSummary(profile: profile, activeCount: trips.length),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: DriverMetricTile(
                            icon: Icons.schedule_rounded,
                            color: DriverUi.amber,
                            value: '$waitingCount',
                            label: 'Chờ / Xếp hàng',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DriverMetricTile(
                            icon: Icons.local_shipping_rounded,
                            color: AppColors.primary,
                            value: '$movingCount',
                            label: 'Đang chạy',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DriverMetricTile(
                            icon: Icons.warehouse_rounded,
                            color: AppColors.success,
                            value: '$arrivedCount',
                            label: 'Đã đến kho',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    DriverSectionHeader(
                      title: 'Chuyến được phân công',
                      subtitle: trips.isEmpty
                          ? 'Chưa có lộ trình nào đang chờ bạn thực hiện'
                          : 'Kiểm tra niêm phong và cập nhật trạng thái từng chặng',
                      trailing: DriverStatusBadge(
                        label: '${trips.length} chuyến',
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (profile['xe_id'] == null)
                      const DriverEmptyState(
                        icon: Icons.no_transfer_rounded,
                        title: 'Chưa được gán xe tải',
                        subtitle:
                            'Quản lý kho cần phân công phương tiện trước khi bạn nhận chuyến.',
                        accentColor: DriverUi.amber,
                      )
                    else if (trips.isEmpty)
                      const DriverEmptyState(
                        icon: Icons.route_outlined,
                        title: 'Chưa có chuyến xe đang hoạt động',
                        subtitle:
                            'Kéo xuống để làm mới khi quản lý kho tạo và gán chuyến mới cho bạn.',
                      )
                    else
                      ...trips.map(
                        (trip) => _TripCard(trip: trip, onUpdate: onUpdate),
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

class _DriverSummary extends StatelessWidget {
  const _DriverSummary({required this.profile, required this.activeCount});

  final Map<String, dynamic> profile;
  final int activeCount;

  @override
  Widget build(BuildContext context) {
    final name = '${profile['ho_ten'] ?? 'Tài xế xe tải'}';
    final plate = profile['bien_so_xe']?.toString();
    final vehicleStatus = profile['xe_trang_thai'];
    final hour = DateTime.now().hour;
    final greeting = hour < 11
        ? 'Chào buổi sáng'
        : hour < 14
        ? 'Chào buổi trưa'
        : hour < 18
        ? 'Chào buổi chiều'
        : 'Chào buổi tối';

    return DriverHeroCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 600;
          final leftColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.55),
                        width: 1.8,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      DriverUi.initials(name),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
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
                          greeting,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DriverLicensePlateBadge(plate: plate),
                  if (plate != null && plate.trim().isNotEmpty)
                    DriverStatusBadge(
                      label: DriverUi.formatWeight(profile['tai_trong']),
                      color: Colors.white,
                      icon: Icons.scale_rounded,
                      onDark: true,
                    ),
                  if (vehicleStatus != null)
                    DriverStatusBadge(
                      label: DriverUi.vehicleStatusLabel(vehicleStatus),
                      color: DriverUi.vehicleStatusColor(vehicleStatus),
                      showDot: true,
                      onDark: true,
                    ),
                ],
              ),
            ],
          );

          final statusPill = Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF64FFDA).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.navigation_rounded,
                    color: Color(0xFF64FFDA),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 11),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      activeCount == 0
                          ? 'Sẵn sàng nhận tuyến'
                          : '$activeCount chuyến đang xử lý',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      'An toàn là trên hết',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );

          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [leftColumn, const SizedBox(height: 14), statusPill],
            );
          }
          return Row(
            children: [
              Expanded(child: leftColumn),
              const SizedBox(width: 18),
              statusPill,
            ],
          );
        },
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip, required this.onUpdate});

  final Map<String, dynamic> trip;
  final Future<void> Function(int, String) onUpdate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final status = '${trip['trang_thai']}';
    final stages = List<Map<String, dynamic>>.from(
      (trip['chang_duong'] as List?) ?? const [],
    );
    final hasWaitingStage = stages.any(
      (stage) => stage['trang_thai'] == 'CHO_KHOI_HANH',
    );
    final hasCompletedStage = stages.any(
      (stage) => stage['trang_thai'] == 'DA_DEN',
    );
    final next = switch (status) {
      'CHO_KHOI_HANH' || 'DANG_XEP_HANG' => (
        'DANG_DI',
        hasCompletedStage ? 'Chạy chặng quay về' : 'Bắt đầu chạy',
      ),
      'DANG_DI' => ('DA_DEN', 'Đã đến kho'),
      'DA_DEN' when hasWaitingStage => ('DANG_DI', 'Chạy chặng quay về'),
      'DA_DEN' => ('DA_HOAN_THANH', 'Hoàn thành chuyến'),
      _ => null,
    };
    final accent = _TripStatusLabel._color(status);
    final doneStages = stages.where((s) => s['trang_thai'] == 'DA_DEN').length;
    final progress = stages.isEmpty ? 0.0 : doneStages / stages.length;
    final sealed = trip['da_niem_phong'] == true;

    return DriverSurfaceCard(
      margin: const EdgeInsets.only(bottom: 16),
      padding: EdgeInsets.zero,
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 15),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  accent.withValues(alpha: 0.14),
                  accent.withValues(alpha: 0.03),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border(
                bottom: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.34),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(_statusIcon(status), color: Colors.white),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${trip['ma_chuyen']}',
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _InlineMeta(
                                icon: Icons.local_shipping_outlined,
                                text: '${trip['bien_so_xe'] ?? 'Chưa có xe'}',
                              ),
                              _InlineMeta(
                                icon: Icons.inventory_2_outlined,
                                text: '${trip['so_don_hang'] ?? 0} kiện',
                              ),
                              if (sealed)
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.lock_rounded,
                                      size: 14,
                                      color: AppColors.success,
                                    ),
                                    SizedBox(width: 3),
                                    Text(
                                      'Đã niêm phong',
                                      style: TextStyle(
                                        color: AppColors.success,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _TripStatusLabel(status: status),
                  ],
                ),
                if (stages.length > 1) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            backgroundColor: colors.surfaceContainerHighest,
                            valueColor: AlwaysStoppedAnimation(accent),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '$doneStages/${stages.length} chặng',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stages.isEmpty)
                  _MissingRoute(
                    from: '${trip['kho_di_ten'] ?? 'Chưa xác định'}',
                    to: '${trip['kho_den_ten'] ?? 'Chưa xác định'}',
                  )
                else
                  ...stages.map(
                    (stage) => _RouteStage(
                      stage: stage,
                      showStageNumber: stages.length > 1,
                    ),
                  ),
                const SizedBox(height: 6),
                _TripActions(
                  trip: trip,
                  stages: stages,
                  next: next,
                  onUpdate: onUpdate,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _statusIcon(String status) => switch (status) {
    'DANG_DI' => Icons.local_shipping_rounded,
    'DA_DEN' => Icons.warehouse_rounded,
    'DA_HOAN_THANH' => Icons.task_alt_rounded,
    'DANG_XEP_HANG' => Icons.move_to_inbox_rounded,
    _ => Icons.schedule_rounded,
  };
}

class _InlineMeta extends StatelessWidget {
  const _InlineMeta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w600,
            fontSize: 12.5,
          ),
        ),
      ],
    );
  }
}

class _RouteStage extends StatelessWidget {
  const _RouteStage({required this.stage, this.showStageNumber = true});

  final Map<String, dynamic> stage;
  final bool showStageNumber;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final stageStatus = '${stage['trang_thai'] ?? 'CHO_KHOI_HANH'}';
    final color = _stageColor(stageStatus);
    final moving = stageStatus == 'DANG_DI';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: moving
            ? AppColors.primary.withValues(alpha: 0.055)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: moving
              ? AppColors.primary.withValues(alpha: 0.42)
              : colors.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: moving
                      ? AppColors.primary.withValues(alpha: 0.14)
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  showStageNumber
                      ? 'CHẶNG ${stage['thu_tu_chuyen'] ?? ''}'
                      : 'TUYẾN THẲNG',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                    letterSpacing: 0.6,
                    color: moving ? AppColors.primary : colors.onSurface,
                  ),
                ),
              ),
              const Spacer(),
              DriverStatusBadge(
                label: _stageStatus(stageStatus),
                color: color,
                showDot: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(top: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.primary,
                            width: 3,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Container(
                          width: 2.2,
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [AppColors.primary, color],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      Icon(Icons.location_on_rounded, color: color, size: 20),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _WarehousePoint(
                        label: 'Xuất phát',
                        name: '${stage['kho_di_ten'] ?? 'Chưa xác định'}',
                        code: '${stage['kho_di_ma'] ?? ''}',
                        address: '${stage['kho_di_dia_chi'] ?? ''}',
                      ),
                      const SizedBox(height: 14),
                      _WarehousePoint(
                        label: 'Điểm đến',
                        name: '${stage['kho_den_ten'] ?? 'Chưa xác định'}',
                        code: '${stage['kho_den_ma'] ?? ''}',
                        address: '${stage['kho_den_dia_chi'] ?? ''}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (stage['ngay_den_du_kien'] != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.event_available_outlined,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Dự kiến đến: ${_formatDate(stage['ngay_den_du_kien'])}',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _stageStatus(String stageStatus) {
    if (stageStatus == 'DA_DEN') return 'Đã đến';
    if (stageStatus == 'DANG_DI') return 'Đang di chuyển';
    return 'Chờ khởi hành';
  }

  static Color _stageColor(String stageStatus) {
    if (stageStatus == 'DA_DEN') return AppColors.success;
    if (stageStatus == 'DANG_DI') return AppColors.primary;
    return AppColors.textSecondary;
  }

  static String _formatDate(dynamic raw) {
    final value = DateTime.tryParse('$raw')?.toLocal();
    if (value == null) return '$raw';
    String two(int number) => number.toString().padLeft(2, '0');
    return '${two(value.hour)}:${two(value.minute)} ${two(value.day)}/${two(value.month)}/${value.year}';
  }
}

class _WarehousePoint extends StatelessWidget {
  const _WarehousePoint({
    required this.label,
    required this.name,
    required this.code,
    required this.address,
  });

  final String label;
  final String name;
  final String code;
  final String address;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          code.isEmpty ? name : '$name · $code',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
        ),
        if (address.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            address,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              height: 1.35,
              fontSize: 12.5,
            ),
          ),
        ],
      ],
    );
  }
}

class _TripActions extends StatelessWidget {
  const _TripActions({
    required this.trip,
    required this.stages,
    required this.next,
    required this.onUpdate,
  });

  final Map<String, dynamic> trip;
  final List<Map<String, dynamic>> stages;
  final (String, String)? next;
  final Future<void> Function(int, String) onUpdate;

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic>? nextStage;
    for (final stage in stages) {
      if (stage['trang_thai'] != 'DA_DEN') {
        nextStage = stage;
        break;
      }
    }
    nextStage ??= stages.isEmpty ? null : stages.last;
    final routeStage =
        nextStage ??
        <String, dynamic>{
          'kho_den_ten': trip['kho_den_ten'],
          'kho_den_dia_chi': trip['kho_den_ten'],
        };
    final destination =
        '${routeStage['kho_den_dia_chi'] ?? routeStage['kho_den_ten'] ?? ''}';
    final departureBlocked =
        next?.$1 == 'DANG_DI' && routeStage['da_niem_phong'] != true;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    final directions = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(shape: shape),
      onPressed: destination.trim().isEmpty
          ? null
          : () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => TransportDriverNavigationScreen(
                  trip: trip,
                  stage: routeStage,
                ),
              ),
            ),
      icon: const Icon(Icons.directions_rounded, size: 19),
      label: const Text(
        'Chỉ đường',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
    );
    final report = OutlinedButton.icon(
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TransportIncidentReportScreen(trip: trip),
        ),
      ),
      icon: const Icon(Icons.report_problem_outlined, size: 19),
      label: const Text(
        'Báo sự cố',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: DriverUi.amber,
        side: BorderSide(color: DriverUi.amber.withValues(alpha: 0.5)),
        shape: shape,
      ),
    );
    final update = next == null
        ? null
        : FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: shape,
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            onPressed: departureBlocked
                ? null
                : () => onUpdate((trip['id'] as num).toInt(), next!.$1),
            icon: Icon(
              departureBlocked
                  ? Icons.lock_outline_rounded
                  : _actionIcon(next!.$1),
            ),
            label: Text(
              departureBlocked
                  ? (stages.any((stage) => stage['trang_thai'] == 'DA_DEN')
                        ? 'Chờ kho niêm phong chặng về'
                        : 'Chờ kho niêm phong xe')
                  : next!.$2,
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (update != null) ...[
          SizedBox(height: 50, child: update),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(child: SizedBox(height: 46, child: directions)),
            const SizedBox(width: 10),
            Expanded(child: SizedBox(height: 46, child: report)),
          ],
        ),
      ],
    );
  }

  IconData _actionIcon(String status) => switch (status) {
    'DANG_DI' => Icons.play_arrow_rounded,
    'DA_DEN' => Icons.warehouse_rounded,
    _ => Icons.task_alt_rounded,
  };
}

class _TripStatusLabel extends StatelessWidget {
  const _TripStatusLabel({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) => DriverStatusBadge(
    label: _label(status),
    color: _color(status),
    showDot: true,
  );

  static String _label(String value) => switch (value) {
    'CHO_KHOI_HANH' => 'Chờ khởi hành',
    'DANG_XEP_HANG' => 'Đang xếp hàng',
    'DANG_DI' => 'Đang di chuyển',
    'DA_DEN' => 'Đã đến kho',
    'DA_HOAN_THANH' => 'Hoàn thành',
    'DA_HUY' => 'Đã hủy',
    _ => value,
  };

  static Color _color(String value) => switch (value) {
    'DA_HOAN_THANH' || 'DA_DEN' => AppColors.success,
    'DA_HUY' => DriverUi.coral,
    'DANG_DI' => DriverUi.blue,
    'DANG_XEP_HANG' => DriverUi.amber,
    _ => AppColors.primary,
  };
}

class _SealInformation extends StatelessWidget {
  const _SealInformation();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: AppColors.success.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.success.withValues(alpha: 0.32)),
    ),
    child: const Row(
      children: [
        Icon(Icons.lock_rounded, color: AppColors.success, size: 19),
        SizedBox(width: 9),
        Expanded(
          child: Text(
            'Xe đã được kho niêm phong an toàn',
            style: TextStyle(
              color: AppColors.success,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );
}

class _MissingRoute extends StatelessWidget {
  const _MissingRoute({required this.from, required this.to});

  final String from;
  final String to;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const Icon(Icons.route_outlined, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '$from → $to',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

enum _HistoryFilter { all, completed, cancelled }

enum _HistoryTimeFilter { all, today, days7, days30, custom }

class _TripHistoryView extends StatefulWidget {
  const _TripHistoryView({required this.trips, required this.onRefresh});

  final List<Map<String, dynamic>> trips;
  final Future<void> Function() onRefresh;

  @override
  State<_TripHistoryView> createState() => _TripHistoryViewState();
}

class _TripHistoryViewState extends State<_TripHistoryView> {
  final _searchController = TextEditingController();
  _HistoryFilter _filter = _HistoryFilter.all;
  _HistoryTimeFilter _timeFilter = _HistoryTimeFilter.all;
  DateTimeRange? _customRange;
  bool _newestFirst = true;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  DateTime? _tripDate(Map<String, dynamic> trip) {
    final raw =
        trip['ngay_den_thuc_te'] ??
        trip['ngay_khoi_hanh'] ??
        trip['ngay_du_kien'];
    if (raw == null) return null;
    return DateTime.tryParse('$raw')?.toLocal();
  }

  bool _matchesTime(Map<String, dynamic> trip) {
    if (_timeFilter == _HistoryTimeFilter.all) return true;
    final dt = _tripDate(trip);
    if (dt == null) return false;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tripDay = DateTime(dt.year, dt.month, dt.day);

    return switch (_timeFilter) {
      _HistoryTimeFilter.all => true,
      _HistoryTimeFilter.today => tripDay == todayStart,
      _HistoryTimeFilter.days7 =>
        !tripDay.isBefore(todayStart.subtract(const Duration(days: 6))),
      _HistoryTimeFilter.days30 =>
        !tripDay.isBefore(todayStart.subtract(const Duration(days: 29))),
      _HistoryTimeFilter.custom => () {
        final range = _customRange;
        if (range == null) return true;
        final start = DateTime(
          range.start.year,
          range.start.month,
          range.start.day,
        );
        final end = DateTime(range.end.year, range.end.month, range.end.day);
        return !tripDay.isBefore(start) && !tripDay.isAfter(end);
      }(),
    };
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 1),
      initialDateRange:
          _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          ),
      helpText: 'Chọn khoảng thời gian lọc chuyến',
      saveText: 'Áp dụng',
      cancelText: 'Hủy',
    );
    if (picked != null) {
      setState(() {
        _customRange = picked;
        _timeFilter = _HistoryTimeFilter.custom;
      });
    }
  }

  String _formatShortRange(DateTimeRange range) {
    String d(DateTime dt) =>
        '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
    return '${d(range.start)} – ${d(range.end)}';
  }

  bool get _hasActiveFilter =>
      _filter != _HistoryFilter.all ||
      _timeFilter != _HistoryTimeFilter.all ||
      _searchController.text.trim().isNotEmpty;

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _filter = _HistoryFilter.all;
      _timeFilter = _HistoryTimeFilter.all;
      _customRange = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final query = _searchController.text.trim().toLowerCase();

    final timeFiltered = widget.trips.where(_matchesTime).toList();
    final completed = timeFiltered
        .where((trip) => trip['trang_thai'] == 'DA_HOAN_THANH')
        .length;
    final cancelled = timeFiltered
        .where((trip) => trip['trang_thai'] == 'DA_HUY')
        .length;

    final visibleTrips = timeFiltered.where((trip) {
      final status = '${trip['trang_thai']}';
      final matchesFilter = switch (_filter) {
        _HistoryFilter.all => true,
        _HistoryFilter.completed => status == 'DA_HOAN_THANH',
        _HistoryFilter.cancelled => status == 'DA_HUY',
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      final stages = List<Map<String, dynamic>>.from(
        (trip['chang_duong'] as List?) ?? const [],
      );
      final searchable = [
        trip['ma_chuyen'],
        trip['bien_so_xe'],
        trip['kho_di_ten'],
        trip['kho_den_ten'],
        for (final s in stages) ...[s['kho_di_ten'], s['kho_den_ten']],
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList();

    visibleTrips.sort((a, b) {
      final da = _tripDate(a) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = _tripDate(b) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return _newestFirst ? db.compareTo(da) : da.compareTo(db);
    });

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: DriverUi.pagePadding(constraints.maxWidth),
            children: [
              DriverConstrained(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HistorySummary(
                      total: timeFiltered.length,
                      completed: completed,
                      cancelled: cancelled,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Tìm mã chuyến, biển số hoặc tên kho...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        fillColor: colors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: colors.outlineVariant),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                        ),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Xóa tìm kiếm',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _TimeChip(
                            label: 'Mọi lúc',
                            selected: _timeFilter == _HistoryTimeFilter.all,
                            onTap: () => setState(
                              () => _timeFilter = _HistoryTimeFilter.all,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _TimeChip(
                            label: 'Hôm nay',
                            selected: _timeFilter == _HistoryTimeFilter.today,
                            onTap: () => setState(
                              () => _timeFilter = _HistoryTimeFilter.today,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _TimeChip(
                            label: '7 ngày',
                            selected: _timeFilter == _HistoryTimeFilter.days7,
                            onTap: () => setState(
                              () => _timeFilter = _HistoryTimeFilter.days7,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _TimeChip(
                            label: '30 ngày',
                            selected: _timeFilter == _HistoryTimeFilter.days30,
                            onTap: () => setState(
                              () => _timeFilter = _HistoryTimeFilter.days30,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _TimeChip(
                            icon: Icons.date_range_rounded,
                            label:
                                _timeFilter == _HistoryTimeFilter.custom &&
                                    _customRange != null
                                ? _formatShortRange(_customRange!)
                                : 'Chọn ngày',
                            selected: _timeFilter == _HistoryTimeFilter.custom,
                            onTap: _pickDateRange,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FilterPill(
                            label: 'Tất cả',
                            count: timeFiltered.length,
                            selected: _filter == _HistoryFilter.all,
                            onTap: () =>
                                setState(() => _filter = _HistoryFilter.all),
                          ),
                          const SizedBox(width: 8),
                          _FilterPill(
                            label: 'Hoàn thành',
                            count: completed,
                            color: AppColors.success,
                            selected: _filter == _HistoryFilter.completed,
                            onTap: () => setState(
                              () => _filter = _HistoryFilter.completed,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _FilterPill(
                            label: 'Đã hủy',
                            count: cancelled,
                            color: DriverUi.coral,
                            selected: _filter == _HistoryFilter.cancelled,
                            onTap: () => setState(
                              () => _filter = _HistoryFilter.cancelled,
                            ),
                          ),
                          if (_hasActiveFilter) ...[
                            const SizedBox(width: 8),
                            TextButton.icon(
                              onPressed: _resetFilters,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.error,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              icon: const Icon(Icons.filter_alt_off_rounded, size: 17),
                              label: const Text(
                                'Xóa lọc',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    DriverSectionHeader(
                      title: 'Các chuyến đã xử lý',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () =>
                                setState(() => _newestFirst = !_newestFirst),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: colors.outlineVariant.withValues(
                                    alpha: 0.8,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _newestFirst
                                        ? Icons.arrow_downward_rounded
                                        : Icons.arrow_upward_rounded,
                                    size: 14,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _newestFirst ? 'Mới nhất' : 'Cũ nhất',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DriverStatusBadge(
                            label: '${visibleTrips.length} chuyến',
                            color: AppColors.primary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (visibleTrips.isEmpty)
                      DriverEmptyState(
                        icon: _hasActiveFilter
                            ? Icons.search_off_rounded
                            : Icons.history_toggle_off_rounded,
                        title: _hasActiveFilter
                            ? 'Không tìm thấy chuyến phù hợp'
                            : 'Chưa có chuyến nào trong lịch sử',
                        subtitle: _hasActiveFilter
                            ? 'Thử đổi khoảng thời gian, trạng thái hoặc từ khóa tìm kiếm.'
                            : 'Các chuyến xe sau khi hoàn thành sẽ được lưu tại đây.',
                      )
                    else
                      ...visibleTrips.map(
                        (trip) => _HistoryTripTile(
                          trip: trip,
                          onTap: () => _showTripHistoryDetails(context, trip),
                        ),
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

  void _showTripHistoryDetails(
    BuildContext context,
    Map<String, dynamic> trip,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _TripHistoryDetails(trip: trip),
    );
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: selected ? AppColors.primary : colors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : colors.outlineVariant.withValues(alpha: 0.8),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: selected ? Colors.white : AppColors.primary,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? Colors.white : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistorySummary extends StatelessWidget {
  const _HistorySummary({
    required this.total,
    required this.completed,
    required this.cancelled,
  });

  final int total;
  final int completed;
  final int cancelled;

  @override
  Widget build(BuildContext context) {
    final rate = total == 0 ? 0.0 : completed / total;
    return DriverHeroCard(
      watermarkIcon: Icons.history_rounded,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560;
          final heading = Row(
            children: [
              SizedBox.square(
                dimension: 58,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: rate,
                        strokeWidth: 5.5,
                        strokeCap: StrokeCap.round,
                        backgroundColor: Colors.white.withValues(alpha: 0.22),
                        valueColor: const AlwaysStoppedAnimation(Colors.white),
                      ),
                    ),
                    Text(
                      total == 0 ? '—' : '${(rate * 100).round()}%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nhật ký vận chuyển',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Chạm vào từng chuyến để xem chi tiết số kiện và chặng đường',
                      style: TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          );

          final metrics = Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _HeroMiniMetric(value: '$total', label: 'Tổng chuyến'),
              _HeroMiniMetric(value: '$completed', label: 'Hoàn thành'),
              _HeroMiniMetric(value: '$cancelled', label: 'Đã hủy'),
            ],
          );

          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [heading, const SizedBox(height: 16), metrics],
            );
          }
          return Row(
            children: [
              Expanded(child: heading),
              const SizedBox(width: 16),
              metrics,
            ],
          );
        },
      ),
    );
  }
}

class _HeroMiniMetric extends StatelessWidget {
  const _HeroMiniMetric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w900,
            height: 1.05,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.color = AppColors.primary,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: selected ? color.withValues(alpha: 0.13) : colors.surface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? color
                  : colors.outlineVariant.withValues(alpha: 0.8),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? color : colors.onSurface,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected ? color : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : colors.onSurfaceVariant,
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

class _HistoryTripTile extends StatelessWidget {
  const _HistoryTripTile({required this.trip, required this.onTap});

  final Map<String, dynamic> trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = '${trip['trang_thai']}';
    final completed = status == 'DA_HOAN_THANH';
    final accent = completed ? AppColors.success : DriverUi.coral;
    final date =
        trip['ngay_den_thuc_te'] ??
        trip['ngay_khoi_hanh'] ??
        trip['ngay_du_kien'];
    final stages = List<Map<String, dynamic>>.from(
      (trip['chang_duong'] as List?) ?? const [],
    );
    final routeNames = <String>[
      if (stages.isNotEmpty) '${stages.first['kho_di_ten'] ?? 'Chưa xác định'}',
      for (final stage in stages) '${stage['kho_den_ten'] ?? 'Chưa xác định'}',
    ];
    final routeLabel = routeNames.isEmpty
        ? '${trip['kho_di_ten'] ?? 'Chưa xác định'} → ${trip['kho_den_ten'] ?? 'Chưa xác định'}'
        : routeNames.join(' → ');

    return DriverSurfaceCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      radius: 19,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              completed ? Icons.task_alt_rounded : Icons.cancel_outlined,
              color: accent,
              size: 24,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${trip['ma_chuyen']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _TripStatusLabel(status: status),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  routeLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _InlineMeta(
                      icon: Icons.local_shipping_outlined,
                      text: '${trip['bien_so_xe'] ?? 'Chưa có biển số'}',
                    ),
                    _InlineMeta(
                      icon: Icons.inventory_2_outlined,
                      text: '${trip['so_don_hang'] ?? 0} kiện',
                    ),
                    if (date != null)
                      _InlineMeta(
                        icon: Icons.schedule_rounded,
                        text: _historyDate(date),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Icon(
              Icons.chevron_right_rounded,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TripHistoryDetails extends StatelessWidget {
  const _TripHistoryDetails({required this.trip});

  final Map<String, dynamic> trip;

  @override
  Widget build(BuildContext context) {
    final status = '${trip['trang_thai']}';
    final stages = List<Map<String, dynamic>>.from(
      (trip['chang_duong'] as List?) ?? const [],
    );
    return FractionallySizedBox(
      heightFactor: 0.9,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 12, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${trip['ma_chuyen']}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${trip['bien_so_xe'] ?? 'Chưa có biển số'} · ${trip['so_don_hang'] ?? 0} kiện',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                _TripStatusLabel(status: status),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _HistoryTimeLine(trip: trip),
                if (trip['da_niem_phong'] == true) ...[
                  const SizedBox(height: 14),
                  const _SealInformation(),
                ],
                const SizedBox(height: 22),
                const DriverSectionHeader(title: 'Hành trình qua các kho'),
                const SizedBox(height: 12),
                if (stages.isEmpty)
                  _MissingRoute(
                    from: '${trip['kho_di_ten'] ?? 'Chưa xác định'}',
                    to: '${trip['kho_den_ten'] ?? 'Chưa xác định'}',
                  )
                else
                  ...stages.map(
                    (stage) => _RouteStage(
                      stage: stage,
                      showStageNumber: stages.length > 1,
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

class _HistoryTimeLine extends StatelessWidget {
  const _HistoryTimeLine({required this.trip});

  final Map<String, dynamic> trip;

  @override
  Widget build(BuildContext context) {
    final values = <(IconData, String, dynamic)>[
      (Icons.play_circle_outline_rounded, 'Khởi hành', trip['ngay_khoi_hanh']),
      (Icons.event_outlined, 'Dự kiến đến', trip['ngay_du_kien']),
      (Icons.flag_outlined, 'Đến thực tế', trip['ngay_den_thuc_te']),
    ].where((item) => item.$3 != null).toList();
    if (values.isEmpty) {
      return const DriverEmptyState(
        icon: Icons.event_busy_outlined,
        title: 'Chuyến này chưa có mốc thời gian',
      );
    }
    return DriverSurfaceCard(
      padding: const EdgeInsets.all(16),
      radius: 18,
      child: Wrap(
        spacing: 22,
        runSpacing: 12,
        children: values
            .map(
              (item) => _InlineMeta(
                icon: item.$1,
                text: '${item.$2}: ${_historyDate(item.$3, includeTime: true)}',
              ),
            )
            .toList(),
      ),
    );
  }
}

String _historyDate(dynamic raw, {bool includeTime = false}) {
  final value = DateTime.tryParse('$raw')?.toLocal();
  if (value == null) return '$raw';
  String two(int number) => number.toString().padLeft(2, '0');
  final date = '${two(value.day)}/${two(value.month)}/${value.year}';
  return includeTime ? '${two(value.hour)}:${two(value.minute)} $date' : date;
}

class _DriverIncidentView extends StatefulWidget {
  const _DriverIncidentView({
    required this.incidents,
    required this.onRefresh,
  });

  final List<Map<String, dynamic>> incidents;
  final Future<void> Function() onRefresh;

  @override
  State<_DriverIncidentView> createState() => _DriverIncidentViewState();
}

class _DriverIncidentViewState extends State<_DriverIncidentView> {
  String _statusFilter = 'ALL';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pending = widget.incidents
        .where((i) => i['trang_thai'] != 'DA_DUYET' && i['trang_thai'] != 'TU_CHOI')
        .length;
    final approved = widget.incidents
        .where((i) => i['trang_thai'] == 'DA_DUYET')
        .length;
    final rejected = widget.incidents
        .where((i) => i['trang_thai'] == 'TU_CHOI')
        .length;

    final visible = widget.incidents.where((item) {
      final st = '${item['trang_thai'] ?? ''}';
      return switch (_statusFilter) {
        'CHO_DUYET' => st != 'DA_DUYET' && st != 'TU_CHOI',
        'DA_DUYET' => st == 'DA_DUYET',
        'TU_CHOI' => st == 'TU_CHOI',
        _ => true,
      };
    }).toList();

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: DriverUi.pagePadding(constraints.maxWidth),
          children: [
            DriverConstrained(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DriverMetricTile(
                          icon: Icons.hourglass_top_rounded,
                          color: DriverUi.amber,
                          value: '$pending',
                          label: 'Chờ duyệt',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DriverMetricTile(
                          icon: Icons.check_circle_rounded,
                          color: AppColors.success,
                          value: '$approved',
                          label: 'Đã duyệt',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DriverMetricTile(
                          icon: Icons.cancel_rounded,
                          color: DriverUi.coral,
                          value: '$rejected',
                          label: 'Từ chối',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _FilterPill(
                          label: 'Tất cả',
                          count: widget.incidents.length,
                          selected: _statusFilter == 'ALL',
                          onTap: () => setState(() => _statusFilter = 'ALL'),
                        ),
                        const SizedBox(width: 8),
                        _FilterPill(
                          label: 'Chờ duyệt',
                          count: pending,
                          color: DriverUi.amber,
                          selected: _statusFilter == 'CHO_DUYET',
                          onTap: () =>
                              setState(() => _statusFilter = 'CHO_DUYET'),
                        ),
                        const SizedBox(width: 8),
                        _FilterPill(
                          label: 'Đã duyệt',
                          count: approved,
                          color: AppColors.success,
                          selected: _statusFilter == 'DA_DUYET',
                          onTap: () =>
                              setState(() => _statusFilter = 'DA_DUYET'),
                        ),
                        const SizedBox(width: 8),
                        _FilterPill(
                          label: 'Từ chối',
                          count: rejected,
                          color: DriverUi.coral,
                          selected: _statusFilter == 'TU_CHOI',
                          onTap: () =>
                              setState(() => _statusFilter = 'TU_CHOI'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  DriverSectionHeader(
                    title: 'Danh sách báo cáo',
                    subtitle: 'Bạn có thể gửi báo cáo sự cố ngay trong thẻ chuyến xe',
                    trailing: DriverStatusBadge(
                      label: '${visible.length} báo cáo',
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (visible.isEmpty)
                    DriverEmptyState(
                      icon: Icons.verified_user_outlined,
                      title: widget.incidents.isEmpty
                          ? 'Chưa có báo cáo sự cố nào'
                          : 'Không có báo cáo ở trạng thái này',
                      subtitle: widget.incidents.isEmpty
                          ? 'Mọi chuyến vận chuyển đang diễn ra suôn sẻ.'
                          : 'Chuyển bộ lọc phía trên để xem các báo cáo khác.',
                      accentColor: AppColors.success,
                    )
                  else
                    ...visible.map((item) {
                      final color = switch (item['trang_thai']) {
                        'DA_DUYET' => AppColors.success,
                        'TU_CHOI' => DriverUi.coral,
                        _ => DriverUi.amber,
                      };
                      final adminNote = '${item['ghi_chu_admin'] ?? ''}'.trim();
                      final imageUrl = '${item['anh_minh_chung_url'] ?? ''}'
                          .trim();

                      return DriverSurfaceCard(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: EdgeInsets.zero,
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(width: 5, color: color),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 42,
                                            height: 42,
                                            decoration: BoxDecoration(
                                              color: color.withValues(
                                                alpha: 0.12,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Icon(
                                              _driverIncidentIcon(
                                                item['loai_su_co'],
                                              ),
                                              color: color,
                                              size: 21,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  _driverIncidentType(
                                                    item['loai_su_co'],
                                                  ),
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 15,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${item['ma_chuyen']} · ${_driverIncidentDate(item['ngay_tao'])}',
                                                  style: TextStyle(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          DriverStatusBadge(
                                            label: _driverIncidentStatus(
                                              item['trang_thai'],
                                            ),
                                            color: color,
                                            showDot: true,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: colors.surfaceContainerLow,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          '${item['mo_ta'] ?? ''}',
                                          style: const TextStyle(
                                            height: 1.45,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                      if (adminNote.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: color.withValues(
                                              alpha: 0.08,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: color.withValues(
                                                alpha: 0.24,
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Icon(
                                                Icons
                                                    .admin_panel_settings_rounded,
                                                size: 18,
                                                color: color,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  'Phản hồi Admin: $adminNote',
                                                  style: TextStyle(
                                                    color: colors.onSurface,
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      if (imageUrl.isNotEmpty) ...[
                                        const SizedBox(height: 12),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: FilledButton.tonalIcon(
                                            onPressed: () =>
                                                showEvidenceImageDialog(
                                                  context,
                                                  imageUrl: imageUrl,
                                                  title:
                                                      'Minh chứng ${item['ma_chuyen']}',
                                                ),
                                            style: FilledButton.styleFrom(
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            icon: const Icon(
                                              Icons.image_outlined,
                                              size: 18,
                                            ),
                                            label: const Text(
                                              'Xem minh chứng',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

IconData _driverIncidentIcon(dynamic value) => switch ('$value') {
  'HONG_XE' => Icons.car_repair_rounded,
  'TAI_NAN' => Icons.car_crash_rounded,
  'UN_TAC' => Icons.traffic_rounded,
  'HU_HONG_HANG' => Icons.inventory_2_outlined,
  'MAT_NIEM_PHONG' => Icons.lock_open_rounded,
  'THOI_TIET' => Icons.thunderstorm_rounded,
  _ => Icons.report_problem_rounded,
};

String _driverIncidentType(dynamic value) => switch ('$value') {
  'HONG_XE' => 'Hỏng xe',
  'TAI_NAN' => 'Tai nạn giao thông',
  'UN_TAC' => 'Ùn tắc nghiêm trọng',
  'HU_HONG_HANG' => 'Hư hỏng hàng hóa',
  'MAT_NIEM_PHONG' => 'Mất hoặc hỏng niêm phong',
  'THOI_TIET' => 'Thời tiết nguy hiểm',
  _ => 'Sự cố khác',
};

String _driverIncidentStatus(dynamic value) => switch ('$value') {
  'DA_DUYET' => 'Đã duyệt',
  'TU_CHOI' => 'Từ chối',
  _ => 'Chờ duyệt',
};

String _driverIncidentDate(dynamic raw) {
  final value = DateTime.tryParse('$raw')?.toLocal();
  if (value == null) return '$raw';
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(value.hour)}:${two(value.minute)} ${two(value.day)}/${two(value.month)}/${value.year}';
}

class _DriverAccount extends StatelessWidget {
  const _DriverAccount({
    required this.profile,
    required this.name,
    required this.trips,
    required this.incidentsCount,
    required this.onRefresh,
    required this.onLogout,
  });

  final Map<String, dynamic> profile;
  final String name;
  final List<Map<String, dynamic>> trips;
  final int incidentsCount;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLogout;

  Future<void> _copy(BuildContext context, String label, String value) async {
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

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final authEmployee = CustomerAuthService.currentEmployee ?? const {};
    final phone = '${profile['so_dien_thoai'] ?? authEmployee['so_dien_thoai'] ?? ''}'
        .trim();
    final email = '${profile['email'] ?? authEmployee['email'] ?? ''}'.trim();
    final plate = profile['bien_so_xe']?.toString();
    final vehicleStatus = profile['xe_trang_thai'];
    final activeTripsCount = trips
        .where(
          (t) => !['DA_HOAN_THANH', 'DA_HUY'].contains(t['trang_thai']),
        )
        .length;
    final completedTrips = trips
        .where((t) => t['trang_thai'] == 'DA_HOAN_THANH')
        .length;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 820;

          final profileColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DriverHeroCard(
                watermarkIcon: Icons.badge_rounded,
                child: Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 66,
                          height: 66,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.2),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.8),
                              width: 2.2,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            DriverUi.initials(name),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        Positioned(
                          right: 2,
                          bottom: 2,
                          child: Container(
                            width: 15,
                            height: 15,
                            decoration: BoxDecoration(
                              color: const Color(0xFF69F0AE),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF0A2629),
                                width: 2.2,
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
                            name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              const DriverStatusBadge(
                                label: 'Tài xế xe tải liên kho',
                                color: Colors.white,
                                icon: Icons.local_shipping_rounded,
                                onDark: true,
                              ),
                              if (plate != null && plate.trim().isNotEmpty)
                                DriverLicensePlateBadge(plate: plate),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DriverMetricTile(
                      icon: Icons.route_rounded,
                      color: AppColors.primary,
                      value: '$activeTripsCount',
                      label: 'Đang xử lý',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DriverMetricTile(
                      icon: Icons.task_alt_rounded,
                      color: AppColors.success,
                      value: '$completedTrips',
                      label: 'Hoàn thành',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DriverMetricTile(
                      icon: Icons.report_problem_rounded,
                      color: DriverUi.amber,
                      value: '$incidentsCount',
                      label: 'Báo sự cố',
                    ),
                  ),
                ],
              ),
            ],
          );

          final detailsColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DriverSectionHeader(title: 'Thông tin cá nhân'),
              const SizedBox(height: 10),
              DriverSurfaceCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _AccountInfoTile(
                      icon: Icons.phone_outlined,
                      color: AppColors.success,
                      label: 'Số điện thoại',
                      value: phone.isEmpty ? 'Chưa cập nhật' : phone,
                      trailing: phone.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Sao chép số điện thoại',
                              onPressed: () =>
                                  _copy(context, 'số điện thoại', phone),
                              icon: Icon(
                                Icons.copy_rounded,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                    ),
                    if (email.isNotEmpty) ...[
                      Divider(
                        height: 1,
                        indent: 68,
                        color: colors.outlineVariant.withValues(alpha: 0.6),
                      ),
                      _AccountInfoTile(
                        icon: Icons.email_outlined,
                        color: DriverUi.blue,
                        label: 'Email công việc',
                        value: email,
                        trailing: IconButton(
                          tooltip: 'Sao chép email',
                          onPressed: () => _copy(context, 'email', email),
                          icon: Icon(
                            Icons.copy_rounded,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const DriverSectionHeader(title: 'Phương tiện phụ trách'),
              const SizedBox(height: 10),
              DriverSurfaceCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _AccountInfoTile(
                      icon: Icons.local_shipping_outlined,
                      color: AppColors.primary,
                      label: 'Biển số xe tải',
                      value: plate == null || plate.trim().isEmpty
                          ? 'Chưa được gán xe'
                          : plate.trim().toUpperCase(),
                    ),
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colors.outlineVariant.withValues(alpha: 0.6),
                    ),
                    _AccountInfoTile(
                      icon: Icons.scale_outlined,
                      color: DriverUi.indigo,
                      label: 'Tải trọng thiết kế',
                      value: DriverUi.formatWeight(profile['tai_trong']),
                    ),
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colors.outlineVariant.withValues(alpha: 0.6),
                    ),
                    _AccountInfoTile(
                      icon: Icons.verified_outlined,
                      color: DriverUi.vehicleStatusColor(vehicleStatus),
                      label: 'Trạng thái xe',
                      value: plate == null || plate.trim().isEmpty
                          ? 'Chưa phân công xe'
                          : 'Trạng thái vận hành hiện tại',
                      trailing: DriverStatusBadge(
                        label: DriverUi.vehicleStatusLabel(vehicleStatus),
                        color: DriverUi.vehicleStatusColor(vehicleStatus),
                        showDot: true,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const DriverSectionHeader(title: 'Giao diện'),
              const SizedBox(height: 10),
              Consumer<ThemeProvider>(
                builder: (context, themeProvider, _) {
                  final isDark = themeProvider.isDarkMode;
                  return DriverSurfaceCard(
                    padding: EdgeInsets.zero,
                    onTap: themeProvider.toggleTheme,
                    child: _AccountInfoTile(
                      icon: isDark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      color: isDark ? DriverUi.indigo : DriverUi.amber,
                      label: 'Chế độ hiển thị',
                      value: isDark ? 'Giao diện tối' : 'Giao diện sáng',
                      trailing: Switch(
                        value: isDark,
                        activeThumbColor: AppColors.primary,
                        onChanged: (value) => themeProvider.setThemeMode(
                          value ? ThemeMode.dark : ThemeMode.light,
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              const DriverSurfaceCard(
                padding: EdgeInsets.zero,
                child: AccountGoogleLinkTile(),
              ),
              const SizedBox(height: 22),
              SizedBox(
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: onLogout,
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
                    'Đăng xuất tài khoản',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: DriverUi.pagePadding(constraints.maxWidth),
            children: [
              DriverConstrained(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: profileColumn),
                          const SizedBox(width: 22),
                          Expanded(flex: 6, child: detailsColumn),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          profileColumn,
                          const SizedBox(height: 20),
                          detailsColumn,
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

class _AccountInfoTile extends StatelessWidget {
  const _AccountInfoTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.trailing,
  });

  final IconData icon;
  final Color color;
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
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: color),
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
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: DriverSurfaceCard(
          padding: const EdgeInsets.all(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 58,
                height: 58,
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
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
