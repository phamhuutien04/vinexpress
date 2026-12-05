import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/customer_auth_service.dart';
import '../../services/shipper_service.dart';
import '../../widgets/theme_toggle_button.dart';
import '../auth/login_screen.dart';
import '../shipper/nearby_orders_screen.dart';
import '../shipper/shipper_order_history_screen.dart';
import '../shipper/shipper_wallet_screen.dart';
import '../shipper/widgets/shipper_design.dart';
import '../wallet/bank_account_screen.dart';

class DeliveryHomeScreen extends StatefulWidget {
  const DeliveryHomeScreen({super.key});

  @override
  State<DeliveryHomeScreen> createState() => _DeliveryHomeScreenState();
}

class _DeliveryHomeScreenState extends State<DeliveryHomeScreen> {
  final _shipperService = ShipperService();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  int _tab = 0;
  bool? _receivingOrders;
  bool _updatingAvailability = false;
  String? _availabilityError;

  @override
  void initState() {
    super.initState();
    _loadAvailability();
  }

  Future<void> _loadAvailability() async {
    try {
      final enabled = await _shipperService.getReceivingStatus();
      if (!mounted) return;
      setState(() {
        _receivingOrders = enabled;
        _availabilityError = null;
      });
    } on ShipperServiceException catch (error) {
      if (mounted) setState(() => _availabilityError = error.message);
    }
  }

