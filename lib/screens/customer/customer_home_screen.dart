import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../services/customer_auth_service.dart';
import '../../services/order_service.dart';
import '../../services/support_chat_service.dart';
import '../../services/system_notification_service.dart';
import '../../services/wallet_service.dart';
import '../../widgets/vinexpress_logo.dart';
import '../shared/support_chat_screen.dart';
import 'create_order_screen.dart';
import 'customer_account_screen.dart';
import 'customer_ai_assistant_screen.dart';
import 'customer_notifications_screen.dart';
import 'customer_wallet_screen.dart';
import 'order_history_screen.dart';
import 'order_tracking_screen.dart';
import 'widgets/customer_design.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTint = Color(0xFFE0F7F4);
  static const _jadeTintSoft = Color(0xFFF2FAFA);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _inkPrimary = Color(0xFF0F2421);
  static const _inkSecondary = Color(0xFF4A6360);

  final _orderService = OrderService();
  final _supportService = SupportChatService();
  final _walletService = WalletService();
  int _waitingCount = 0;
  int _deliveringCount = 0;
  int _deliveredCount = 0;
  bool _loadingSummary = true;
  String? _summaryError;
  List<Map<String, dynamic>> _orders = [];
  final Map<int, String> _knownOrderStatuses = {};
  final Map<int, int?> _knownOrderAssignees = {};
  bool _walletSeeded = false;
  int _unreadNotifications = 0;
  int _unreadSupport = 0;
  int _selectedTab = 0;
  String _historyTitle = 'Lịch sử đơn hàng';
  Set<String>? _historyStatuses;
  RealtimeChannel? _supportChannel;
  RealtimeChannel? _customerEventsChannel;
  Timer? _supportTimer;

  Map<String, dynamic> get _customer =>
      CustomerAuthService.currentCustomer ?? const {};

  List<Map<String, dynamic>> get _recentOrders => _orders.take(3).toList();

  @override
  void initState() {
    super.initState();
    final cached = OrderService.cachedCustomerOrders;
    if (cached != null) {
      _applyOrdersData(cached);
      _loadingSummary = false;
    }
    _loadOrderSummary(silent: cached != null);
    _refreshSupportUnread();
    unawaited(_syncWalletNotifications(initialSeed: true));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(SystemNotificationService.instance.ensurePermission());
    });
    _supportChannel = _supportService.subscribeThread(
      onChanged: _refreshSupportUnread,
    );
    _subscribeCustomerEvents();
    _supportTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _refreshSupportUnread();
      unawaited(_loadOrderSummary(forceRefresh: true, silent: true));
      unawaited(_syncWalletNotifications());
    });
  }

  void _subscribeCustomerEvents() {
    final customerId = (_customer['id'] as num?)?.toInt();
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    var channel = Supabase.instance.client.channel('customer-live-$uid');
    if (customerId != null) {
      channel = channel.onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'don_hang',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'khach_hang_id',
          value: customerId,
        ),
        callback: (_) {
          unawaited(_loadOrderSummary(forceRefresh: true, silent: true));
        },
      );
    }
    _customerEventsChannel = channel
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'giao_dich_vi',
          callback: (_) {
            unawaited(_syncWalletNotifications());
          },
        )
        .subscribe();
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
            'cust_wallet_tx_${rawId ?? '${tx['loai']}_${tx['so_tien']}_${tx['ngay_tao']}'}';
        if (firstRun) {
          SystemNotificationService.instance.seedDeliveredKey(key);
          continue;
        }
        final msg = SystemNotificationService.describeWalletTransaction(
          tx,
          isEmployee: false,
        );
        if (msg != null) {
          await SystemNotificationService.instance.showOnce(
            eventKey: key,
            title: msg.$1,
            body: msg.$2,
            subText: 'Ví VinExpress',
          );
        } else {
          SystemNotificationService.instance.seedDeliveredKey(key);
        }
      }
      if (!firstRun) {
        final unread = await CustomerNotificationsScreen.countUnread();
        if (mounted && unread != _unreadNotifications) {
          setState(() => _unreadNotifications = unread);
        }
      }
    } catch (_) {}
  }

  void _applyOrdersData(
    List<Map<String, dynamic>> orders, {
    bool notifyStatusChanges = false,
  }) {
    final hadBaseline = _knownOrderStatuses.isNotEmpty;
    if (notifyStatusChanges && hadBaseline) {
      for (final order in orders) {
        final id = (order['id'] as num?)?.toInt();
        final status = '${order['trang_thai'] ?? ''}';
        if (id == null || status.isEmpty) continue;
        final code = '${order['ma_van_don'] ?? '#$id'}';
        final previous = _knownOrderStatuses[id];
        final prevAssignee = _knownOrderAssignees[id];
        final currentAssignee =
            (order['nhan_vien_hien_tai_id'] as num?)?.toInt() ??
            (order['nhan_vien_lay_hang_id'] as num?)?.toInt();

        if (previous != null && previous != status) {
          unawaited(
            SystemNotificationService.instance.showOnce(
              eventKey: 'cust_order_status_${id}_$status',
              title: 'Cập nhật đơn hàng $code',
              body: _statusNotificationBody(code, status),
              subText: 'Đơn hàng',
            ),
          );
        } else if (status == 'CHO_LAY_HANG' &&
            prevAssignee == null &&
            currentAssignee != null &&
            _knownOrderAssignees.containsKey(id)) {
          unawaited(
            SystemNotificationService.instance.showOnce(
              eventKey: 'cust_order_accepted_${id}_$currentAssignee',
              title: 'Đơn $code đã có nhân viên tiếp nhận',
              body:
                  'Nhân viên VinExpress đang trên đường di chuyển tới điểm lấy hàng.',
              subText: 'Lấy hàng',
            ),
          );
        }
      }
    }
    for (final order in orders) {
      final id = (order['id'] as num?)?.toInt();
      final status = '${order['trang_thai'] ?? ''}';
      if (id != null && status.isNotEmpty) {
        _knownOrderStatuses[id] = status;
        _knownOrderAssignees[id] =
            (order['nhan_vien_hien_tai_id'] as num?)?.toInt() ??
            (order['nhan_vien_lay_hang_id'] as num?)?.toInt();
      }
    }

    _orders = orders;
    _waitingCount = orders
        .where((order) => order['trang_thai'] == 'CHO_LAY_HANG')
        .length;
    _deliveredCount = orders
        .where((order) => order['trang_thai'] == 'DA_GIAO_HANG')
        .length;
    _deliveringCount = orders.where((order) {
      return const {
        'DA_LAY_HANG',
        'DANG_VAN_CHUYEN',
        'DEN_KHO_TRUNG_CHUYEN',
        'DEN_KHO_DICH',
        'GIAO_CHO_SHIPPER',
        'DANG_GIAO_HANG',
      }.contains(order['trang_thai']);
    }).length;
  }

  @override
  void dispose() {
    _supportTimer?.cancel();
    if (_supportChannel != null) {
      Supabase.instance.client.removeChannel(_supportChannel!);
    }
    if (_customerEventsChannel != null) {
      Supabase.instance.client.removeChannel(_customerEventsChannel!);
    }
    super.dispose();
  }

  Future<void> _refreshSupportUnread() async {
    final count = await _supportService.getUserUnreadCount();
    if (!mounted || count == _unreadSupport) return;
    final previous = _unreadSupport;
    setState(() => _unreadSupport = count);
    if (count > previous) {
      unawaited(
        SystemNotificationService.instance.showOnce(
          eventKey: 'cust_cskh_unread_$count',
          title: 'Phản hồi mới từ CSKH VinExpress',
          body: 'Bạn có $count tin nhắn hỗ trợ chưa đọc. Nhấn để xem ngay.',
          subText: 'CSKH',
        ),
      );
    }
  }

  String _statusNotificationBody(String code, String status) => switch (status) {
    'DA_LAY_HANG' => 'Nhân viên đã nhận kiện $code từ người gửi.',
    'DEN_KHO_TRUNG_CHUYEN' => 'Kiện hàng $code đã nhập kho trung chuyển.',
    'DA_XEP_HANG' || 'DANG_VAN_CHUYEN' =>
      'Kiện hàng $code đang trên xe vận chuyển liên tỉnh.',
    'DEN_KHO_DICH' => 'Kiện hàng $code đã đến kho đích khu vực nhận.',
    'GIAO_CHO_SHIPPER' || 'DANG_GIAO_HANG' =>
      'Nhân viên giao hàng đang trên đường giao đơn $code!',
    'DA_GIAO_HANG' => 'Đơn hàng $code đã được giao thành công.',
    'GIAO_HANG_THAT_BAI' || 'HOAN_HANG' =>
      'Đơn hàng $code giao chưa thành công và đang xử lý hoàn trả.',
    'DA_HUY' => 'Đơn hàng $code đã được hủy.',
    _ => 'Trạng thái đơn hàng $code vừa được cập nhật.',
  };

  Future<void> _loadOrderSummary({
    bool forceRefresh = false,
    bool silent = false,
  }) async {
    if (mounted && !silent) {
      setState(() {
        _loadingSummary = true;
        _summaryError = null;
      });
    }
    try {
      final orders = await _orderService.getCustomerOrders(
        forceRefresh: forceRefresh,
      );
      final unread = await CustomerNotificationsScreen.countUnread();
      if (!mounted) return;
      setState(() {
        _applyOrdersData(orders, notifyStatusChanges: true);
        _unreadNotifications = unread;
      });
    } on OrderServiceException catch (error) {
      if (mounted) setState(() => _summaryError = error.message);
    } finally {
      if (mounted) setState(() => _loadingSummary = false);
    }
  }

  Route<void> _fadeRoute(Widget page) => PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  );

  Future<void> _openAiAssistant() async {
    await Navigator.of(
      context,
    ).push(_fadeRoute(const CustomerAiAssistantScreen()));
  }

  Future<void> _openSupportChat() async {
    await Navigator.of(context).push(_fadeRoute(const SupportChatScreen()));
    if (mounted) _refreshSupportUnread();
  }

  Future<void> _openNotifications() async {
    await Navigator.of(
      context,
    ).push(_fadeRoute(const CustomerNotificationsScreen()));
    final unread = await CustomerNotificationsScreen.countUnread();
    if (mounted) setState(() => _unreadNotifications = unread);
  }

  Future<void> _scanTrackingQr() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _TrackingQrScannerScreen()),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    await _trackOrder(context, code);
  }

  @override
  Widget build(BuildContext context) {
    final name = (_customer['ho_ten'] as String?)?.trim();
    final displayName = name == null || name.isEmpty ? 'Khách hàng' : name;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0A1413) : _jadeTintSoft;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark
        ? const Color(0xFF1F3834)
        : _jadeBorder.withValues(alpha: .75);
    final inkPrimary = isDark ? const Color(0xFFF1FAF9) : _inkPrimary;
    final inkSecondary = isDark ? const Color(0xFF93B3AE) : _inkSecondary;

    final desktopHome = MediaQuery.sizeOf(context).width >= 1100;
    final homeTab = desktopHome ? Scaffold(
      backgroundColor: pageBg,
      body: RefreshIndicator(
        onRefresh: () => _loadOrderSummary(forceRefresh: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(32),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(borderRadius: BorderRadius.circular(24), child: _JadeHeroHeader(
                displayName: displayName,
                unreadNotifications: _unreadNotifications,
                unreadSupport: _unreadSupport,
                onAiTap: _openAiAssistant,
                onSupportTap: _openSupportChat,
                onNotificationsTap: _openNotifications,
              )),
              const SizedBox(height: 24),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Tạo và tra cứu đơn', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: inkPrimary)),
                  const SizedBox(height: 12),
                  _FloatingCommandCard(cardBg: cardBg, cardBorder: cardBorder, inkPrimary: inkPrimary, inkSecondary: inkSecondary, isDark: isDark, onCreateOrder: () => _openCreateOrder(context), onScanQr: _scanTrackingQr, onTrack: (code) => _trackOrder(context, code)),
                ])),
                const SizedBox(width: 24),
                Expanded(flex: 6, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [Expanded(child: Text('Đơn hàng của bạn', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: inkPrimary))), TextButton(onPressed: () => _openHistory(context), child: const Text('Xem tất cả'))]),
                  const SizedBox(height: 12),
                  if (_loadingSummary) const _SummarySkeleton()
                  else if (_summaryError != null) CustomerPanel(child: CustomerEmptyState(icon: Icons.cloud_off_outlined, title: 'Chưa tải được đơn hàng', message: _summaryError!, actionLabel: 'Thử lại', onAction: _loadOrderSummary))
                  else _JadeOrderStatsRow(waiting: _waitingCount, delivering: _deliveringCount, delivered: _deliveredCount, cardBg: cardBg, cardBorder: cardBorder, inkPrimary: inkPrimary, inkSecondary: inkSecondary, isDark: isDark,
                    onWaiting: () => _openHistory(context, title: 'Đơn chờ lấy hàng', statuses: const {'CHO_LAY_HANG'}),
                    onDelivering: () => _openHistory(context, title: 'Đơn đang giao', statuses: const {'DA_LAY_HANG', 'DANG_VAN_CHUYEN', 'DEN_KHO_TRUNG_CHUYEN', 'DEN_KHO_DICH', 'GIAO_CHO_SHIPPER', 'DANG_GIAO_HANG'}),
                    onDelivered: () => _openHistory(context, title: 'Đơn đã giao', statuses: const {'DA_GIAO_HANG'})),
                  const SizedBox(height: 24),
                  Text('Đơn gần đây', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: inkPrimary)),
                  const SizedBox(height: 12),
                  if (_loadingSummary) const CustomerSkeleton(height: 76)
                  else if (_recentOrders.isEmpty) CustomerPanel(child: CustomerEmptyState(icon: Icons.inventory_2_outlined, title: 'Chưa có đơn hàng', message: 'Tạo đơn đầu tiên để bắt đầu gửi hàng.', actionLabel: 'Tạo đơn mới', onAction: () => _openCreateOrder(context)))
                  else _JadeRecentOrdersList(orders: _recentOrders, cardBg: cardBg, cardBorder: cardBorder, inkPrimary: inkPrimary, inkSecondary: inkSecondary, isDark: isDark),
                ])),
              ]),
            ]),
          )),
        ),
      ),
    ) : Scaffold(
      backgroundColor: pageBg,
      body: RefreshIndicator(
        color: _jadePrimary,
        onRefresh: () => _loadOrderSummary(forceRefresh: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width >= 1100 ? 1100 : 680,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Vibrant Turquoise-Jade Header + Floating Command Card
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _JadeHeroHeader(
                        displayName: displayName,
                        unreadNotifications: _unreadNotifications,
                        unreadSupport: _unreadSupport,
                        onAiTap: _openAiAssistant,
                        onSupportTap: _openSupportChat,
                        onNotificationsTap: _openNotifications,
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          MediaQuery.paddingOf(context).top + 224,
                          16,
                          0,
                        ),
                        child: _FloatingCommandCard(
                          cardBg: cardBg,
                          cardBorder: cardBorder,
                          inkPrimary: inkPrimary,
                          inkSecondary: inkSecondary,
                          isDark: isDark,
                          onCreateOrder: () => _openCreateOrder(context),
                          onScanQr: _scanTrackingQr,
                          onTrack: (code) => _trackOrder(context, code),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // Đơn hàng của bạn
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Đơn hàng của bạn',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.15,
                                      color: inkPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Theo dõi nhanh trạng thái các đơn gần đây',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: inkSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _openHistory(context),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                  'Xem tất cả',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: _jadePrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_loadingSummary)
                          const _SummarySkeleton()
                        else if (_summaryError != null)
                          CustomerPanel(
                            child: CustomerEmptyState(
                              icon: Icons.cloud_off_outlined,
                              title: 'Chưa tải được đơn hàng',
                              message: _summaryError!,
                              actionLabel: 'Thử lại',
                              onAction: _loadOrderSummary,
                            ),
                          )
                        else
                          _JadeOrderStatsRow(
                            waiting: _waitingCount,
                            delivering: _deliveringCount,
                            delivered: _deliveredCount,
                            cardBg: cardBg,
                            cardBorder: cardBorder,
                            inkPrimary: inkPrimary,
                            inkSecondary: inkSecondary,
                            isDark: isDark,
                            onWaiting: () => _openHistory(
                              context,
                              title: 'Đơn chờ lấy hàng',
                              statuses: const {'CHO_LAY_HANG'},
                            ),
                            onDelivering: () => _openHistory(
                              context,
                              title: 'Đơn đang giao',
                              statuses: const {
                                'DA_LAY_HANG',
                                'DANG_VAN_CHUYEN',
                                'DEN_KHO_TRUNG_CHUYEN',
                                'DEN_KHO_DICH',
                                'GIAO_CHO_SHIPPER',
                                'DANG_GIAO_HANG',
                              },
                            ),
                            onDelivered: () => _openHistory(
                              context,
                              title: 'Đơn đã giao',
                              statuses: const {'DA_GIAO_HANG'},
                            ),
                          ),
                        const SizedBox(height: 24),

                        // Đơn gần đây
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Đơn gần đây',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.15,
                                color: inkPrimary,
                              ),
                            ),
                            if (_recentOrders.isNotEmpty)
                              GestureDetector(
                                onTap: () => _openHistory(context),
                                child: const Text(
                                  'Xem tất cả',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: _jadePrimary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_loadingSummary)
                          const Column(
                            children: [
                              CustomerSkeleton(height: 76),
                              SizedBox(height: 10),
                              CustomerSkeleton(height: 76),
                            ],
                          )
                        else if (_recentOrders.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: cardBorder),
                            ),
                            child: CustomerEmptyState(
                              icon: Icons.inventory_2_outlined,
                              title: 'Chưa có đơn hàng',
                              message: 'Tạo đơn đầu tiên để bắt đầu gửi hàng.',
                              actionLabel: 'Tạo đơn mới',
                              onAction: () => _openCreateOrder(context),
                            ),
                          )
                        else
                          _JadeRecentOrdersList(
                            orders: _recentOrders,
                            cardBg: cardBg,
                            cardBorder: cardBorder,
                            inkPrimary: inkPrimary,
                            inkSecondary: inkSecondary,
                            isDark: isDark,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return PopScope(
      canPop: _selectedTab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _selectedTab != 0) {
          setState(() => _selectedTab = 0);
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _selectedTab,
          children: [
            homeTab,
            OrderHistoryScreen(
              title: _historyTitle,
              statuses: _historyStatuses,
            ),
            CustomerWalletScreen(isActive: _selectedTab == 2),
            const CustomerAccountScreen(),
          ],
        ),
        bottomNavigationBar: _JadeBottomNav(
          selectedIndex: _selectedTab,
          onSelected: _selectTab,
          onCreateOrder: () => _openCreateOrder(context),
          isDark: isDark,
        ),
      ),
    );
  }

  Future<void> _openCreateOrder(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateOrderScreen()),
    );
    await _loadOrderSummary(forceRefresh: true, silent: _orders.isNotEmpty);
  }

  Future<void> _trackOrder(BuildContext context, String code) async {
    final normalized = code.trim().toUpperCase();
    Map<String, dynamic>? match;
    for (final order in _orders) {
      if ('${order['ma_van_don']}'.trim().toUpperCase() == normalized) {
        match = order;
        break;
      }
    }
    if (match == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text('Không tìm thấy mã vận đơn của bạn.')),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            OrderTrackingScreen(orderId: (match!['id'] as num).toInt()),
      ),
    );
  }

  void _selectTab(int index) {
    setState(() {
      _selectedTab = index;
      if (index == 1) {
        _historyTitle = 'Lịch sử đơn hàng';
        _historyStatuses = null;
      }
    });
  }

  void _openHistory(
    BuildContext context, {
    String title = 'Lịch sử đơn hàng',
    Set<String>? statuses,
  }) {
    setState(() {
      _historyTitle = title;
      _historyStatuses = statuses;
      _selectedTab = 1;
    });
  }
}

