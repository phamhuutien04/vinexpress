import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/customer_auth_service.dart';
import '../../services/order_service.dart';
import '../shared/support_chat_screen.dart';
import 'create_order_screen.dart';
import 'customer_account_screen.dart';
import 'customer_notifications_screen.dart';
import 'customer_wallet_screen.dart';
import 'order_history_screen.dart';
import 'order_tracking_screen.dart';
import 'widgets/customer_design.dart';
import '../../widgets/cubox_ui.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  final _orderService = OrderService();
  int _waitingCount = 0;
  int _deliveringCount = 0;
  int _deliveredCount = 0;
  bool _loadingSummary = true;
  String? _summaryError;
  List<Map<String, dynamic>> _orders = [];
  int _unreadNotifications = 0;
  int _selectedTab = 0;
  String _historyTitle = 'Lịch sử đơn hàng';
  Set<String>? _historyStatuses;

  Map<String, dynamic> get _customer =>
      CustomerAuthService.currentCustomer ?? const {};

  List<Map<String, dynamic>> get _recentOrders => _orders.take(3).toList();

  String get _historyKey {
    final statuses = _historyStatuses?.toList() ?? <String>[];
    statuses.sort();
    return '$_historyTitle:${statuses.join(',')}';
  }

  @override
  void initState() {
    super.initState();
    _loadOrderSummary();
  }

  Future<void> _loadOrderSummary() async {
    if (mounted) {
      setState(() {
        _loadingSummary = true;
        _summaryError = null;
      });
    }
    try {
      final results = await Future.wait([
        _orderService.getCustomerOrders(),
        CustomerNotificationsScreen.countUnread(),
      ]);
      final orders = results[0] as List<Map<String, dynamic>>;
      final unread = results[1] as int;
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _unreadNotifications = unread;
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
      });
    } on OrderServiceException catch (error) {
      if (mounted) setState(() => _summaryError = error.message);
    } finally {
      if (mounted) setState(() => _loadingSummary = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = (_customer['ho_ten'] as String?)?.trim();
    final displayName = name == null || name.isEmpty ? 'Khách hàng' : name;
    final theme = Theme.of(context);

    final address = (_customer['dia_chi'] as String?)?.trim();

    final homeTab = Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: RefreshIndicator(
        onRefresh: _loadOrderSummary,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              BrandHeader(
                padding: EdgeInsets.fromLTRB(
                  constraints.maxWidth >= 900 ? 32 : 20,
                  10,
                  constraints.maxWidth >= 900 ? 32 : 12,
                  22,
                ),
                child: CustomerConstrained(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _HomeTopBar(
                        name: displayName,
                        unread: _unreadNotifications,
                        onNotifications: () => _openNotifications(context),
                        onAccount: () => _openAccount(context),
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Expanded(
                              child: Text(
                                'Hôm nay bạn\nmuốn gửi gì?',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 27,
                                  height: 1.18,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ),
                            ParcelIllustration(
                              size: constraints.maxWidth < 360 ? 96 : 116,
                              onDark: true,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _ShipCard(
                          from: address == null || address.isEmpty
                              ? 'Địa chỉ của bạn'
                              : address,
                          onCreate: () => _openCreateOrder(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: CustomerUi.pagePadding(
                  constraints.maxWidth,
                  bottom: 0,
                ),
                child: CustomerConstrained(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CustomerPanel(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: QuickAction(
                                image: AppIcons.createOrder,
                                label: 'Tạo đơn',
                                onTap: () => _openCreateOrder(context),
                              ),
                            ),
                            Expanded(
                              child: QuickAction(
                                image: AppIcons.orders,
                                label: 'Đơn hàng',
                                color: AppColors.secondary,
                                onTap: () => _openHistory(context),
                              ),
                            ),
                            Expanded(
                              child: QuickAction(
                                image: AppIcons.wallet,
                                label: 'Ví',
                                color: const Color(0xFFE88E0C),
                                onTap: () => _selectTab(2),
                              ),
                            ),
                            Expanded(
                              child: QuickAction(
                                image: AppIcons.support,
                                label: 'Hỗ trợ',
                                color: AppColors.success,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const SupportChatScreen(),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _TrackingPanel(
                        onTrack: (code) => _trackOrder(context, code),
                      ),
                      const SizedBox(height: 30),
                      CustomerSectionHeader(
                        title: 'Đơn hàng của bạn',
                        subtitle: 'Theo dõi nhanh trạng thái các đơn gần đây',
                        actionLabel: 'Xem tất cả',
                        onAction: () => _openHistory(context),
                      ),
                      const SizedBox(height: 14),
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
                        _OrderOverview(
                          waiting: _waitingCount,
                          delivering: _deliveringCount,
                          delivered: _deliveredCount,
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
                      const SizedBox(height: 30),
                      CustomerSectionHeader(
                        title: 'Đơn gần đây',
                        actionLabel: _recentOrders.isEmpty
                            ? null
                            : 'Xem tất cả',
                        onAction: () => _openHistory(context),
                      ),
                      const SizedBox(height: 12),
                      if (_loadingSummary)
                        const Column(
                          children: [
                            CustomerSkeleton(height: 118),
                            SizedBox(height: 10),
                            CustomerSkeleton(height: 118),
                          ],
                        )
                      else if (_recentOrders.isEmpty)
                        CustomerPanel(
                          child: CustomerEmptyState(
                            icon: Icons.inventory_2_outlined,
                            image: AppIcons.createOrder,
                            title: 'Chưa có đơn hàng',
                            message: 'Tạo đơn đầu tiên để bắt đầu gửi hàng.',
                            actionLabel: 'Tạo đơn',
                            onAction: () => _openCreateOrder(context),
                          ),
                        )
                      else
                        _RecentOrders(orders: _recentOrders),
                      const SizedBox(height: 24),
                      const FlaticonCredit(),
                    ],
                  ),
                ),
              ),
            ],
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
              key: ValueKey(_historyKey),
              title: _historyTitle,
              statuses: _historyStatuses,
            ),
            CustomerWalletScreen(isActive: _selectedTab == 2),
            const CustomerAccountScreen(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          // Vị trí 2 là nút "Tạo đơn" nổi ở giữa, không phải một tab.
          selectedIndex: _selectedTab < 2 ? _selectedTab : _selectedTab + 1,
          onDestinationSelected: (index) {
            if (index == 2) {
              _openCreateOrder(context);
              return;
            }
            _selectTab(index < 2 ? index : index - 1);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Trang chủ',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Đơn hàng',
            ),
            NavigationDestination(
              icon: _CreateOrderNavButton(),
              label: 'Tạo đơn',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet_rounded),
              label: 'Ví',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_circle_outlined),
              selectedIcon: Icon(Icons.account_circle_rounded),
              label: 'Tài khoản',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCreateOrder(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateOrderScreen()),
    );
    await _loadOrderSummary();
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
        const SnackBar(content: Text('Không tìm thấy mã vận đơn của bạn.')),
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

  void _openAccount(BuildContext context) {
    setState(() => _selectedTab = 3);
  }

  Future<void> _openNotifications(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const CustomerNotificationsScreen(),
      ),
    );
    final unread = await CustomerNotificationsScreen.countUnread();
    if (mounted) setState(() => _unreadNotifications = unread);
  }
}

class _HomeTopBar extends StatelessWidget {
  const _HomeTopBar({
    required this.name,
    required this.unread,
    required this.onNotifications,
    required this.onAccount,
  });

  final String name;
  final int unread;
  final VoidCallback onNotifications;
  final VoidCallback onAccount;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      InkWell(
        onTap: onAccount,
        customBorder: const CircleBorder(),
        child: CircleAvatar(
          radius: 20,
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          child: Text(
            name.characters.first.toUpperCase(),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Xin chào,',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 13,
              ),
            ),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      const SupportChatButton(),
      IconButton(
        tooltip: 'Thông báo',
        onPressed: onNotifications,
        icon: Badge(
          isLabelVisible: unread > 0,
          backgroundColor: AppColors.accent,
          smallSize: 9,
          child: const Icon(Icons.notifications_none_rounded),
        ),
      ),
    ],
  );
}

/// Thẻ trắng trong header: Lấy hàng → Giao đến + nút tạo đơn.
class _ShipCard extends StatelessWidget {
  const _ShipCard({required this.from, required this.onCreate});

  final String from;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RouteStops(
            fromLabel: 'Lấy hàng tại',
            fromValue: from,
            toLabel: 'Giao đến',
            toValue: 'Nhập địa chỉ người nhận',
            onTap: onCreate,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Tạo đơn hàng'),
          ),
        ],
      ),
    );
  }
}