  Future<void> _setAvailability(bool enabled) async {
    if (_updatingAvailability) return;
    setState(() => _updatingAvailability = true);
    try {
      await _shipperService.setReceivingStatus(enabled);
      if (!mounted) return;
      setState(() {
        _receivingOrders = enabled;
        _availabilityError = null;
      });
    } on ShipperServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingAvailability = false);
    }
  }

  String get _name =>
      CustomerAuthService.currentEmployee?['ho_ten'] as String? ?? 'Shipper';

  String get _initials => _name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();

  int get _navIndex => switch (_tab) {
    0 => 0,
    2 => 1,
    1 => 2,
    _ => 3,
  };

  void _selectNavTab(int navIndex) {
    final targetTab = switch (navIndex) {
      0 => 0,
      1 => 2,
      2 => 1,
      _ => 3,
    };
    setState(() => _tab = targetTab);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final receiving = _receivingOrders == true;

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) {
          setState(() => _tab = _tab == 4 ? 3 : 0);
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: colors.surfaceContainerLowest,
        appBar: AppBar(
          toolbarHeight: 66,
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0.5,
          titleSpacing: 6,
          title: _tab == 0
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        gradient: ShipperUi.heroGradient,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.delivery_dining_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'VinExpress Shipper',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16.5,
                              letterSpacing: -0.3,
                            ),
                          ),
                          Text(
                            'Giao hàng chặng ngắn',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : Text(
                  switch (_tab) {
                    1 => 'Ví shipper',
                    2 => 'Lịch sử giao hàng',
                    3 => 'Tài khoản shipper',
                    _ => 'Tài khoản ngân hàng',
                  },
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
          actions: [
            if (_tab != 4)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _AppBarStatusPill(
                  receiving: _receivingOrders,
                  updating: _updatingAvailability,
                  onTap: _receivingOrders == null || _updatingAvailability
                      ? null
                      : () => _setAvailability(!receiving),
                ),
              ),
            const ThemeToggleButton(),
            const SizedBox(width: 4),
          ],
        ),
        drawer: Drawer(
          width: MediaQuery.sizeOf(context).width < 360
              ? MediaQuery.sizeOf(context).width * 0.88
              : 316,
          child: Builder(
            builder: (drawerContext) => _buildDrawer(drawerContext),
          ),
        ),
        body: IndexedStack(
          index: _tab,
          children: [
            NearbyOrdersScreen(
              embedded: true,
              externalReceivingOrders: _receivingOrders,
              updatingExternalStatus: _updatingAvailability,
              onToggleReceivingStatus: _setAvailability,
            ),
            ShipperWalletScreen(isActive: _tab == 1),
            const ShipperOrderHistoryScreen(),
            _ProfilePage(
              name: _name,
              initials: _initials,
              receivingOrders: _receivingOrders,
              onOpenBankAccount: () => setState(() => _tab = 4),
              onLogout: _logout,
            ),
            const BankAccountScreen(embedded: true),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _navIndex,
          onDestinationSelected: _selectNavTab,
          indicatorColor: AppColors.primary.withValues(alpha: 0.14),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.near_me_outlined),
              selectedIcon: Icon(
                Icons.near_me_rounded,
                color: AppColors.primary,
              ),
              label: 'Đơn gần bạn',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(
                Icons.history_rounded,
                color: AppColors.primary,
              ),
              label: 'Lịch sử',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(
                Icons.account_balance_wallet_rounded,
                color: AppColors.primary,
              ),
              label: 'Ví',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(
                Icons.person_rounded,
                color: AppColors.primary,
              ),
              label: 'Tài khoản',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer(BuildContext drawerContext) {
    final colors = Theme.of(context).colorScheme;
    final receiving = _receivingOrders == true;

    void goTo(int tab) {
      Navigator.of(drawerContext).pop();
      setState(() => _tab = tab);
    }

    Widget destination(
      int tab,
      IconData icon,
      IconData selectedIcon,
      String label,
    ) {
      final selected = _tab == tab;
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: ListTile(
          leading: Icon(
            selected ? selectedIcon : icon,
            color: selected ? AppColors.primary : colors.onSurfaceVariant,
          ),
          title: Text(
            label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? AppColors.primary : colors.onSurface,
              fontSize: 14.5,
            ),
          ),
          selected: selected,
          selectedTileColor: AppColors.primary.withValues(alpha: 0.11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          onTap: () => goTo(tab),
        ),
      );
    }

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: InkWell(
              onTap: () => goTo(3),
              borderRadius: BorderRadius.circular(20),
              child: ShipperHeroBackdrop(
                borderRadius: 20,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        _initials.isEmpty ? 'S' : _initials,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Shipper giao chặng ngắn',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white70,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: receiving
                        ? AppColors.primary.withValues(alpha: 0.09)
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: receiving
                          ? AppColors.primary.withValues(alpha: 0.28)
                          : colors.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Column(
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        title: const Text(
                          'Nhận đơn chặng ngắn',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          _receivingOrders == null
                              ? 'Đang tải trạng thái...'
                              : receiving
                              ? 'Đang trực tuyến nhận đơn'
                              : 'Đang tạm nghỉ',
                          style: TextStyle(
                            fontSize: 12,
                            color: receiving
                                ? AppColors.primary
                                : colors.onSurfaceVariant,
                            fontWeight: receiving
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                        value: receiving,
                        activeTrackColor: AppColors.primary,
                        onChanged:
                            _receivingOrders == null || _updatingAvailability
                            ? null
                            : _setAvailability,
                      ),
                      if (_updatingAvailability)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(14, 0, 14, 10),
                          child: LinearProgressIndicator(minHeight: 2.5),
                        ),
                      if (_availabilityError != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _loadAvailability,
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: const Text('Tải lại trạng thái'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 6),
                  child: Text(
                    'ĐIỀU HƯỚNG',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
                destination(
                  0,
                  Icons.near_me_outlined,
                  Icons.near_me_rounded,
                  'Đơn gần bạn',
                ),
                destination(
                  2,
                  Icons.history_outlined,
                  Icons.history_rounded,
                  'Lịch sử đơn hàng',
                ),
                destination(
                  1,
                  Icons.account_balance_wallet_outlined,
                  Icons.account_balance_wallet_rounded,
                  'Ví và thu nhập',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 6),
                  child: Text(
                    'TÀI KHOẢN',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
                destination(
                  3,
                  Icons.person_outline_rounded,
                  Icons.person_rounded,
                  'Hồ sơ shipper',
                ),
                destination(
                  4,
                  Icons.account_balance_outlined,
                  Icons.account_balance_rounded,
                  'Tài khoản ngân hàng',
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.all(12),
            child: ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppColors.error),
              title: const Text(
                'Đăng xuất',
                style: TextStyle(
                  color: AppColors.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onTap: () {
                Navigator.of(drawerContext).pop();
                _logout();
              },
            ),
          ),
        ],
      ),
    );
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

class _AppBarStatusPill extends StatelessWidget {
  const _AppBarStatusPill({
    required this.receiving,
    required this.updating,
    required this.onTap,
  });

  final bool? receiving;
  final bool updating;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isOnline = receiving == true;
    final colors = Theme.of(context).colorScheme;
    final accent = isOnline ? AppColors.primary : colors.onSurfaceVariant;

    return Tooltip(
      message: isOnline ? 'Bấm để tạm ngừng nhận đơn' : 'Bấm để bật nhận đơn',
      child: Material(
        color: isOnline
            ? AppColors.primary.withValues(alpha: 0.12)
            : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: isOnline
                    ? AppColors.primary.withValues(alpha: 0.35)
                    : colors.outlineVariant,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (updating)
                  SizedBox.square(
                    dimension: 11,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accent,
                    ),
                  )
                else
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isOnline
                          ? AppColors.success
                          : colors.onSurfaceVariant.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 6),
                Text(
                  receiving == null
                      ? 'Đang tải'
                      : isOnline
                      ? 'Trực tuyến'
                      : 'Tạm nghỉ',
                  style: TextStyle(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfilePage extends StatelessWidget {
  const _ProfilePage({
    required this.name,
    required this.initials,
    required this.receivingOrders,
    required this.onOpenBankAccount,
    required this.onLogout,
  });

  final String name;
  final String initials;
  final bool? receivingOrders;
  final VoidCallback onOpenBankAccount;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final employee = CustomerAuthService.currentEmployee ?? const {};
    final colors = Theme.of(context).colorScheme;
    final role = employee['vai_tro'] == 'VAN_CHUYEN'
        ? 'Nhân viên vận chuyển'
        : 'Shipper giao chặng ngắn';
    final isOnline = receivingOrders == true;

    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: ShipperUi.pagePadding(constraints.maxWidth, bottom: 32),
          children: [
            ShipperConstrained(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ShipperHeroBackdrop(
                    padding: const EdgeInsets.all(22),
                    child: Row(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 66,
                              height: 66,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.4),
                                  width: 2,
                                ),
                              ),
                              child: Text(
                                initials.isEmpty ? 'S' : initials,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 23,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 1,
                              bottom: 1,
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: isOnline
                                      ? const Color(0xFF69F0AE)
                                      : Colors.grey.shade400,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF00796B),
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
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'ĐỐI TÁC GIAO HÀNG',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    letterSpacing: 0.9,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                role,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const ShipperSectionHeader(
                    title: 'Thông tin cá nhân',
                    subtitle: 'Thông tin hồ sơ đối tác VinExpress',
                  ),
                  const SizedBox(height: 10),
                  ShipperSurfaceCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _ProfileItem(
                          icon: Icons.phone_outlined,
                          label: 'Số điện thoại',
                          value:
                              '${employee['so_dien_thoai'] ?? 'Chưa cập nhật'}',
                        ),
                        const Divider(height: 1),
                        _ProfileItem(
                          icon: Icons.alternate_email_rounded,
                          label: 'Email',
                          value: '${employee['email'] ?? 'Chưa cập nhật'}',
                        ),
                        const Divider(height: 1),
                        const _ProfileItem(
                          icon: Icons.verified_rounded,
                          label: 'Trạng thái tài khoản',
                          value: 'Đã xác thực',
                          valueColor: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const ShipperSectionHeader(
                    title: 'Tiện ích & Cài đặt',
                  ),
                  const SizedBox(height: 10),
                  ShipperSurfaceCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.account_balance_outlined,
                              color: AppColors.primary,
                              size: 20,
                            ),
                          ),
                          title: const Text(
                            'Tài khoản ngân hàng',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                          subtitle: Text(
                            'Quản lý tài khoản nhận tiền khi rút ví',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12.5,
                            ),
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: colors.onSurfaceVariant,
                          ),
                          onTap: onOpenBankAccount,
                        ),
                        const Divider(height: 1),
                        const ThemeToggleSwitch(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: onLogout,
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text(
                      'Đăng xuất khỏi tài khoản',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      foregroundColor: colors.error,
                      side: BorderSide(
                        color: colors.error.withValues(alpha: 0.45),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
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

class _ProfileItem extends StatelessWidget {
  const _ProfileItem({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: valueColor ?? colors.onSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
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
