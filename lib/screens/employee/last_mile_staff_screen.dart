import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../../widgets/parcel_scanner_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/last_mile_delivery_stage.dart';
import '../../services/cloudinary_service.dart';
import '../../services/evidence_image_service.dart';
import '../../services/customer_auth_service.dart';
import '../../services/last_mile_staff_service.dart';
import '../../services/navigation_camera_follower.dart';
import '../../services/support_chat_service.dart';
import '../../services/system_notification_service.dart';
import '../../services/wallet_service.dart';
import '../../widgets/account_settings_card.dart';
import '../../widgets/account_avatar.dart';
import '../../widgets/dots_loading_indicator.dart';
import '../../widgets/last_mile_payment_banner.dart';
import '../../widgets/return_delivery_card.dart';
import '../../widgets/delivery_map_scaffold.dart';
import '../../widgets/staff_notice.dart';
import '../../widgets/vinexpress_logo.dart';
import '../auth/login_screen.dart';
import '../shared/agora_voice_call_screen.dart';
import '../shared/support_chat_screen.dart';
import 'employee_wallet_screen.dart';
import 'pickup_navigation_screen.dart';

const _jadePrimary = Color(0xFF00796B);
const _jadeDeep = Color(0xFF005B4F);
const _jadeBright = Color(0xFF00BFA5);
const _jadeBorder = Color(0xFFCBEAE5);
const _surfaceSubtle = Color(0xFFF5F9F9);

class LastMileStaffScreen extends StatefulWidget {
  const LastMileStaffScreen({super.key});
  @override
  State<LastMileStaffScreen> createState() => _LastMileStaffScreenState();
}

class _LastMileStaffScreenState extends State<LastMileStaffScreen> {
  final _service = LastMileStaffService();
  final _walletService = WalletService();
  final _supportService = SupportChatService();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _tasks = [];
  List<Map<String, dynamic>> _pickupHistory = [];
  List<Map<String, dynamic>> _deliveryHistory = [];
  List<Map<String, dynamic>> _activeReturns = [];
  List<Map<String, dynamic>> get _successfulDeliveries => _deliveryHistory
      .where((order) => order['trang_thai'] == 'DA_GIAO_HANG')
      .toList();
  double? _walletBalance;
  final Set<int> _busyOrderIds = {};
  bool _showMyOrders = false;
  bool _showDeliveringOrders = false;
  int _tabIndex = 0;
  bool _tasksSeeded = false;
  int _unreadSupport = 0;
  RealtimeChannel? _ordersChannel;
  RealtimeChannel? _supportChannel;
  Timer? _syncTimer;

  bool get _pickup =>
      CustomerAuthService.currentEmployee?['vai_tro'] == 'NHAN_VIEN_LAY_HANG';

  List<Map<String, dynamic>> get _visibleTasks => _pickup
      ? _tasks
            .where((item) => (item['da_nhan'] == true) == _showMyOrders)
            .toList()
      : _tasks
            .where(
              (item) => matchesLastMileDeliveryStage(
                item,
                delivering: _showDeliveringOrders,
              ),
            )
            .toList();

