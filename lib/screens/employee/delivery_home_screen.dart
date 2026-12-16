import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../services/customer_auth_service.dart';
import '../../services/shipper_service.dart';
import '../../services/support_chat_service.dart';
import '../../services/system_notification_service.dart';
import '../../services/wallet_service.dart';
import '../../widgets/account_settings_card.dart';
import '../../widgets/theme_toggle_button.dart';
import '../../widgets/vinexpress_logo.dart';
import '../../widgets/violation_sheets.dart';
import '../auth/login_screen.dart';
import '../shared/employee_notifications_screen.dart';
import '../shared/support_chat_screen.dart';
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
  final _walletService = WalletService();
  final _supportService = SupportChatService();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  int _tab = 0;
  bool? _receivingOrders;
  bool _updatingAvailability = false;
  String? _availabilityError;
  int _violationPoints = 0;
  int _unreadSupport = 0;
  bool _walletSeeded = false;
  bool _violationsSeeded = false;
  RealtimeChannel? _walletChannel;
  RealtimeChannel? _supportChannel;
  Timer? _liveWatcherTimer;

  @override
  void initState() {
    super.initState();
    _violationPoints =
        (CustomerAuthService.currentEmployee?['diem_vi_pham'] as num?)
            ?.toInt() ??
        0;
    _loadAvailability();
    _loadViolationPoints(initialSeed: true);
    unawaited(_syncWalletNotifications(initialSeed: true));
    unawaited(_checkSupportUnread(initialSeed: true));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(SystemNotificationService.instance.ensurePermission());
    });

    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      _walletChannel = Supabase.instance.client
          .channel('shipper-wallet-notif-$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'giao_dich_vi',
            callback: (_) => unawaited(_syncWalletNotifications()),
          )
          .subscribe();
    }
    _supportChannel = _supportService.subscribeThread(
      onChanged: _checkSupportUnread,
    );
    _liveWatcherTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      unawaited(_syncWalletNotifications());
      unawaited(_loadViolationPoints());
      unawaited(_checkSupportUnread());
      unawaited(_checkBackgroundNearbyOffers());
    });
  }

  @override
  void dispose() {
    _liveWatcherTimer?.cancel();
    if (_walletChannel != null) {
      Supabase.instance.client.removeChannel(_walletChannel!);
    }
    if (_supportChannel != null) {
      Supabase.instance.client.removeChannel(_supportChannel!);
    }
    super.dispose();
  }

  Future<void> _syncWalletNotifications({bool initialSeed = false}) async {
    try {
      final txs = await _walletService.getTransactions(forceRefresh: true);
      if (!mounted) return;
      final firstRun = initialSeed || !_walletSeeded;
      _walletSeeded = true;
      for (final tx in txs) {
        final rawId = tx['id'];
        final key =
            'shipper_wallet_tx_${rawId ?? '${tx['loai']}_${tx['so_tien']}_${tx['ngay_tao']}'}';
        if (firstRun) {
          SystemNotificationService.instance.seedDeliveredKey(key);
          continue;
        }
        final msg = SystemNotificationService.describeWalletTransaction(
          tx,
          isEmployee: true,
        );
        if (msg != null) {
          await SystemNotificationService.instance.showOnce(
            eventKey: key,
            title: msg.$1,
            body: msg.$2,
            subText: 'Ví Shipper',
          );
        } else {
          SystemNotificationService.instance.seedDeliveredKey(key);
        }
      }
    } catch (_) {}
  }

  Future<void> _checkSupportUnread({bool initialSeed = false}) async {
    try {
      final count = await _supportService.getUserUnreadCount();
      if (!mounted) return;
      final prev = _unreadSupport;
      _unreadSupport = count;
      if (!initialSeed && count > prev) {
        await SystemNotificationService.instance.showOnce(
          eventKey: 'shipper_cskh_unread_$count',
          title: 'Phản hồi mới từ CSKH VinExpress',
          body: 'Bạn có $count tin nhắn hỗ trợ chưa đọc. Nhấn để xem ngay.',
          subText: 'CSKH',
        );
      }
    } catch (_) {}
  }

  Future<void> _checkBackgroundNearbyOffers() async {
    // Khi Shipper đang xem tab khác (Ví, Lịch sử, Hồ sơ) mà vẫn bật nhận đơn.
    if (_tab == 0 || _receivingOrders != true) return;
    try {
      final active = await _shipperService.getActiveOrders();
      if (active.isNotEmpty) return;
      final nearby = await _shipperService.getNearbyOrders();
      for (final order in nearby) {
        final id = order['id'];
        if (id == null) continue;
        final code = '${order['ma_van_don'] ?? '#$id'}';
        final fee = (order['phi_van_chuyen'] as num?)?.round() ?? 0;
        await SystemNotificationService.instance.showOnce(
          eventKey: 'shipper_nearby_offer_$id',
          title: 'Đơn giao gần mới $code',
          body: fee > 0
              ? 'Cước ${SystemNotificationService.formatMoney(fee)}. Chuyển sang tab Đơn gần để nhận ngay!'
              : 'Có đơn chặng ngắn mới quanh khu vực của bạn!',
          subText: 'Shipper chặng ngắn',
        );
      }
    } catch (_) {}
  }

  Future<void> _loadViolationPoints({bool initialSeed = false}) async {
    try {
      final data = await _shipperService.getMyViolations();
      if (!mounted) return;
      final nextPoints = (data['diem_vi_pham'] as num?)?.toInt() ?? 0;
      final prevPoints = _violationPoints;
      setState(() {
        _violationPoints = nextPoints;
      });
      if (!initialSeed && _violationsSeeded && nextPoints > prevPoints) {
        final added = nextPoints - prevPoints;
        await SystemNotificationService.instance.showOnce(
          eventKey: 'shipper_violation_pts_$nextPoints',
          title: 'Cảnh báo điểm vi phạm (+$added điểm)',
          body:
              'Tổng điểm vi phạm hiện tại: $nextPoints/10. Vui lòng kiểm tra mục Điểm vi phạm.',
          subText: 'Cảnh báo tài khoản',
        );
      }
      _violationsSeeded = true;
    } catch (_) {}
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) {
          setState(() => _tab = _tab == 4 ? 3 : 0);
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: theme.brightness == Brightness.dark
            ? const Color(0xFF0A1413)
            : ShipperUi.surfaceSubtle,
        appBar: AppBar(
          toolbarHeight: 66,
          backgroundColor: theme.brightness == Brightness.dark
              ? const Color(0xFF111F1D)
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          elevation: 0,
          leadingWidth: 58,
          leading: Center(
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: _AppBarBox(
                child: IconButton(
                  tooltip: 'Mở menu',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 38,
                    height: 38,
                  ),
                  iconSize: 21,
                  onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  icon: const Icon(Icons.menu_rounded),
                ),
              ),
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(
              height: 1,
              color: theme.brightness == Brightness.dark
                  ? const Color(0xFF1F3834)
                  : ShipperUi.jadeBorder,
            ),
          ),
          titleSpacing: 8,
          title: _tab == 0
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const VinExpressLogo(size: 36),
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
          actions: const [
            _AppBarBox(child: SupportChatButton()),
            SizedBox(width: 8),
            _AppBarBox(child: EmployeeNotificationBellButton()),
            SizedBox(width: 12),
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
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: ListTile(
                    leading: Icon(
                      Icons.gavel_rounded,
                      color: _violationPoints >= 7
                          ? AppColors.error
                          : colors.onSurfaceVariant,
                    ),
                    title: const Text(
                      'Điểm vi phạm',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (_violationPoints >= 7
                                ? AppColors.error
                                : AppColors.primary)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$_violationPoints/10',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: _violationPoints >= 7
                              ? AppColors.error
                              : AppColors.primary,
                        ),
                      ),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    onTap: () async {
                      Navigator.of(drawerContext).pop();
                      await showMyViolationsSheet(context);
                      _loadViolationPoints();
                    },
                  ),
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

class _AppBarBox extends StatelessWidget {
  const _AppBarBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF172926) : ShipperUi.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? const Color(0xFF1F3834) : ShipperUi.jadeBorder,
          ),
        ),
        child: IconButtonTheme(
          data: IconButtonThemeData(
            style: IconButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(38, 38),
              fixedSize: const Size(38, 38),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              iconSize: 20,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          child: child,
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
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.gpp_maybe_outlined,
                              color: AppColors.error,
                              size: 20,
                            ),
                          ),
                          title: const Text(
                            'Điểm vi phạm',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                          subtitle: Text(
                            'Xem lịch sử vi phạm & ngưỡng khóa tài khoản (10 điểm)',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12.5,
                            ),
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: colors.onSurfaceVariant,
                          ),
                          onTap: () => showMyViolationsSheet(context),
                        ),
                        const Divider(height: 1),
                        const ThemeToggleSwitch(),
                        const Divider(height: 1),
                        const AccountGoogleLinkTile(),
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