class _JadeHeroHeader extends StatelessWidget {
  const _JadeHeroHeader({
    required this.displayName,
    required this.unreadNotifications,
    required this.unreadSupport,
    required this.onAiTap,
    required this.onSupportTap,
    required this.onNotificationsTap,
  });

  final String displayName;
  final int unreadNotifications;
  final int unreadSupport;
  final VoidCallback onAiTap;
  final VoidCallback onSupportTap;
  final VoidCallback onNotificationsTap;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: _CustomerHomeScreenState._jadeDeep,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        child: Stack(
          children: [
            // Delivery photo background aligned right (opacity 45%)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.45,
                  child: Image.asset(
                    'assets/customer/hero_courier.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment.centerRight,
                  ),
                ),
              ),
            ),
            // Horizontal jade gradient overlay so left text is crisp & photo shines on right
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        _CustomerHomeScreenState._jadeDeep.withValues(
                          alpha: 0.95,
                        ),
                        _CustomerHomeScreenState._jadePrimary.withValues(
                          alpha: 0.80,
                        ),
                        _CustomerHomeScreenState._jadePrimary.withValues(
                          alpha: 0.55,
                        ),
                      ],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, topPad + 16, 16, 114),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top bar
                  Row(
                    children: [
                      const VinExpressLogo(size: 40),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'VinExpress',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                height: 1.15,
                              ),
                            ),
                            Text(
                              'Giao hàng mọi nơi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      _HeaderCircleButton(
                        tooltip: 'Trợ lý AI VinExpress',
                        onTap: onAiTap,
                        backgroundColor: Colors.white,
                        iconColor: _CustomerHomeScreenState._jadePrimary,
                        icon: Icons.auto_awesome_rounded,
                        elevated: true,
                      ),
                      const SizedBox(width: 6),
                      _HeaderCircleButton(
                        tooltip: 'Hỗ trợ CSKH',
                        onTap: onSupportTap,
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        iconColor: Colors.white,
                        icon: Icons.headset_mic_rounded,
                        showDot: unreadSupport > 0,
                      ),
                      const SizedBox(width: 6),
                      _HeaderCircleButton(
                        tooltip: 'Thông báo',
                        onTap: onNotificationsTap,
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        iconColor: Colors.white,
                        icon: Icons.notifications_none_rounded,
                        showDot: unreadNotifications > 0,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Greeting Pill
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _CustomerHomeScreenState._jadeDeep.withValues(
                        alpha: 0.88,
                      ),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: _CustomerHomeScreenState._jadeBright,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Xin chào, $displayName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Headline & subtitle
                  const Text(
                    'Giao tận nơi, trọn vẹn niềm tin.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.35,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tạo đơn trong vài bước. Theo dõi hành trình mọi lúc.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 13.5,
                      height: 1.35,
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

class _HeaderCircleButton extends StatelessWidget {
  const _HeaderCircleButton({
    required this.tooltip,
    required this.onTap,
    required this.backgroundColor,
    required this.iconColor,
    required this.icon,
    this.showDot = false,
    this.elevated = false,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Color backgroundColor;
  final Color iconColor;
  final IconData icon;
  final bool showDot;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        shape: const CircleBorder(),
        elevation: elevated ? 2 : 0,
        shadowColor: Colors.black26,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 36,
            height: 36,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: 19, color: iconColor),
                if (showDot)
                  Positioned(
                    top: 6,
                    right: 7,
                    child: Container(
                      width: 8.5,
                      height: 8.5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _CustomerHomeScreenState._jadePrimary,
                          width: 1.5,
                        ),
                      ),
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

class _FloatingCommandCard extends StatefulWidget {
  const _FloatingCommandCard({
    required this.cardBg,
    required this.cardBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.isDark,
    required this.onCreateOrder,
    required this.onScanQr,
    required this.onTrack,
  });

  final Color cardBg;
  final Color cardBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final bool isDark;
  final VoidCallback onCreateOrder;
  final VoidCallback onScanQr;
  final ValueChanged<String> onTrack;

  @override
  State<_FloatingCommandCard> createState() => _FloatingCommandCardState();
}

class _FloatingCommandCardState extends State<_FloatingCommandCard> {
  final _codeCtrl = TextEditingController();

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text('Vui lòng nhập mã vận đơn.')),
      );
      return;
    }
    widget.onTrack(code);
  }

  @override
  Widget build(BuildContext context) {
    final inputBg = widget.isDark
        ? const Color(0xFF172926)
        : const Color(0xFFF5F9F9);
    final qrBg = widget.isDark
        ? _CustomerHomeScreenState._jadePrimary.withValues(alpha: 0.22)
        : _CustomerHomeScreenState._jadeTint;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: widget.cardBg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: widget.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: widget.isDark ? 0.35 : 0.08),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Primary CTA Row: Tạo đơn mới + Quét QR
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: widget.onCreateOrder,
                  style: FilledButton.styleFrom(
                    backgroundColor: _CustomerHomeScreenState._jadePrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                  label: const Text(
                    'Tạo đơn mới',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Tooltip(
                message: 'Quét mã vận đơn',
                child: Material(
                  color: qrBg,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: widget.onScanQr,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        Icons.qr_code_scanner_rounded,
                        size: 22,
                        color: widget.isDark
                            ? _CustomerHomeScreenState._jadeBright
                            : _CustomerHomeScreenState._jadePrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: widget.cardBorder),
          const SizedBox(height: 12),

          // Tra cứu vận đơn
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tra cứu vận đơn',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: widget.inkPrimary,
                ),
              ),
              Text(
                'Xem hành trình đơn',
                style: TextStyle(fontSize: 12.5, color: widget.inkSecondary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 5, 5, 5),
            decoration: BoxDecoration(
              color: inputBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: widget.cardBorder),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: _CustomerHomeScreenState._jadePrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _codeCtrl,
                    textInputAction: TextInputAction.search,
                    textCapitalization: TextCapitalization.characters,
                    onSubmitted: (_) => _submit(),
                    style: TextStyle(fontSize: 14, color: widget.inkPrimary),
                    decoration: InputDecoration(
                      hintText: 'Nhập mã vận đơn...',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: widget.inkSecondary,
                      ),
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: _CustomerHomeScreenState._jadePrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Tra cứu',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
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

class _JadeOrderStatsRow extends StatelessWidget {
  const _JadeOrderStatsRow({
    required this.waiting,
    required this.delivering,
    required this.delivered,
    required this.cardBg,
    required this.cardBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.isDark,
    required this.onWaiting,
    required this.onDelivering,
    required this.onDelivered,
  });

  final int waiting;
  final int delivering;
  final int delivered;
  final Color cardBg;
  final Color cardBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final bool isDark;
  final VoidCallback onWaiting;
  final VoidCallback onDelivering;
  final VoidCallback onDelivered;

  @override
  Widget build(BuildContext context) {
    final jadeHighlightBg = isDark
        ? _CustomerHomeScreenState._jadePrimary.withValues(alpha: 0.22)
        : _CustomerHomeScreenState._jadeTint;
    final jadeHighlightBorder = _CustomerHomeScreenState._jadePrimary.withValues(
      alpha: isDark ? 0.5 : 0.28,
    );
    final jadeText = isDark
        ? _CustomerHomeScreenState._jadeBright
        : _CustomerHomeScreenState._jadePrimary;

    return Row(
      children: [
        Expanded(
          child: _JadeStatTile(
            count: waiting,
            label: 'Chờ lấy',
            icon: Icons.inventory_2_outlined,
            bgColor: cardBg,
            borderColor: cardBorder,
            iconBg: isDark
                ? const Color(0xFF3B2E12)
                : const Color(0xFFFEF3C7),
            iconColor: isDark
                ? const Color(0xFFFBBF24)
                : const Color(0xFF92400E),
            countColor: inkPrimary,
            labelColor: inkSecondary,
            onTap: onWaiting,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _JadeStatTile(
            count: delivering,
            label: 'Đang giao',
            icon: Icons.local_shipping_rounded,
            bgColor: jadeHighlightBg,
            borderColor: jadeHighlightBorder,
            iconBg: _CustomerHomeScreenState._jadePrimary,
            iconColor: Colors.white,
            countColor: jadeText,
            labelColor: jadeText,
            onTap: onDelivering,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _JadeStatTile(
            count: delivered,
            label: 'Đã giao',
            icon: Icons.check_circle_outline_rounded,
            bgColor: cardBg,
            borderColor: cardBorder,
            iconBg: isDark
                ? const Color(0xFF103322)
                : const Color(0xFFDCFCE7),
            iconColor: isDark
                ? const Color(0xFF4ADE80)
                : const Color(0xFF166534),
            countColor: inkPrimary,
            labelColor: inkSecondary,
            onTap: onDelivered,
          ),
        ),
      ],
    );
  }
}

class _JadeStatTile extends StatelessWidget {
  const _JadeStatTile({
    required this.count,
    required this.label,
    required this.icon,
    required this.bgColor,
    required this.borderColor,
    required this.iconBg,
    required this.iconColor,
    required this.countColor,
    required this.labelColor,
    required this.onTap,
  });

  final int count;
  final String label;
  final IconData icon;
  final Color bgColor;
  final Color borderColor;
  final Color iconBg;
  final Color iconColor;
  final Color countColor;
  final Color labelColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 18, color: iconColor),
                  ),
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: countColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: labelColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JadeRecentOrdersList extends StatelessWidget {
  const _JadeRecentOrdersList({
    required this.orders,
    required this.cardBg,
    required this.cardBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.isDark,
  });

  final List<Map<String, dynamic>> orders;
  final Color cardBg;
  final Color cardBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < orders.length; i++) ...[
          _JadeRecentOrderCard(
            order: orders[i],
            cardBg: cardBg,
            cardBorder: cardBorder,
            inkPrimary: inkPrimary,
            inkSecondary: inkSecondary,
            isDark: isDark,
          ),
          if (i < orders.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _JadeRecentOrderCard extends StatelessWidget {
  const _JadeRecentOrderCard({
    required this.order,
    required this.cardBg,
    required this.cardBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.isDark,
  });

  final Map<String, dynamic> order;
  final Color cardBg;
  final Color cardBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final status = '${order['trang_thai'] ?? ''}';
    final code = '${order['ma_van_don'] ?? '#${order['id'] ?? ''}'}';
    final receiver = '${order['ten_nguoi_nhan'] ?? ''}'.trim();
    final address = '${order['dia_chi_giao'] ?? ''}'.trim();
    final routeText = address.isNotEmpty
        ? (receiver.isNotEmpty ? '$receiver · $address' : address)
        : (receiver.isNotEmpty ? 'Người nhận: $receiver' : 'Đơn giao hàng VinExpress');
    final visual = _statusVisual(status, isDark);

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          final id = (order['id'] as num?)?.toInt();
          if (id == null) return;
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => OrderTrackingScreen(orderId: id),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: visual.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(visual.icon, size: 20, color: visual.fg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            code,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: inkPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: visual.bg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            visual.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: visual.fg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      routeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: inkSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 20, color: inkSecondary),
            ],
          ),
        ),
      ),
    );
  }

  _OrderStatusVisual _statusVisual(String status, bool isDark) {
    switch (status) {
      case 'CHO_LAY_HANG':
        return _OrderStatusVisual(
          label: 'Chờ lấy',
          icon: Icons.inventory_2_outlined,
          bg: isDark ? const Color(0xFF3B2E12) : const Color(0xFFFEF3C7),
          fg: isDark ? const Color(0xFFFBBF24) : const Color(0xFF92400E),
        );
      case 'DA_GIAO_HANG':
        return _OrderStatusVisual(
          label: 'Đã giao',
          icon: Icons.check_circle_outline_rounded,
          bg: isDark ? const Color(0xFF103322) : const Color(0xFFDCFCE7),
          fg: isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534),
        );
      case 'DA_HUY':
        return _OrderStatusVisual(
          label: 'Đã hủy',
          icon: Icons.cancel_outlined,
          bg: AppColors.error.withValues(alpha: isDark ? 0.22 : 0.12),
          fg: AppColors.error,
        );
      case 'GIAO_HANG_THAT_BAI':
      case 'GIAO_THAT_BAI':
        return _OrderStatusVisual(
          label: 'Giao thất bại',
          icon: Icons.error_outline_rounded,
          bg: AppColors.error.withValues(alpha: isDark ? 0.22 : 0.12),
          fg: AppColors.error,
        );
      case 'HOAN_HANG':
      case 'DANG_HOAN_HANG':
      case 'DA_HOAN_HANG':
        return _OrderStatusVisual(
          label: 'Hoàn hàng',
          icon: Icons.assignment_return_outlined,
          bg: isDark ? const Color(0xFF3B2E12) : const Color(0xFFFEF3C7),
          fg: isDark ? const Color(0xFFFBBF24) : const Color(0xFF92400E),
        );
      default:
        return _OrderStatusVisual(
          label: 'Đang giao',
          icon: Icons.local_shipping_outlined,
          bg: isDark
              ? _CustomerHomeScreenState._jadePrimary.withValues(alpha: 0.22)
              : _CustomerHomeScreenState._jadeTint,
          fg: isDark
              ? _CustomerHomeScreenState._jadeBright
              : _CustomerHomeScreenState._jadePrimary,
        );
    }
  }
}