  @override
  void initState() {
    super.initState();
    _load();
    unawaited(_checkSupportUnread(initialSeed: true));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(SystemNotificationService.instance.ensurePermission());
    });
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      _ordersChannel = Supabase.instance.client
          .channel('area-staff-orders-$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'don_hang',
            callback: (_) => unawaited(_load(silent: true)),
          )
          .subscribe();
    }
    _supportChannel = _supportService.subscribeThread(
      onChanged: _checkSupportUnread,
    );
    _syncTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      unawaited(_load(silent: true));
      unawaited(_checkSupportUnread());
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    if (_ordersChannel != null) {
      Supabase.instance.client.removeChannel(_ordersChannel!);
    }
    if (_supportChannel != null) {
      Supabase.instance.client.removeChannel(_supportChannel!);
    }
    super.dispose();
  }

  Future<void> _checkSupportUnread({bool initialSeed = false}) async {
    try {
      final count = await _supportService.getUserUnreadCount();
      if (!mounted) return;
      final prev = _unreadSupport;
      _unreadSupport = count;
      if (!initialSeed && count > prev) {
        await SystemNotificationService.instance.showOnce(
          eventKey: 'area_staff_cskh_unread_$count',
          title: 'Phản hồi mới từ CSKH VinExpress',
          body: 'Bạn có $count tin nhắn hỗ trợ chưa đọc. Nhấn để xem ngay.',
          subText: 'CSKH',
        );
      }
    } catch (_) {}
  }

  void _notifyNewAreaTasks(
    List<Map<String, dynamic>> tasks, {
    required bool initialSeed,
  }) {
    for (final item in tasks) {
      final id = (item['id'] as num?)?.toInt();
      if (id == null) continue;
      final claimed = item['da_nhan'] == true;
      final key = _pickup
          ? 'area_pickup_task_$id'
          : 'area_delivery_task_${id}_${item['trang_thai']}';
      if (initialSeed) {
        SystemNotificationService.instance.seedDeliveredKey(key);
        continue;
      }
      if (_pickup && claimed) {
        // Đơn do chính nhân viên vừa bấm nhận trên máy thì không cần bắn lại thông báo đơn mới.
        SystemNotificationService.instance.seedDeliveredKey(key);
        continue;
      }
      final code = '${item['ma_van_don'] ?? '#$id'}';
      final customerName = '${item['ten_khach'] ?? ''}'.trim();
      final address = '${item['dia_chi'] ?? ''}'.trim();
      final paymentInfo = LastMilePaymentInfo.fromOrder(
        item,
        isDelivery: !_pickup,
      );
      final cashHint = paymentInfo.hasData && paymentInfo.mustCollectCash
          ? _pickup
                ? 'Thu tiền mặt: ${LastMilePaymentInfo.formatMoney(paymentInfo.amountToCollect)}'
                : 'Thu COD: ${LastMilePaymentInfo.formatMoney(paymentInfo.amountToCollect)}'
          : '';
      final detail = [
        if (customerName.isNotEmpty) customerName,
        if (address.isNotEmpty) address,
        if (cashHint.isNotEmpty) cashHint,
      ].join(' • ');

      if (_pickup) {
        unawaited(
          SystemNotificationService.instance.showOnce(
            eventKey: key,
            title: 'Đơn lấy hàng mới khu vực: $code',
            body: detail.isEmpty
                ? 'Có đơn chờ lấy hàng mới trong khu vực bạn phụ trách.'
                : detail,
            subText: 'Nhân viên lấy hàng',
          ),
        );
      } else {
        unawaited(
          SystemNotificationService.instance.showOnce(
            eventKey: key,
            title: 'Kiện giao chặng cuối: $code',
            body: detail.isEmpty
                ? 'Có kiện hàng cần giao trong khu vực bạn phụ trách.'
                : detail,
            subText: 'Nhân viên giao hàng',
          ),
        );
      }
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final empId = (CustomerAuthService.currentEmployee?['id'] as num?)
          ?.toInt();
      final tasks = await _service.tasks();
      if (!_pickup) await _loadActiveReturns();
      final history = _pickup
          ? await _service.pickupHistory()
          : <Map<String, dynamic>>[];
      final delHistory = _pickup
          ? <Map<String, dynamic>>[]
          : await _service.deliveryHistory(empId);
      double? balance = _walletBalance;
      try {
        final wallet = await _walletService.getWalletInfo(
          forceRefresh: !silent,
        );
        balance = (wallet['so_du'] as num?)?.toDouble() ?? 0;
      } catch (_) {}
      if (mounted) {
        final firstSeed = !_tasksSeeded;
        _tasksSeeded = true;
        _notifyNewAreaTasks(tasks, initialSeed: firstSeed);
        setState(() {
          _tasks = tasks;
          _pickupHistory = history;
          _deliveryHistory = delHistory;
          _walletBalance = balance;
          if (silent) _error = null;
        });
      }
    } catch (e) {
      if (mounted && !silent) setState(() => _error = e.toString());
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  String _initials(String name) => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .take(2)
      .map((p) => p[0].toUpperCase())
      .join();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;
    final employee = CustomerAuthService.currentEmployee;
    final employeeName = '${employee?['ho_ten'] ?? 'Nhân viên'}';
    final availableCount = _tasks
        .where((item) => item['da_nhan'] != true)
        .length;
    final mineCount = _tasks.where((item) => item['da_nhan'] == true).length;
    final visibleTasks = _visibleTasks;
    final receivedCount = _tasks
        .where((item) => matchesLastMileDeliveryStage(item, delivering: false))
        .length;
    final deliveringCount =
        _tasks
            .where(
              (item) => matchesLastMileDeliveryStage(item, delivering: true),
            )
            .length +
        _activeReturns.length;

    final content = _tabIndex == 4 && _pickup
        ? const EmployeeWalletScreen(isDeliveryOverride: false)
        : _tabIndex == 3
        ? _PickupAccount(
            pickup: _pickup,
            employee: employee ?? const <String, dynamic>{},
            walletBalance: _walletBalance,
            onOpenWallet: _openWallet,
            onLogout: _logout,
          )
        : _tabIndex == 2
        ? _StaffStatsView(
            pickup: _pickup,
            completedOrders: _pickup ? _pickupHistory : _successfulDeliveries,
            activeCount: _pickup ? mineCount : deliveringCount,
            availableCount: _pickup ? availableCount : 0,
            loading: _loading,
            onRefresh: _load,
          )
        : _tabIndex == 1
        ? _PickupHistory(
            pickup: _pickup,
            orders: _pickup ? _pickupHistory : _deliveryHistory,
            loading: _loading,
            onRefresh: _load,
          )
        : RefreshIndicator(
            color: _jadePrimary,
            onRefresh: _load,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _StaffHeader(
                    employeeName: employeeName,
                    initials: _initials(employeeName),
                    pickup: _pickup,
                    completedCount: _pickup
                        ? _pickupHistory.length
                        : _successfulDeliveries.length,
                    activeCount: _pickup ? mineCount : deliveringCount,
                    walletBalance: _walletBalance,
                    onOpenWallet: _openWallet,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: _SegmentSwitcher(
                      showMyOrders: _pickup
                          ? _showMyOrders
                          : _showDeliveringOrders,
                      availableCount: _pickup ? availableCount : receivedCount,
                      mineCount: _pickup ? mineCount : deliveringCount,
                      firstLabel: _pickup ? 'Đơn mới' : 'Đã nhận',
                      secondLabel: _pickup ? 'Đơn của tôi' : 'Đang giao',
                      onSelect: (mine) => setState(() {
                        if (_pickup) {
                          _showMyOrders = mine;
                        } else {
                          _showDeliveringOrders = mine;
                        }
                      }),
                    ),
                  ),
                ),
                if (!_pickup &&
                    _showDeliveringOrders &&
                    _activeReturns.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              'Đang giao hoàn (${_activeReturns.length})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          );
                        }
                        final order = _activeReturns[index - 1];
                        final phone = '${order['so_dien_thoai'] ?? ''}'.trim();
                        return ReturnDeliveryCard(
                          code: '${order['ma_van_don'] ?? ''}',
                          warehouseName: '${CustomerAuthService.currentEmployee?['ten_kho'] ?? CustomerAuthService.currentEmployee?['kho_hang_ten'] ?? 'Kho đã phân công'}',
                          senderName: '${order['ten'] ?? 'Người gửi'}',
                          phone: phone,
                          address: '${order['dia_chi'] ?? ''}',
                          onOpen: () => _openReturnDelivery(order),
                          onCall: phone.isEmpty ? null : () => launchUrl(Uri(scheme: 'tel', path: phone)),
                        );
                      }, childCount: _activeReturns.length + 1),
                    ),
                  ),
                if (_loading)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: DotsLoadingIndicator()),
                  )
                else if (_error != null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _ErrorState(message: _error!, onRetry: _load),
                  )
                else if (visibleTasks.isEmpty &&
                    (_pickup ||
                        !_showDeliveringOrders ||
                        _activeReturns.isEmpty))
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyState(
                      message: _pickup
                          ? _showMyOrders
                                ? 'Bạn chưa nhận đơn lấy hàng nào'
                                : 'Chưa có đơn mới trong khu vực phụ trách'
                          : _showDeliveringOrders
                          ? 'Chưa có đơn đang giao. Chọn Đã nhận để bắt đầu giao hàng.'
                          : 'Chưa có kiện hàng đã nhận. Hãy quét mã kiện tại kho!',
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 108),
                    sliver: SliverList.builder(
                      itemCount: visibleTasks.length,
                      itemBuilder: (_, index) => _taskCard(visibleTasks[index]),
                    ),
                  ),
              ],
            ),
          );

    return Scaffold(
      key: _scaffoldKey,
      extendBody: !_pickup,
      backgroundColor: isDark ? const Color(0xFF0A1413) : _surfaceSubtle,
      appBar: AppBar(
        toolbarHeight: 66,
        backgroundColor: isDark ? const Color(0xFF111F1D) : Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        automaticallyImplyLeading: false,
        leadingWidth: _pickup ? 58 : null,
        leading: _pickup
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: _AppBarBox(
                    child: IconButton(
                      tooltip: 'Mở menu',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.menu_rounded,
                        size: 21,
                        color: colors.onSurface,
                      ),
                      onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                    ),
                  ),
                ),
              )
            : null,
        titleSpacing: _pickup ? 8 : 16,
        title: Row(
          children: [
            const VinExpressLogo(size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _tabIndex == 4 && _pickup
                        ? 'Ví đối soát'
                        : _pickup
                        ? 'Nhân viên lấy hàng'
                        : 'Nhân viên giao hàng',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      letterSpacing: -0.3,
                    ),
                  ),
                  Text(
                    _tabIndex == 4 && _pickup
                        ? 'Đối soát phí lấy hàng • Lương tháng'
                        : _pickup
                        ? 'Nhận hàng khu vực • Lương tháng'
                        : 'Giao hàng chặng cuối • Lương tháng',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        // Bỏ hoàn toàn chuông thông báo cộng tiền hoa hồng (2 vai trò này hưởng lương tháng)
        actions: [
          if (!_pickup) ...[
            _AppBarBox(
              child: IconButton(
                tooltip: 'Ví đối soát',
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 20,
                  color: _jadePrimary,
                ),
                onPressed: _openWallet,
              ),
            ),
            const SizedBox(width: 8),
          ],
          const _AppBarBox(child: SupportChatButton()),
          if (_pickup) const SizedBox(width: 8),
          if (_pickup) _AppBarBox(
            child: PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.more_vert_rounded,
                size: 20,
                color: colors.onSurface,
              ),
              onSelected: (value) {
                if (value == 'settings') _showAccountSettings(context);
                if (value == 'logout') _logout();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'settings',
                  child: Row(
                    children: [
                      Icon(Icons.manage_accounts_outlined, size: 19),
                      SizedBox(width: 10),
                      Text('Cài đặt tài khoản'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(
                        Icons.logout_rounded,
                        size: 19,
                        color: AppColors.error,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Đăng xuất',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      drawer: _pickup
          ? Drawer(
              width: MediaQuery.sizeOf(context).width < 360
                  ? MediaQuery.sizeOf(context).width * 0.88
                  : 306,
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [_jadePrimary, _jadeDeep],
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                              ),
                              child: AccountAvatar(
                                size: 50,
                                editable: false,
                                fallbackText: _initials(employeeName),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    employeeName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15.5,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Nhân viên lấy hàng',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.85,
                                      ),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                        children: [
                          _pickupDrawerItem(
                            context,
                            0,
                            Icons.inventory_2_outlined,
                            Icons.inventory_2_rounded,
                            'Đơn lấy hàng',
                          ),
                          _pickupDrawerItem(
                            context,
                            1,
                            Icons.history_outlined,
                            Icons.history_rounded,
                            'Lịch sử nhận hàng',
                          ),
                          _pickupDrawerItem(
                            context,
                            2,
                            Icons.bar_chart_outlined,
                            Icons.bar_chart_rounded,
                            'Thống kê hiệu suất',
                          ),
                          _pickupDrawerItem(
                            context,
                            4,
                            Icons.account_balance_wallet_outlined,
                            Icons.account_balance_wallet_rounded,
                            'Ví đối soát',
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Divider(height: 1),
                          ),
                          _pickupDrawerItem(
                            context,
                            3,
                            Icons.person_outline_rounded,
                            Icons.person_rounded,
                            'Hồ sơ cá nhân',
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: colors.outlineVariant),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: ListTile(
                        leading: const Icon(
                          Icons.logout_rounded,
                          color: AppColors.error,
                        ),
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
                          Navigator.of(context).pop();
                          _logout();
                        },
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: content,
      bottomNavigationBar: _pickup
          ? null
          : _DeliveryFloatingTabBar(
              currentIndex: _tabIndex,
              onSelect: (index) => setState(() => _tabIndex = index),
              onScanQr: _scanParcel,
            ),
    );
  }

  void _showAccountSettings(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Theme.of(sheetContext).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const AccountSettingsCard(title: 'Cài đặt tài khoản'),
          ],
        ),
      ),
    );
  }

  Widget _pickupDrawerItem(
    BuildContext context,
    int index,
    IconData icon,
    IconData selectedIcon,
    String label,
  ) {
    final selected = _tabIndex == index;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        leading: Icon(
          selected ? selectedIcon : icon,
          color: selected ? _jadePrimary : colors.onSurfaceVariant,
        ),
        title: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? _jadePrimary : colors.onSurface,
            fontSize: 14.5,
          ),
        ),
        selected: selected,
        selectedTileColor: _jadePrimary.withValues(alpha: 0.11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onTap: () {
          Navigator.of(context).pop();
          setState(() => _tabIndex = index);
        },
      ),
    );
  }

  Widget _taskCard(Map<String, dynamic> item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final border = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final delivering = item['trang_thai'] == 'DANG_GIAO_HANG';
    final claimed = item['da_nhan'] == true;
    final id = (item['id'] as num).toInt();
    final busy = _busyOrderIds.contains(id);
    final phone = '${item['so_dien_thoai'] ?? ''}';
    final address = '${item['dia_chi'] ?? ''}';
    final badgeColor = _pickup
        ? (claimed ? _jadePrimary : const Color(0xFF0284C7))
        : (delivering ? _jadePrimary : const Color(0xFFD97706));
    final badgeText = _pickup
        ? (claimed ? 'Bạn đã nhận' : 'Đơn mới')
        : (delivering ? 'Đang giao' : 'Đã quét kho');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: _jadeDeep.withValues(alpha: 0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _jadePrimary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${item['ma_van_don']}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: _jadeDeep,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    color: badgeColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _InfoLine(
            icon: Icons.person_outline_rounded,
            text: '${item['ten_khach']}',
            strong: true,
          ),
          _InfoLine(icon: Icons.phone_outlined, text: phone),
          _InfoLine(icon: Icons.location_on_outlined, text: address),
          const SizedBox(height: 12),
          LastMilePaymentBanner(
            info: LastMilePaymentInfo.fromOrder(item, isDelivery: !_pickup),
            warehouseName: '${item['ten_kho'] ?? ''}'.trim(),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF172926) : _surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warehouse_outlined,
                  color: _jadePrimary,
                  size: 18,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    _pickup
                        ? 'Kho trả hàng: ${item['ten_kho']}'
                        : 'Kho nhận hàng: ${item['ten_kho']}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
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
              if (_pickup)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => _callInApp(item),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _jadePrimary,
                      side: BorderSide(color: border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                    icon: const Icon(Icons.phone_in_talk_rounded, size: 18),
                    label: const Text(
                      'Gọi qua app',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              if (phone.isNotEmpty) ...[
                if (_pickup) const SizedBox(width: 8),
                Tooltip(
                  message: 'Gọi số điện thoại',
                  child: OutlinedButton(
                    onPressed: () => _call(phone),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _jadePrimary,
                      side: BorderSide(color: border),
                      minimumSize: const Size(44, 42),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Icon(Icons.call_outlined, size: 18),
                  ),
                ),
              ],
              if (!_pickup || !claimed) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: address.isEmpty
                        ? null
                        : () => _openInAppNavigation(item),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _jadePrimary,
                      side: BorderSide(color: border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                    icon: const Icon(Icons.map_outlined, size: 18),
                    label: Text(
                      _pickup ? 'Xem bản đồ' : 'Chỉ đường',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: busy || (!_pickup && delivering)
                ? null
                : () => _pickup && !claimed
                      ? _claimPickup(item)
                      : _pickup
                      ? _openPickupNavigation(item)
                      : _confirmWithPrompt(item),
            style: FilledButton.styleFrom(
              backgroundColor: _jadePrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            icon: Icon(
              busy
                  ? Icons.hourglass_top_rounded
                  : _pickup && !claimed
                  ? Icons.pan_tool_alt_outlined
                  : _pickup
                  ? Icons.navigation_rounded
                  : Icons.delivery_dining_rounded,
              size: 19,
            ),
            label: Text(
              busy
                  ? 'Đang xử lý...'
                  : _pickup
                  ? claimed
                        ? 'Chỉ đường & lấy hàng'
                        : 'Nhận đơn & chỉ đường'
                  : delivering
                  ? 'Đang giao hàng'
                  : 'Bắt đầu giao hàng',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openWallet({bool push = false}) async {
    if (_pickup && !push) {
      setState(() => _tabIndex = 4);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EmployeeWalletScreen(
          showAppBar: true,
          isDeliveryOverride: !_pickup,
        ),
      ),
    );
    WalletService.invalidateCache();
    if (mounted) await _load(silent: true);
  }

  Future<void> _claimPickup(Map<String, dynamic> item) async {
    final id = (item['id'] as num).toInt();
    final paymentInfo = LastMilePaymentInfo.fromOrder(item, isDelivery: false);
    if (paymentInfo.hasData && paymentInfo.mustCollectCash) {
      final currentBalance = _walletBalance;
      final isShort =
          currentBalance != null &&
          currentBalance < paymentInfo.amountToCollect;
      final decision = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: Icon(
            Icons.payments_rounded,
            color: isShort ? AppColors.error : const Color(0xFFB45309),
            size: 36,
          ),
          title: const Text('Lưu ý thu tiền & đối soát ví'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Đơn ${item['ma_van_don'] ?? '#$id'} trả phí ship bằng tiền mặt. '
                'Khi đến lấy hàng, hãy thu từ người gửi:',
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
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
                      LastMilePaymentInfo.formatMoney(
                        paymentInfo.amountToCollect,
                      ),
                      style: const TextStyle(
                        color: Color(0xFFB45309),
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (paymentInfo.hasVoucher)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Đã trừ voucher ${paymentInfo.voucherCode} '
                          '(-${LastMilePaymentInfo.formatMoney(paymentInfo.voucherDiscount)} '
                          'từ phí gốc ${LastMilePaymentInfo.formatMoney(paymentInfo.originalFee)}).',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Khoản phí này sẽ tự động trừ khỏi Ví đối soát khi bạn xác nhận lấy hàng '
                '(lương vẫn tính theo tháng, không trừ điểm vi phạm).',
                style: const TextStyle(fontSize: 12.5, height: 1.35),
              ),
              if (currentBalance != null) ...[
                const SizedBox(height: 8),
                Text(
                  isShort
                      ? 'Số dư ví hiện tại: ${LastMilePaymentInfo.formatMoney(currentBalance)} (chưa đủ để xác nhận lấy hàng).'
                      : 'Số dư ví hiện tại: ${LastMilePaymentInfo.formatMoney(currentBalance)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isShort ? AppColors.error : _jadePrimary,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'cancel'),
              child: const Text('Để sau'),
            ),
            if (isShort)
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(dialogContext, 'topup'),
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: const Text('Nạp tiền ví'),
              ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, 'claim'),
              style: FilledButton.styleFrom(
                backgroundColor: _jadePrimary,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.pan_tool_alt_outlined, size: 18),
              label: const Text('Nhận đơn ngay'),
            ),
          ],
        ),
      );
      if (decision == 'topup') {
        await _openWallet(push: true);
        return;
      }
      if (decision != 'claim' || !mounted) return;
    }

    setState(() => _busyOrderIds.add(id));
    try {
      await _service.claimPickup(id);
      if (!mounted) return;
      setState(() => _showMyOrders = true);
      final claimedOrder = Map<String, dynamic>.from(item)..['da_nhan'] = true;
      final hint = paymentInfo.hasData && paymentInfo.mustCollectCash
          ? 'Đã nhận đơn • Cần thu ${LastMilePaymentInfo.formatMoney(paymentInfo.amountToCollect)} từ người gửi'
          : 'Đã nhận đơn, đang mở chỉ đường';
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text(hint), behavior: SnackBarBehavior.floating),
      );
      await _openPickupNavigation(claimedOrder);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyOrderIds.remove(id));
        await _load();
      }
    }
  }

  Future<void> _openInAppNavigation(Map<String, dynamic> item) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PickupNavigationScreen(
          order: Map<String, dynamic>.from(item),
          isDelivery: !_pickup,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
  }

  Future<void> _openPickupNavigation(Map<String, dynamic> item) =>
      _openInAppNavigation(item);

  Future<void> _confirmWithPrompt(Map<String, dynamic> item) async {
    final id = (item['id'] as num).toInt();
    final delivering = item['trang_thai'] == 'DANG_GIAO_HANG';
    final claimed = item['da_nhan'] == true;

    if (!_pickup && delivering) {
      // Nhân viên giao hàng bắt buộc vào màn chỉ đường để chụp minh chứng trong bán kính 500 m
      await _openInAppNavigation(item);
      return;
    }

    if (_pickup && claimed) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Xác nhận đã lấy hàng?'),
          content: const Text(
            'Chỉ xác nhận khi bạn đã nhận đúng kiện hàng từ người gửi. '
            'Sau đó hãy mang kiện về kho được chỉ định.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Chưa lấy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Đã lấy hàng'),
            ),
          ],
        ),
      );
      if (accepted != true) return;
    }
    await _runForOrder(
      id,
      () => _service.confirm(id),
      _pickup
          ? 'Đã xác nhận lấy hàng'
          : 'Đã bắt đầu giao hàng — hãy chỉ đường tới điểm giao để chụp minh chứng',
    );
  }

  Future<void> _runForOrder(
    int id,
    Future<dynamic> Function() action,
    String successMessage,
  ) async {
    setState(() => _busyOrderIds.add(id));
    try {
      await action();
      if (mounted && !_pickup) setState(() => _showDeliveringOrders = true);
      WalletService.invalidateCache();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text(successMessage),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyOrderIds.remove(id));
    }
  }

  Future<void> _callInApp(Map<String, dynamic> item) async {
    final id = (item['id'] as num?)?.toInt();
    if (id == null) return;
    final claimed = item['da_nhan'] == true;
    // Tự động nhận đơn trước khi gọi để gán nhan_vien_hien_tai_id cho kênh gọi Agora.
    if (_pickup && !claimed) {
      setState(() => _busyOrderIds.add(id));
      try {
        await _service.claimPickup(id);
        if (!mounted) return;
        setState(() {
          item['da_nhan'] = true;
          _showMyOrders = true;
        });
      } catch (e) {
        if (mounted) {
          _showActionError(e.toString().replaceFirst('Exception: ', ''));
        }
        return;
      } finally {
        if (mounted) setState(() => _busyOrderIds.remove(id));
      }
    }
    if (!mounted) return;
    final contactName =
        '${item['ten_khach'] ?? (_pickup ? 'Người gửi' : 'Người nhận')}';
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AgoraVoiceCallScreen(
          orderId: id,
          contactName: contactName,
          orderCode: '${item['ma_van_don'] ?? ''}',
        ),
      ),
    );
    if (mounted && _pickup && !claimed) {
      await _load();
    }
  }

  Future<void> _call(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final launched = await launchUrl(
      Uri(scheme: 'tel', path: cleaned),
      mode: LaunchMode.externalApplication,
    );
    if (!launched) _showActionError('Không thể mở ứng dụng gọi điện');
  }

  void _showActionError(String message) {
    if (!mounted) return;
    StaffNotice.show(context, message, error: true);
  }

  Future<void> _scanParcel() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ParcelScannerPage(
          title: 'Quét nhận kiện',
          onScanCode: _receiveScannedParcel,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<String> _receiveScannedParcel(String code) async {
    try {
      final data = await Supabase.instance.client.rpc(
        'nhan_vien_giao_hoan_nguoi_gui',
        params: {'p_ma': code.trim()},
      );
      if (data == null) {
        await _service.scanDeliveryParcel(code);
        if (mounted) {
          setState(() {
            _tabIndex = 0;
            _showDeliveringOrders = false;
          });
        }
        return 'Đã nhận kiện giao hàng';
      }
      final order = Map<String, dynamic>.from(data as Map);
      if (mounted) {
        setState(() {
          _tabIndex = 0;
          _showDeliveringOrders = true;
          _activeReturns = [
            order,
            ..._activeReturns.where((item) => item['id'] != order['id']),
          ];
        });
      }
      return 'Đã nhận đơn hoàn vào Đang giao hoàn';
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202') {
        await _service.scanDeliveryParcel(code);
        if (mounted) {
          setState(() {
            _tabIndex = 0;
            _showDeliveringOrders = false;
          });
        }
        return 'Đã nhận kiện giao hàng';
      } else {
        rethrow;
      }
    }
  }

  Future<void> _loadActiveReturns() async {
    try {
      final data = await Supabase.instance.client.rpc(
        'nhan_vien_danh_sach_dang_giao_hoan',
      );
      final orders = await Future.wait(
        List<Map<String, dynamic>>.from(data as List).map((order) async {
          try {
            final contact = await Supabase.instance.client.rpc(
              'thong_tin_nguoi_gui_giao_hoan',
              params: {'p_don_hang_id': (order['id'] as num).toInt()},
            );
            if (contact is Map) {
              return {...order, 'ten': contact['ten'], 'so_dien_thoai': contact['so_dien_thoai']};
            }
          } catch (_) {
            // Contact failure must not hide a parcel already received.
          }
          return order;
        }),
      );
      if (!mounted) return;
      setState(
        () => _activeReturns = orders,
      );
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202') rethrow;
    }
  }

  Future<void> _openReturnDelivery(Map<String, dynamic> order) async {
    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => _ReturnToSenderPage(order: order)),
    );
    if (!mounted || completed != true) return;
    setState(
      () => _activeReturns.removeWhere((item) => item['id'] == order['id']),
    );
    await _load();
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