/// Nút tròn nổi ở giữa thanh điều hướng.
class _CreateOrderNavButton extends StatelessWidget {
  const _CreateOrderNavButton();

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(
      color: AppColors.primary,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(
          color: AppColors.primary.withValues(alpha: 0.35),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
  );
}

class _TrackingPanel extends StatefulWidget {
  const _TrackingPanel({required this.onTrack});

  final ValueChanged<String> onTrack;

  @override
  State<_TrackingPanel> createState() => _TrackingPanelState();
}

class _TrackingPanelState extends State<_TrackingPanel> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _controller.text.trim();
    if (code.isEmpty) return;
    widget.onTrack(code);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CustomerPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Image.asset(AppIcons.tracking, width: 40, height: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tra cứu vận đơn',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Xem hành trình đơn hàng của bạn',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Mã vận đơn',
              hintText: 'Ví dụ: VEX123456',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: Padding(
                padding: const EdgeInsets.all(6),
                child: FilledButton(
                  onPressed: _submit,
                  child: const Text('Tra cứu'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderOverview extends StatelessWidget {
  const _OrderOverview({
    required this.waiting,
    required this.delivering,
    required this.delivered,
    required this.onWaiting,
    required this.onDelivering,
    required this.onDelivered,
  });

  final int waiting;
  final int delivering;
  final int delivered;
  final VoidCallback onWaiting;
  final VoidCallback onDelivering;
  final VoidCallback onDelivered;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 330;
      final tiles = [
        _StatusTile(
          image: AppIcons.waitingPickup,
          title: 'Chờ lấy hàng',
          value: waiting,
          color: AppColors.accent,
          onTap: onWaiting,
        ),
        _StatusTile(
          image: AppIcons.inTransit,
          title: 'Đang vận chuyển',
          value: delivering,
          color: AppColors.primary,
          onTap: onDelivering,
        ),
        _StatusTile(
          image: AppIcons.delivered,
          title: 'Đã giao',
          value: delivered,
          color: AppColors.success,
          onTap: onDelivered,
        ),
      ];
      if (compact) {
        return Column(
          children: [
            tiles[0],
            const SizedBox(height: 10),
            tiles[1],
            const SizedBox(height: 10),
            tiles[2],
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: tiles[0]),
          const SizedBox(width: 10),
          Expanded(child: tiles[1]),
          const SizedBox(width: 10),
          Expanded(child: tiles[2]),
        ],
      );
    },
  );
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.image,
    required this.title,
    required this.value,
    required this.onTap,
    required this.color,
  });

  final String image;
  final String title;
  final int value;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: dark ? null : AppColors.softShadow(strength: 0.8),
      ),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            constraints: const BoxConstraints.tightFor(height: 128),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .13),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Image.asset(
                          image,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '$value',
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 25,
                          height: 1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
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
    );
  }
}