class _OrderStatusVisual {
  const _OrderStatusVisual({
    required this.label,
    required this.icon,
    required this.bg,
    required this.fg,
  });

  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;
}

class _JadeBottomNav extends StatelessWidget {
  const _JadeBottomNav({
    required this.selectedIndex,
    required this.onSelected,
    required this.onCreateOrder,
    required this.isDark,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onCreateOrder;
  final bool isDark;

  static const _items = [
    (
      label: 'Trang chủ',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    (
      label: 'Đơn hàng',
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long_rounded,
    ),
    (
      label: 'Ví',
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet_rounded,
    ),
    (
      label: 'Tài khoản',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final pageBg = isDark
        ? const Color(0xFF0A1413)
        : _CustomerHomeScreenState._jadeTintSoft;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final border = isDark
        ? const Color(0xFF1F3834)
        : _CustomerHomeScreenState._jadeBorder;
    final inactiveColor = isDark
        ? const Color(0xFF93B3AE)
        : _CustomerHomeScreenState._inkSecondary;
    final activeColor = isDark
        ? _CustomerHomeScreenState._jadeBright
        : _CustomerHomeScreenState._jadeDeep;

    Widget navItem(int i) {
      final selected = selectedIndex == i;
      return Expanded(
        child: InkWell(
          onTap: () => onSelected(i),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? _items[i].activeIcon : _items[i].icon,
                  size: 21,
                  color: selected ? activeColor : inactiveColor,
                ),
                const SizedBox(height: 3),
                Text(
                  _items[i].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                    color: selected ? activeColor : inactiveColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      color: pageBg,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.34 : 0.08,
                          ),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        navItem(0),
                        navItem(1),
                        const SizedBox(width: 64),
                        navItem(2),
                        navItem(3),
                      ],
                    ),
                  ),
                  Positioned(
                    top: -14,
                    child: Tooltip(
                      message: 'Tạo đơn hàng mới',
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: onCreateOrder,
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  _CustomerHomeScreenState._jadePrimary,
                                  _CustomerHomeScreenState._jadeDeep,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: pageBg, width: 4),
                              boxShadow: [
                                BoxShadow(
                                  color: _CustomerHomeScreenState._jadePrimary
                                      .withValues(alpha: 0.32),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.add_rounded,
                              color: Colors.white,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SummarySkeleton extends StatelessWidget {
  const _SummarySkeleton();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: CustomerSkeleton(height: 82)),
        SizedBox(width: 10),
        Expanded(child: CustomerSkeleton(height: 82)),
        SizedBox(width: 10),
        Expanded(child: CustomerSkeleton(height: 82)),
      ],
    );
  }
}

class _TrackingQrScannerScreen extends StatefulWidget {
  const _TrackingQrScannerScreen();

  @override
  State<_TrackingQrScannerScreen> createState() =>
      _TrackingQrScannerScreenState();
}

class _TrackingQrScannerScreenState extends State<_TrackingQrScannerScreen> {
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quét mã vận đơn')),
      body: MobileScanner(
        onDetect: (capture) {
          if (_handled) return;
          for (final barcode in capture.barcodes) {
            final value = barcode.rawValue?.trim();
            if (value != null && value.isNotEmpty) {
              _handled = true;
              Navigator.of(context).pop(value);
              break;
            }
          }
        },
      ),
    );
  }
}