class _ReturnToSenderPage extends StatefulWidget {
  const _ReturnToSenderPage({required this.order});
  final Map<String, dynamic> order;

  @override
  State<_ReturnToSenderPage> createState() => _ReturnToSenderPageState();
}

class _ReturnToSenderPageState extends State<_ReturnToSenderPage> {
  bool _busy = false;
  bool _expanded = true;
  Timer? _simulationTimer;
  LatLng? _simulatedPosition;
  bool _simulating = false;
  bool _loadingDirections = false;
  final _returnMapController = MapController();
  final _returnCameraFollower = NavigationCameraFollower();
  StreamSubscription<Position>? _returnGpsSubscription;
  LatLng? _returnGpsPosition;
  List<LatLng> _returnRoute = [];
  String? _directionsSummary;
  String? _returnOriginName;
  bool _approximateReturnOrigin = false;
  String? _senderName;
  String? _senderPhone;
  String? _contactError;
  bool _loadingContact = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSenderContact());
  }

  Future<void> _loadSenderContact() async {
    if (mounted)
      setState(() {
        _loadingContact = true;
        _contactError = null;
      });
    try {
      final data = await Supabase.instance.client.rpc(
        'thong_tin_nguoi_gui_giao_hoan',
        params: {'p_don_hang_id': (widget.order['id'] as num).toInt()},
      );
      if (!mounted) return;
      if (data is! Map) throw const FormatException();
      setState(() {
        _senderName = '${data['ten'] ?? 'Người gửi'}';
        _senderPhone = '${data['so_dien_thoai'] ?? ''}'.trim();
      });
    } catch (_) {
      if (mounted)
        setState(() => _contactError = 'Chưa tải được liên hệ người gửi.');
    } finally {
      if (mounted) setState(() => _loadingContact = false);
    }
  }

  Future<void> _callSender() async {
    final phone = (_senderPhone ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
    if (phone.isEmpty) return;
    try {
      if (!await launchUrl(Uri(scheme: 'tel', path: phone))) {
        _message('Không mở được ứng dụng gọi điện. Số liên hệ: $_senderPhone');
      }
    } catch (_) {
      _message('Không mở được ứng dụng gọi điện. Số liên hệ: $_senderPhone');
    }
  }

  String? _returnRouteError;

  void _routeError(String message) {
    if (!mounted) return;
    setState(() {
      _returnRouteError = message;
      _expanded = true;
    });
  }

  double? get _simulationMeters => _simulatedPosition == null
      ? null
      : Geolocator.distanceBetween(
          _simulatedPosition!.latitude,
          _simulatedPosition!.longitude,
          _lat,
          _lng,
        );

  @override
  void dispose() {
    _simulationTimer?.cancel();
    _returnMapController.dispose();
    _returnGpsSubscription?.cancel();
    super.dispose();
  }

  Future<bool> _loadReturnRoute({required bool fromWarehouse}) async {
    if (_loadingDirections) return false;
    setState(() {
      _loadingDirections = true;
      _returnRouteError = null;
    });
    var stage = 'đọc địa chỉ kho';
    try {
      LatLng start;
      if (fromWarehouse) {
        final origin = await Supabase.instance.client.rpc(
          'kho_xuat_phat_giao_hoan',
          params: {'p_don_hang_id': (widget.order['id'] as num).toInt()},
        );
        if (origin is! Map) {
          throw const FormatException(
            'Không xác định được kho đang giữ kiện hoàn của bạn. Hãy tải lại danh sách.',
          );
        }
        if (mounted)
          setState(
            () => _returnOriginName =
                '${origin['ten_kho'] ?? 'Kho nhận kiện hoàn'}',
          );
        final lat = double.tryParse('${origin['vi_do']}');
        final lng = double.tryParse('${origin['kinh_do']}');
        if (lat == null ||
            lng == null ||
            !lat.isFinite ||
            !lng.isFinite ||
            lat < -90 ||
            lat > 90 ||
            lng < -180 ||
            lng > 180) {
          // Same fallback as PickupNavigationScreen._originAreaStartPoint.
          // This point is for simulation only, never presented as a real warehouse.
          start = LatLng(_lat - .0065, _lng - .005);
          if (mounted) setState(() => _approximateReturnOrigin = true);
        } else {
          start = LatLng(lat, lng);
          final tooClose =
              Geolocator.distanceBetween(lat, lng, _lat, _lng) < 80;
          if (tooClose) start = LatLng(_lat - .0065, _lng - .005);
          if (mounted) setState(() => _approximateReturnOrigin = tooClose);
        }
      } else {
        if (mounted) setState(() => _approximateReturnOrigin = false);
        stage = 'lấy vị trí hiện tại';
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied)
          permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          throw const FormatException(
            'Hãy cấp quyền vị trí cho ứng dụng hoặc trình duyệt.',
          );
        }
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
        start = LatLng(position.latitude, position.longitude);
      }
      stage = 'tính tuyến tới người gửi';
      final response = await http
          .get(
            Uri.https(
              'router.project-osrm.org',
              '/route/v1/driving/${start.longitude},${start.latitude};$_lng,$_lat',
              {'overview': 'full', 'geometries': 'geojson', 'steps': 'true'},
            ),
          )
          .timeout(const Duration(seconds: 18));
      if (response.statusCode != 200) {
        throw FormatException(
          'Dịch vụ chỉ đường không phản hồi (HTTP ${response.statusCode}). Thử lại sau.',
        );
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final routes = body['routes'] as List?;
      if (body['code'] != 'Ok' || routes == null || routes.isEmpty) {
        throw const FormatException(
          'Không có tuyến đường ô tô giữa kho và người gửi. Cần kiểm tra lại hai điểm.',
        );
      }
      final route = routes.first;
      final points = (route['geometry']['coordinates'] as List)
          .map(
            (p) => LatLng((p[1] as num).toDouble(), (p[0] as num).toDouble()),
          )
          .toList();
      if (!mounted || points.length < 2) return false;
      setState(() {
        _returnRoute = points;
        _directionsSummary =
            '${((route['distance'] as num) / 1000).toStringAsFixed(1)} km'
            ' • ${((route['duration'] as num) / 60).ceil()} phút';
      });
      _returnMapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(35),
        ),
      );
      if (!fromWarehouse) {
        _simulationTimer?.cancel();
        await _returnGpsSubscription?.cancel();
        if (!mounted) return false;
        _returnCameraFollower.reset();
        setState(() {
          _simulating = false;
          _simulatedPosition = null;
          _returnGpsPosition = start;
        });
        _returnCameraFollower.follow(_returnMapController, start, points[1]);
        _returnGpsSubscription =
            Geolocator.getPositionStream(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                distanceFilter: 10,
              ),
            ).listen(
              (position) {
                if (!mounted || _simulating || _simulatedPosition != null)
                  return;
                final current = LatLng(position.latitude, position.longitude);
                final previous = _returnGpsPosition;
                setState(() => _returnGpsPosition = current);
                // Actual movement supplies heading, without using a simulated point.
                final ahead =
                    previous != null &&
                        Geolocator.distanceBetween(
                              previous.latitude,
                              previous.longitude,
                              current.latitude,
                              current.longitude,
                            ) >
                            2
                    ? current
                    : (_returnRoute.length > 1
                          ? _returnRoute[1]
                          : LatLng(_lat, _lng));
                if (previous != null && ahead == current) {
                  _returnCameraFollower.follow(
                    _returnMapController,
                    previous,
                    current,
                  );
                  _returnMapController.move(current, 17);
                } else {
                  _returnCameraFollower.follow(
                    _returnMapController,
                    current,
                    ahead,
                  );
                }
              },
              onError: (Object _) => _message(
                'Không cập nhật được GPS. Hãy kiểm tra quyền vị trí.',
              ),
            );
      }
      return true;
    } on FormatException catch (error) {
      _routeError(error.message);
      return false;
    } on TimeoutException {
      _routeError('Quá thời gian ở bước $stage. Hãy thử lại.');
      return false;
    } on PostgrestException catch (error) {
      _routeError(
        error.code == 'PGRST202'
            ? 'Supabase chưa có chức năng xác định kho xuất phát. Cần chạy migration 20261225000008.'
            : 'Không đọc được kho phụ trách. Hãy kiểm tra tài khoản và kho được gán.',
      );
      return false;
    } catch (_) {
      _routeError(
        'Không kết nối được ở bước $stage. Kiểm tra mạng và quyền vị trí rồi thử lại.',
      );
      return false;
    } finally {
      if (mounted) setState(() => _loadingDirections = false);
    }
  }

  Future<void> _toggleReturnSimulation() async {
    if (_simulating) {
      _simulationTimer?.cancel();
      setState(() => _simulating = false);
      return;
    }
    if (!await _loadReturnRoute(fromWarehouse: true) || !mounted) return;
    final points = List<LatLng>.from(_returnRoute);
    await _returnGpsSubscription?.cancel();
    if (!mounted) return;
    _returnCameraFollower.reset();
    var step = 0;
    setState(() {
      _simulatedPosition = points.first;
      _simulating = true;
    });
    _simulationTimer = Timer.periodic(const Duration(milliseconds: 250), (
      timer,
    ) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final progress = (++step / 80).clamp(0.0, 1.0);
      setState(() {
        final index = (progress * (points.length - 1)).floor();
        _simulatedPosition = progress >= 1 ? LatLng(_lat, _lng) : points[index];
        _returnRoute = points.sublist(index);
        final meters = _remainingReturnMeters(_returnRoute);
        _directionsSummary = progress >= 1
            ? 'Đã đến điểm trả cho người gửi'
            : '${(meters / 1000).toStringAsFixed(1)} km • ${(meters / 1000 / 25 * 60).ceil()} phút';
        if (progress >= 1) _simulating = false;
      });
      final index = (progress * (points.length - 1)).floor();
      final ahead = points[(index + 2).clamp(0, points.length - 1).toInt()];
      _returnCameraFollower.follow(
        _returnMapController,
        _simulatedPosition!,
        ahead,
      );
      if (progress >= 1) timer.cancel();
    });
  }

  double _remainingReturnMeters(List<LatLng> points) {
    var result = 0.0;
    for (var i = 1; i < points.length; i++) {
      result += Geolocator.distanceBetween(
        points[i - 1].latitude,
        points[i - 1].longitude,
        points[i].latitude,
        points[i].longitude,
      );
    }
    return result;
  }

  double get _lat => double.parse('${widget.order['vi_do']}');
  double get _lng => double.parse('${widget.order['kinh_do']}');
  String get _code => '${widget.order['ma_van_don']}';
  String get _address => '${widget.order['dia_chi'] ?? ''}';

  void _message(String message) {
    if (mounted) {
      StaffNotice.show(context, message, error: true);
    }
  }

  Future<void> _complete() async {
    if (_busy) return;
    _simulationTimer?.cancel();
    final simulated = _simulatedPosition;
    setState(() => _simulating = false);
    setState(() => _busy = true);
    try {
      if (simulated == null) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          _message('Hãy cấp quyền vị trí để xác nhận trả kiện.');
          return;
        }
      }
      final image = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (image == null || !mounted) return;
      final capturedAt = DateTime.now();
      final gps = simulated == null
          ? await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 12),
              ),
            )
          : null;
      final position = simulated ?? LatLng(gps!.latitude, gps.longitude);
      if (Geolocator.distanceBetween(
            position.latitude,
            position.longitude,
            _lat,
            _lng,
          ) >
          500) {
        _message('Bạn cần đến trong phạm vi 500 m của người gửi.');
        return;
      }
      final stamped = await EvidenceImageService().stamp(
        sourceBytes: await image.readAsBytes(),
        orderId: (widget.order['id'] as num).toInt(),
        trackingCode: _code,
        evidenceLabel: 'ĐÃ TRẢ KIỆN CHO NGƯỜI GỬI',
        employeeName:
            '${CustomerAuthService.currentEmployee?['ho_ten'] ?? 'Nhân viên giao hàng'}',
        address: _address,
        latitude: position.latitude,
        longitude: position.longitude,
        capturedAt: capturedAt,
      );
      final url = await CloudinaryService().uploadEvidence(
        imageBytes: stamped,
        trackingCode: _code,
        evidenceType: simulated == null
            ? 'return_to_sender'
            : 'return_to_sender_simulated',
        orderId: (widget.order['id'] as num).toInt(),
        address: _address,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      final result = await Supabase.instance.client.rpc(
        'nhan_vien_giao_hoan_nguoi_gui',
        params: {
          'p_ma': _code,
          'p_minh_chung': url,
          'p_vi_do': position.latitude,
          'p_kinh_do': position.longitude,
        },
      );
      if (result == null) {
        _message('Không thể xác nhận: đơn không còn trong luồng hoàn.');
        return;
      }
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (error) {
      _message(error.message);
    } catch (_) {
      _message(
        'Không thể lưu minh chứng trả kiện. Hãy kiểm tra vị trí và kết nối rồi thử lại.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final destination = LatLng(_lat, _lng);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 44,
            height: 4,
            margin: const EdgeInsets.only(top: 4, bottom: 8),
            decoration: BoxDecoration(
            color: _jadeBorder,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: _jadePrimary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14), border: Border.all(color: _jadeBorder)),
            child: const Icon(Icons.local_shipping_rounded, color: _jadePrimary, size: 21),
          ),
          title: Text(
            'Đang giao hoàn tới người gửi',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          subtitle: Text(
            _directionsSummary ??
                (_expanded ? 'Trả kiện cho người gửi' : _address),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _jadeDeep, fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
          trailing: IconButton(
            tooltip: _expanded ? 'Thu gọn' : 'Mở thông tin điểm trả',
            icon: Icon(_expanded ? Icons.expand_more : Icons.expand_less),
            onPressed: () => setState(() => _expanded = !_expanded),
          ),
        ),
        if (_expanded) ...[
          Row(children: [
            const Icon(Icons.check_circle, color: _jadePrimary, size: 16),
            const SizedBox(width: 6),
            const Text('Kho nhận kiện', style: TextStyle(color: _jadeDeep, fontWeight: FontWeight.w700, fontSize: 12)),
            const Expanded(child: Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Divider(color: _jadePrimary))),
            const Icon(Icons.radio_button_checked, color: _jadePrimary, size: 16),
            const SizedBox(width: 6),
            const Text('Người gửi', style: TextStyle(color: _jadeDeep, fontWeight: FontWeight.w700, fontSize: 12)),
          ]),
          if (_returnOriginName != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.warehouse_outlined),
              title: Text(
                _approximateReturnOrigin
                    ? 'Điểm xuất phát mô phỏng'
                    : 'Xuất phát từ kho',
              ),
              subtitle: Text(
                _approximateReturnOrigin
                    ? 'Điểm thử gần người gửi, không phải vị trí thực của $_returnOriginName'
                    : _returnOriginName!,
              ),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.location_on_outlined),
            title: const Text('Điểm trả hàng'),
            subtitle: Text(_address),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _jadePrimary.withValues(alpha: 0.08),
              border: Border.all(color: _jadeBorder),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified_outlined, color: _jadePrimary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Không thu tiền khi trả kiện',
                    style: TextStyle(
                      color: _jadeDeep,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '0đ',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: _jadeDeep,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: _jadePrimary.withValues(alpha: 0.04),
              border: Border.all(color: _jadeBorder),
              borderRadius: BorderRadius.circular(14),
            ),
            child: ListTile(
              leading: const Icon(Icons.person_outline, color: _jadePrimary),
              title: Text(
                _loadingContact
                    ? 'Đang tải người gửi…'
                    : _senderName ?? 'Người gửi nhận lại kiện',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: _contactError != null
                  ? TextButton(
                      onPressed: _loadSenderContact,
                      child: Text('$_contactError Thử lại'),
                    )
                  : GestureDetector(
                      onTap: _callSender,
                      child: Text(
                        _loadingContact
                            ? ''
                            : (_senderPhone?.isNotEmpty == true
                                  ? _senderPhone!
                                  : 'Chưa có số điện thoại'),
                      ),
                    ),
              trailing: IconButton.filledTonal(
                tooltip: 'Gọi người gửi bằng điện thoại',
                onPressed: _senderPhone?.isNotEmpty == true
                    ? _callSender
                    : null,
                icon: const Icon(Icons.call_outlined),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_returnRouteError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _returnRouteError!,
                style: TextStyle(color: colors.error),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy || _loadingDirections || _simulating
                      ? null
                      : () async {
                          await _loadReturnRoute(fromWarehouse: false);
                        },
                  style: OutlinedButton.styleFrom(foregroundColor: _jadePrimary,
                    side: const BorderSide(color: _jadeBorder), minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  icon: const Icon(Icons.directions),
                  label: Text(
                    _loadingDirections
                        ? 'Đang tìm…'
                        : _returnRoute.isEmpty
                        ? 'Chỉ đường'
                        : 'Cập nhật đường',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy || _loadingDirections
                      ? null
                      : _toggleReturnSimulation,
                  style: OutlinedButton.styleFrom(foregroundColor: _jadePrimary,
                    side: const BorderSide(color: _jadeBorder), minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  icon: Icon(
                    _simulating ? Icons.pause : Icons.play_circle_outline,
                  ),
                  label: Text(_simulating ? 'Dừng giả lập' : 'Giả lập đi'),
                ),
              ),
            ],
          ),
          if (_simulatedPosition != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Đang dùng vị trí giả lập • Còn ${_simulationMeters!.round()} m'
                '\nGiả lập từ kho theo tuyến đường tới người gửi.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          FilledButton.icon(
            onPressed: _busy ? null : _complete,
            style: FilledButton.styleFrom(backgroundColor: _jadePrimary,
              foregroundColor: Colors.white, minimumSize: const Size(0, 46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(
              _busy ? 'Đang xác nhận…' : 'Chụp ảnh và xác nhận đã trả',
            ),
          ),
        ],
      ],
    );
    final map = FlutterMap(
      mapController: _returnMapController,
      options: MapOptions(initialCenter: destination, initialZoom: 14),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.vinexpress.app',
        ),
        if (_returnRoute.isNotEmpty)
          PolylineLayer(
            polylines: [
              Polyline(
                points: _returnRoute,
                strokeWidth: 6.5,
                color: _jadeBright,
                borderStrokeWidth: 2.5,
                borderColor: Colors.white,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (_simulatedPosition == null && _returnGpsPosition != null)
              Marker(
                point: _returnGpsPosition!,
                width: 42,
                height: 42,
                child: const CircleAvatar(
                  backgroundColor: _jadeDeep,
                  foregroundColor: Colors.white,
                  child: Icon(Icons.navigation),
                ),
              ),
            if (_simulatedPosition != null)
              Marker(
                point: _simulatedPosition!,
                width: 42,
                height: 42,
                child: const CircleAvatar(
                  backgroundColor: _jadeDeep,
                  foregroundColor: Colors.white,
                  child: Icon(Icons.delivery_dining),
                ),
              ),
            Marker(
              point: destination,
              width: 48,
              height: 48,
              child: const Tooltip(
                message: 'Điểm trả hàng cho người gửi',
                child: CircleAvatar(
                  backgroundColor: _jadePrimary,
                  foregroundColor: Colors.white,
                  child: Icon(Icons.location_on),
                ),
              ),
            ),
          ],
        ),
        RichAttributionWidget(
          attributions: [TextSourceAttribution('OpenStreetMap contributors')],
        ),
      ],
    );
    final panel = Material(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      color: colors.surface,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: details,
        ),
      ),
    );
    return DeliveryMapScaffold(
      code: _code,
      map: map,
      panel: panel,
      onRecenter: () => _returnMapController.move(
        _simulatedPosition ?? _returnGpsPosition ?? destination, 16,
      ),
      onExternalMap: () async {
        final uri = Uri.https('www.google.com', '/maps/dir/', {
          'api': '1',
          'destination': '$_lat,$_lng',
        });
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          _message('Không mở được Google Maps.');
        }
      },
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
          color: isDark ? const Color(0xFF172926) : _surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? const Color(0xFF1F3834) : _jadeBorder,
          ),
        ),
        child: child,
      ),
    );
  }
}