class _CustomerDivider extends StatelessWidget {
  const _CustomerDivider();

  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    indent: 68,
    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.6),
  );
}

class _RecentOrders extends StatelessWidget {
  const _RecentOrders({required this.orders});

  final List<Map<String, dynamic>> orders;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: isDark ? null : AppColors.softShadow(strength: 0.8),
      ),
      child: Column(
        children: [
          for (var index = 0; index < orders.length; index++) ...[
            _RecentOrderRow(order: orders[index]),
            if (index < orders.length - 1) const _CustomerDivider(),
          ],
        ],
      ),
    );
  }
}

class _RecentOrderRow extends StatelessWidget {
  const _RecentOrderRow({required this.order});

  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final statusValue = '${order['trang_thai']}';
    final status = _status(order);
    final canTrack = const {
      'CHO_LAY_HANG',
      'DA_LAY_HANG',
      'DANG_VAN_CHUYEN',
      'DEN_KHO_TRUNG_CHUYEN',
      'DEN_KHO_DICH',
      'GIAO_CHO_SHIPPER',
      'DANG_GIAO_HANG',
    }.contains(statusValue);
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: canTrack
          ? () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    OrderTrackingScreen(orderId: (order['id'] as num).toInt()),
              ),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: status.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.inventory_2_outlined, color: status.color),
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
                          '${order['ma_van_don']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        status.label,
                        style: TextStyle(
                          color: status.color,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${order['nguoi_nhan_dia_chi']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (canTrack) ...[
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right_rounded),
            ],
          ],
        ),
      ),
    );
  }

  static _HomeStatus _status(Map<String, dynamic> order) {
    final value = '${order['trang_thai']}';
    if (value == 'CHO_LAY_HANG') {
      return const _HomeStatus('Chờ lấy', Color(0xFFB26A00));
    }
    if (value == 'DA_LAY_HANG') {
      final distance = (order['khoang_cach_km'] as num?)?.toDouble();
      final isDirectDelivery =
          order['phuong_tien'] == 'XE_MAY' ||
          (distance != null && distance <= 50);
      if (isDirectDelivery) {
        return const _HomeStatus('Đang giao', Color(0xFF276E8C));
      }
      return const _HomeStatus('Về kho', Color(0xFF276E8C));
    }
    if (value == 'DA_GIAO_HANG') {
      return const _HomeStatus('Đã giao', Color(0xFF287A4B));
    }
    if (value == 'DA_HUY') {
      return const _HomeStatus('Đã hủy', AppColors.error);
    }
    return const _HomeStatus('Đang giao', Color(0xFF276E8C));
  }
}

class _SummarySkeleton extends StatelessWidget {
  const _SummarySkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      CustomerSkeleton(height: 108),
      SizedBox(height: 10),
      Row(
        children: [
          Expanded(child: CustomerSkeleton(height: 92)),
          SizedBox(width: 10),
          Expanded(child: CustomerSkeleton(height: 92)),
        ],
      ),
    ],
  );
}

class _HomeStatus {
  const _HomeStatus(this.label, this.color);

  final String label;
  final Color color;
}