class _StaffHeader extends StatelessWidget {
  const _StaffHeader({
    required this.employeeName,
    required this.initials,
    required this.pickup,
    required this.completedCount,
    required this.activeCount,
    required this.walletBalance,
    required this.onOpenWallet,
  });

  final String employeeName;
  final String initials;
  final bool pickup;
  final int completedCount;
  final int activeCount;
  final double? walletBalance;
  final VoidCallback onOpenWallet;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_jadePrimary, _jadeDeep],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: _jadeDeep.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                ),
                child: AccountAvatar(
                  size: 46,
                  editable: false,
                  fallbackText: initials,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      employeeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pickup
                          ? 'Phụ trách lấy hàng trong khu vực'
                          : 'Phụ trách giao hàng chặng cuối',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.86),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (pickup)
            Row(
              children: [
                Expanded(
                  child: _HeaderMetric(
                    value: '$activeCount đơn',
                    label: 'Đang phụ trách',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _HeaderMetric(
                    value: '$completedCount đơn',
                    label: 'Đã lấy thành công',
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: _HeaderMetric(
                    value: '$activeCount kiện',
                    label: 'Đang giao hôm nay',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _HeaderMetric(
                    value: '$completedCount kiện',
                    label: 'Đã giao thành công',
                  ),
                ),
              ],
            ),
          const SizedBox(height: 10),
          Material(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: onOpenWallet,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: Colors.white,
                      size: 19,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        walletBalance == null
                            ? 'Ví đối soát'
                            : 'Ví đối soát: ${LastMilePaymentInfo.formatMoney(walletBalance!)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white70,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _HeaderMetric extends StatelessWidget {
  const _HeaderMetric({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.14),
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
            fontWeight: FontWeight.w900,
            fontSize: 21,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

class _SegmentSwitcher extends StatelessWidget {
  const _SegmentSwitcher({
    required this.showMyOrders,
    required this.availableCount,
    required this.mineCount,
    required this.onSelect,
    this.firstLabel = 'Đơn mới',
    this.secondLabel = 'Đơn của tôi',
  });

  final bool showMyOrders;
  final int availableCount;
  final int mineCount;
  final ValueChanged<bool> onSelect;
  final String firstLabel;
  final String secondLabel;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111F1D) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF1F3834) : _jadeBorder,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentButton(
              active: !showMyOrders,
              label: '$firstLabel ($availableCount)',
              onTap: () => onSelect(false),
            ),
          ),
          Expanded(
            child: _SegmentButton(
              active: showMyOrders,
              label: '$secondLabel ($mineCount)',
              onTap: () => onSelect(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.active,
    required this.label,
    required this.onTap,
  });

  final bool active;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? _jadePrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: active ? Colors.white : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.text,
    this.strong = false,
  });
  final IconData icon;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: _jadePrimary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                fontSize: strong ? 14 : 13,
                color: strong ? colors.onSurface : colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: _jadePrimary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.inventory_2_outlined,
                size: 36,
                color: _jadePrimary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Text(
              'Kéo xuống để làm mới danh sách',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 54,
            color: AppColors.error,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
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

class _PickupHistory extends StatelessWidget {
  const _PickupHistory({
    required this.pickup,
    required this.orders,
    required this.loading,
    required this.onRefresh,
  });

  final bool pickup;
  final List<Map<String, dynamic>> orders;
  final bool loading;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final border = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final colors = Theme.of(context).colorScheme;

    return RefreshIndicator(
      color: _jadePrimary,
      onRefresh: onRefresh,
      child: loading
          ? const Center(child: DotsLoadingIndicator())
          : orders.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 160),
                _EmptyState(
                  message: pickup
                      ? 'Chưa có lịch sử nhận hàng'
                      : 'Chưa có lịch sử giao hàng',
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
              itemCount: orders.length,
              itemBuilder: (context, index) {
                final order = orders[index];
                final address =
                    '${order['dia_chi'] ?? order['nguoi_nhan_dia_chi'] ?? ''}';
                final failed =
                    !pickup && order['trang_thai'] == 'GIAO_HANG_THAT_BAI';
                final returned =
                    !pickup &&
                    (order['la_giao_hoan'] == true ||
                        order['trang_thai'] == 'HOAN_HANG');
                final timeVal = returned
                    ? order['ngay_hoan_hang']
                    : failed
                    ? order['ngay_bao_that_bai']
                    : pickup
                    ? order['ngay_lay_hang']
                    : order['ngay_giao_hang'];
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: _jadePrimary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          pickup
                              ? Icons.inventory_2_outlined
                              : returned
                              ? Icons.assignment_return_outlined
                              : Icons.local_shipping_outlined,
                          color: _jadePrimary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${order['ma_van_don']}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              address,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${returned
                                  ? 'Đã giao hoàn cho người gửi'
                                  : failed
                                  ? 'Giao thất bại'
                                  : pickup
                                  ? 'Đã nhận'
                                  : 'Đã giao'}: ${_staffDateTime(timeVal)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: failed ? colors.error : _jadePrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (returned)
                              const Text(
                                'Đã trả kiện • Không thu COD',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _jadePrimary,
                                ),
                              ),
                            if (!failed && !returned)
                              Builder(
                                builder: (_) {
                                  final info = LastMilePaymentInfo.fromOrder(
                                    order,
                                    isDelivery: !pickup,
                                  );
                                  if (!info.hasData) {
                                    return const SizedBox.shrink();
                                  }
                                  final collected = pickup
                                      ? info.amountCollectedAtPickup
                                      : info.cod;
                                  final Color chipColor;
                                  final String chipLabel;
                                  final IconData chipIcon;
                                  if (collected > 0) {
                                    chipColor = isDark
                                        ? const Color(0xFFFBBF24)
                                        : const Color(0xFFB45309);
                                    chipLabel = pickup
                                        ? 'Đã đối soát ví: ${LastMilePaymentInfo.formatMoney(collected)}'
                                        : 'Đã đối soát COD: ${LastMilePaymentInfo.formatMoney(collected)}';
                                    chipIcon = Icons.payments_outlined;
                                  } else if (pickup && info.cod > 0) {
                                    chipColor = isDark
                                        ? const Color(0xFF38BDF8)
                                        : const Color(0xFF0369A1);
                                    chipLabel =
                                        'Chưa có giao dịch đối soát phí lấy hàng';
                                    chipIcon = Icons.local_atm_outlined;
                                  } else {
                                    chipColor = isDark
                                        ? const Color(0xFF34D399)
                                        : const Color(0xFF047857);
                                    chipLabel = info.isWallet
                                        ? 'Đã trả qua Ví • 0đ'
                                        : 'Không thu tiền mặt • 0đ';
                                    chipIcon =
                                        Icons.check_circle_outline_rounded;
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: chipColor.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            chipIcon,
                                            size: 13.5,
                                            color: chipColor,
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              chipLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.2,
                                                fontWeight: FontWeight.w800,
                                                color: chipColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.check_circle_rounded,
                        color: _jadeBright,
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

String _staffDateTime(dynamic value) {
  final time = DateTime.tryParse('$value')?.toLocal();
  if (time == null) return 'Không rõ';
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)} ${two(time.day)}/${two(time.month)}/${time.year}';
}

class _PickupAccount extends StatelessWidget {
  const _PickupAccount({
    required this.pickup,
    required this.employee,
    required this.walletBalance,
    required this.onOpenWallet,
    required this.onLogout,
  });
  final bool pickup;
  final Map<String, dynamic> employee;
  final double? walletBalance;
  final VoidCallback onOpenWallet;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final border = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final name = '${employee['ho_ten'] ?? 'Nhân viên'}';
    final phone = '${employee['so_dien_thoai'] ?? 'Chưa cập nhật'}';
    final email = '${employee['email'] ?? 'Chưa cập nhật'}';
    final warehouse =
        '${employee['ten_kho'] ?? employee['kho_hang_ten'] ?? 'Kho đã phân công'}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_jadePrimary, _jadeDeep],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              const AccountAvatar(size: 60),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pickup
                          ? 'Nhân viên lấy hàng • Lương theo tháng'
                          : 'Nhân viên giao hàng • Lương theo tháng',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.86),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.phone_outlined, color: _jadePrimary),
                title: const Text('Số điện thoại'),
                subtitle: Text(phone),
              ),
              Divider(height: 1, color: border),
              ListTile(
                leading: const Icon(Icons.email_outlined, color: _jadePrimary),
                title: const Text('Email'),
                subtitle: Text(email),
              ),
              Divider(height: 1, color: border),
              ListTile(
                leading: const Icon(
                  Icons.warehouse_outlined,
                  color: _jadePrimary,
                ),
                title: const Text('Kho làm việc'),
                subtitle: Text(warehouse),
              ),
              Divider(height: 1, color: border),
              ListTile(
                onTap: onOpenWallet,
                leading: const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: _jadePrimary,
                ),
                title: const Text('Ví đối soát'),
                subtitle: Text(
                  walletBalance == null
                      ? 'Nạp/rút và xem sao kê đối soát'
                      : 'Số dư khả dụng: ${LastMilePaymentInfo.formatMoney(walletBalance!)}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const AccountSettingsCard(title: 'Cài đặt tài khoản'),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: onLogout,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            side: BorderSide(color: AppColors.error.withValues(alpha: 0.4)),
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: const Icon(Icons.logout_rounded),
          label: const Text(
            'Đăng xuất',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _StaffStatsView extends StatelessWidget {
  const _StaffStatsView({
    required this.pickup,
    required this.completedOrders,
    required this.activeCount,
    required this.availableCount,
    required this.loading,
    required this.onRefresh,
  });

  final bool pickup;
  final List<Map<String, dynamic>> completedOrders;
  final int activeCount;
  final int availableCount;
  final bool loading;
  final Future<void> Function() onRefresh;

  DateTime? _orderTime(Map<String, dynamic> row) {
    final raw = pickup ? row['ngay_lay_hang'] : row['ngay_giao_hang'];
    return DateTime.tryParse('${raw ?? ''}')?.toLocal();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final border = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final colors = Theme.of(context).colorScheme;

    if (loading) {
      return const Center(child: DotsLoadingIndicator());
    }

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(now.year, now.month, 1);

    int todayCount = 0;
    int weekCount = 0;
    int monthCount = 0;
    double todayCashCollected = 0;
    double monthCashCollected = 0;
    bool hasPaymentData = false;

    final days = List.generate(
      7,
      (i) => todayStart.subtract(Duration(days: 6 - i)),
    );
    final dailyCounts = List<int>.filled(7, 0);

    for (final row in completedOrders) {
      final info = LastMilePaymentInfo.fromOrder(row, isDelivery: !pickup);
      if (info.hasData) hasPaymentData = true;
      final cashAmount = pickup ? info.amountCollectedAtPickup : info.cod;

      final dt = _orderTime(row);
      if (dt == null) continue;
      final d = DateTime(dt.year, dt.month, dt.day);
      if (d == todayStart) {
        todayCount++;
        todayCashCollected += cashAmount;
      }
      if (!d.isBefore(monthStart)) {
        monthCount++;
        monthCashCollected += cashAmount;
      }
      final diff = todayStart.difference(d).inDays;
      if (diff >= 0 && diff < 7) {
        weekCount++;
        dailyCounts[6 - diff]++;
      }
    }

    final maxDaily = dailyCounts.fold<int>(1, (m, c) => c > m ? c : m);
    final totalCompleted = completedOrders.length;
    final totalAll = totalCompleted + activeCount;
    final completionRate = totalAll == 0 ? 1.0 : totalCompleted / totalAll;
    final actionVerb = pickup ? 'lấy' : 'giao';

    return RefreshIndicator(
      color: _jadePrimary,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_jadePrimary, _jadeDeep],
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: _jadeDeep.withValues(alpha: 0.2),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.bar_chart_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pickup
                                ? 'Thống kê hiệu suất lấy hàng'
                                : 'Thống kê hiệu suất giao hàng',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Tổng hợp theo ngày, tuần và tháng',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _HeaderMetric(
                        value: '$todayCount',
                        label: 'Hôm nay đã $actionVerb',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _HeaderMetric(
                        value: '$weekCount',
                        label: '7 ngày qua',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _HeaderMetric(
                        value: '$monthCount',
                        label: 'Tháng này',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Biểu đồ cột 7 ngày gần nhất
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Sản lượng 7 ngày gần nhất',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _jadePrimary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$weekCount đơn',
                        style: const TextStyle(
                          color: _jadePrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 150,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(7, (i) {
                      final count = dailyCounts[i];
                      final ratio = count == 0 ? 0.06 : (count / maxDaily);
                      final isToday = i == 6;
                      final label = '${days[i].day}/${days[i].month}';
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                '$count',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: isToday
                                      ? _jadePrimary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    heightFactor: ratio.clamp(0.06, 1.0),
                                    child: Container(
                                      width: 22,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.bottomCenter,
                                          end: Alignment.topCenter,
                                          colors: isToday
                                              ? const [
                                                  _jadePrimary,
                                                  _jadeBright,
                                                ]
                                              : [
                                                  _jadePrimary.withValues(
                                                    alpha: 0.45,
                                                  ),
                                                  _jadeBright.withValues(
                                                    alpha: 0.65,
                                                  ),
                                                ],
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                isToday ? 'Nay' : label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isToday
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: isToday
                                      ? _jadePrimary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Tỷ lệ hoàn thành & tổng quan công việc
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Tiến độ hoàn thành',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '${(completionRate * 100).round()}%',
                      style: const TextStyle(
                        color: _jadePrimary,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: completionRate,
                    minHeight: 9,
                    backgroundColor: border,
                    color: _jadePrimary,
                  ),
                ),
                const SizedBox(height: 14),
                _StatSummaryRow(
                  icon: Icons.check_circle_outline_rounded,
                  label: 'Tổng đơn đã $actionVerb thành công',
                  value: '$totalCompleted đơn',
                ),
                Divider(height: 18, color: border),
                _StatSummaryRow(
                  icon: Icons.delivery_dining_rounded,
                  label: 'Đang phụ trách hiện tại',
                  value: '$activeCount đơn',
                ),
                if (pickup) ...[
                  Divider(height: 18, color: border),
                  _StatSummaryRow(
                    icon: Icons.inventory_2_outlined,
                    label: 'Đơn mới chờ nhận trong khu vực',
                    value: '$availableCount đơn',
                  ),
                ],
              ],
            ),
          ),
          if (hasPaymentData) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.payments_outlined,
                        color: isDark
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFFB45309),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          pickup
                              ? 'Tiền đã đối soát qua ví (phí lấy)'
                              : 'Tiền COD đã đối soát qua ví',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _StatSummaryRow(
                    icon: Icons.today_outlined,
                    label: 'Hôm nay đã đối soát',
                    value: LastMilePaymentInfo.formatMoney(todayCashCollected),
                  ),
                  Divider(height: 18, color: border),
                  _StatSummaryRow(
                    icon: Icons.calendar_month_outlined,
                    label: 'Tháng này đã đối soát',
                    value: LastMilePaymentInfo.formatMoney(monthCashCollected),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    pickup
                        ? 'Đây là phí ship tiền mặt khách trả đã được đối soát trừ từ ví (lương vẫn tính theo tháng, không cộng % hoa hồng theo đơn).'
                        : 'Đây là tiền COD thu từ người nhận đã đối soát trừ ví và chuyển người gửi (lương vẫn tính theo tháng, không cộng % hoa hồng theo đơn).',
                    style: TextStyle(
                      fontSize: 11.8,
                      color: colors.onSurfaceVariant,
                      height: 1.35,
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
}

class _StatSummaryRow extends StatelessWidget {
  const _StatSummaryRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 19, color: _jadePrimary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 13.5, color: colors.onSurfaceVariant),
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        ),
      ],
    );
  }
}

class _DeliveryFloatingTabBar extends StatelessWidget {
  const _DeliveryFloatingTabBar({
    required this.currentIndex,
    required this.onSelect,
    required this.onScanQr,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onScanQr;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pillBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final border = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        bottomInset > 0 ? bottomInset : 14,
      ),
      child: SizedBox(
        height: 76,
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: border),
                boxShadow: [
                  BoxShadow(
                    color: _jadeDeep.withValues(alpha: isDark ? 0.35 : 0.14),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _FloatingNavItem(
                      icon: Icons.local_shipping_outlined,
                      activeIcon: Icons.local_shipping_rounded,
                      label: 'Đơn giao',
                      active: currentIndex == 0,
                      onTap: () => onSelect(0),
                    ),
                  ),
                  Expanded(
                    child: _FloatingNavItem(
                      icon: Icons.history_outlined,
                      activeIcon: Icons.history_rounded,
                      label: 'Lịch sử',
                      active: currentIndex == 1,
                      onTap: () => onSelect(1),
                    ),
                  ),
                  const SizedBox(width: 66),
                  Expanded(
                    child: _FloatingNavItem(
                      icon: Icons.bar_chart_outlined,
                      activeIcon: Icons.bar_chart_rounded,
                      label: 'Thống kê',
                      active: currentIndex == 2,
                      onTap: () => onSelect(2),
                    ),
                  ),
                  Expanded(
                    child: _FloatingNavItem(
                      icon: Icons.person_outline_rounded,
                      activeIcon: Icons.person_rounded,
                      label: 'Tài khoản',
                      active: currentIndex == 3,
                      onTap: () => onSelect(3),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 0,
              child: Tooltip(
                message: 'Quét mã kiện tại kho',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onScanQr,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [_jadePrimary, _jadeDeep],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF0A1413)
                              : Colors.white,
                          width: 4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: _jadePrimary.withValues(alpha: 0.4),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.qr_code_scanner_rounded,
                        color: Colors.white,
                        size: 27,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatingNavItem extends StatelessWidget {
  const _FloatingNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = active ? _jadePrimary : colors.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(active ? activeIcon : icon, size: 22, color: color),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
