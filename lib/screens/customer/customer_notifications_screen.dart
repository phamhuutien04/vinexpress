import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_colors.dart';
import '../../services/order_service.dart';
import '../../services/wallet_service.dart';
import 'widgets/customer_design.dart';

enum _NotificationFilter { all, wallet, order }

enum _DateFilterMode { all, last7Days, dateRange, singleDay }

class _HighlightNotification {
  const _HighlightNotification({
    required this.id,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.icon,
    required this.color,
    this.amountText,
    this.badgeText,
  });

  final String id;
  final _NotificationFilter category;
  final String title;
  final String subtitle;
  final DateTime timestamp;
  final IconData icon;
  final Color color;
  final String? amountText;
  final String? badgeText;
}

class CustomerNotificationsScreen extends StatefulWidget {
  const CustomerNotificationsScreen({super.key});

  static const _readIdsPrefKey = 'vinexpress_customer_read_notifications_v1';

  static Future<Set<String>> loadReadIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_readIdsPrefKey) ?? const <String>[];
      return list.toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Future<void> saveReadIds(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Giữ tối đa 500 mã đã đọc gần nhất để tránh phình bộ nhớ cục bộ.
      final trimmed = ids.length > 500
          ? ids.skip(ids.length - 500).toList()
          : ids.toList();
      await prefs.setStringList(_readIdsPrefKey, trimmed);
    } catch (_) {}
  }

  static Future<List<_HighlightNotification>> _fetchAll() async {
    final results = await Future.wait([
      WalletService().getTransactions().catchError(
        (_) => <Map<String, dynamic>>[],
      ),
      OrderService().getCustomerOrders().catchError(
        (_) => <Map<String, dynamic>>[],
      ),
    ]);
    final transactions = results[0];
    final orders = results[1];

    return <_HighlightNotification>[
      ...transactions.map(_fromWalletTransaction),
      ...orders.map(_fromOrderHighlight).whereType<_HighlightNotification>(),
    ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  static Future<int> countUnread() async {
    try {
      final values = await Future.wait([_fetchAll(), loadReadIds()]);
      final all = values[0] as List<_HighlightNotification>;
      final readIds = values[1] as Set<String>;
      return all.where((item) => !readIds.contains(item.id)).length;
    } catch (_) {
      return 0;
    }
  }

  static _HighlightNotification _fromWalletTransaction(
    Map<String, dynamic> tx,
  ) {
    final type = '${tx['loai'] ?? ''}'.trim().toUpperCase();
    final amount = (tx['so_tien'] as num?)?.round() ?? 0;
    final money = _money(amount);
    final orderCode = '${tx['ma_van_don'] ?? ''}'.trim();
    final note = '${tx['noi_dung'] ?? ''}'.trim();
    final detail = [
      if (orderCode.isNotEmpty) 'Mã đơn: $orderCode',
      if (note.isNotEmpty) note,
    ].join(' • ');
    final time =
        DateTime.tryParse(
          '${tx['ngay_tao'] ?? tx['thoi_gian'] ?? ''}',
        )?.toLocal() ??
        DateTime.now();
    final stableId =
        'tx_${tx['id'] ?? '${type}_${amount}_${time.millisecondsSinceEpoch}'}';

    return switch (type) {
      'NAP_TIEN' => _HighlightNotification(
        id: stableId,
        category: _NotificationFilter.wallet,
        title: 'Nạp tiền vào ví thành công',
        subtitle: detail.isEmpty
            ? 'Số dư ví VinExpress đã được cộng thêm.'
            : detail,
        timestamp: time,
        icon: Icons.add_card_rounded,
        color: const Color(0xFF059669),
        amountText: '+$money',
        badgeText: 'Nạp tiền',
      ),
      'NHAN_COD' => _HighlightNotification(
        id: stableId,
        category: _NotificationFilter.wallet,
        title: 'Cộng tiền thu hộ COD vào ví',
        subtitle: detail.isEmpty ? 'Tiền thu hộ COD đã về ví của bạn.' : detail,
        timestamp: time,
        icon: Icons.payments_rounded,
        color: const Color(0xFF00A896),
        amountText: '+$money',
        badgeText: 'Cộng COD',
      ),
      'HOAN_THANH_TOAN_DON_HANG' || 'HOAN_COD' || 'HOAN_RUT' =>
        _HighlightNotification(
          id: stableId,
          category: _NotificationFilter.wallet,
          title: switch (type) {
            'HOAN_RUT' => 'Hoàn tiền yêu cầu rút bị từ chối',
            'HOAN_COD' => 'Hoàn tiền COD về ví',
            _ => 'Hoàn phí đơn hàng đã hủy',
          },
          subtitle: detail.isEmpty
              ? 'Số tiền đã được hoàn lại vào ví VinExpress.'
              : detail,
          timestamp: time,
          icon: Icons.replay_circle_filled_rounded,
          color: const Color(0xFF0284C7),
          amountText: '+$money',
          badgeText: 'Hoàn tiền',
        ),
      'RUT_TIEN' => _HighlightNotification(
        id: stableId,
        category: _NotificationFilter.wallet,
        title: 'Rút tiền về ngân hàng thành công',
        subtitle: detail.isEmpty
            ? 'Giao dịch rút tiền đã được duyệt và chuyển khoản.'
            : detail,
        timestamp: time,
        icon: Icons.account_balance_rounded,
        color: const Color(0xFFD97706),
        amountText: '-$money',
        badgeText: 'Rút tiền',
      ),
      'YEU_CAU_RUT' => _HighlightNotification(
        id: stableId,
        category: _NotificationFilter.wallet,
        title: 'Đã gửi yêu cầu rút tiền',
        subtitle: detail.isEmpty
            ? 'Yêu cầu rút tiền đang chờ quản trị viên xác nhận.'
            : detail,
        timestamp: time,
        icon: Icons.hourglass_top_rounded,
        color: const Color(0xFFF59E0B),
        amountText: '-$money',
        badgeText: 'Chờ duyệt rút',
      ),
      'THU_NHAP_GIAO_HANG' => _HighlightNotification(
        id: stableId,
        category: _NotificationFilter.wallet,
        title: 'Cộng thu nhập vào ví',
        subtitle: detail.isEmpty ? 'Số dư ví đã được cộng thêm.' : detail,
        timestamp: time,
        icon: Icons.trending_up_rounded,
        color: const Color(0xFF059669),
        amountText: '+$money',
        badgeText: 'Cộng tiền',
      ),
      _ => _HighlightNotification(
        id: stableId,
        category: _NotificationFilter.wallet,
        title: type == 'TRU_COD' ? 'Khấu trừ COD' : 'Thanh toán bằng ví',
        subtitle: detail.isEmpty ? 'Biến động số dư ví VinExpress.' : detail,
        timestamp: time,
        icon: Icons.account_balance_wallet_rounded,
        color: AppColors.error,
        amountText: '-$money',
        badgeText: 'Chi tiêu ví',
      ),
    };
  }

  static _HighlightNotification? _fromOrderHighlight(
    Map<String, dynamic> order,
  ) {
    final status = '${order['trang_thai'] ?? ''}'.trim();
    final code = '${order['ma_van_don'] ?? ''}'.trim();
    final receiver = '${order['nguoi_nhan_ten'] ?? ''}'.trim();
    final time =
        DateTime.tryParse(
          '${order['ngay_giao_hang'] ?? order['ngay_lay_hang'] ?? order['ngay_tao'] ?? ''}',
        )?.toLocal() ??
        DateTime.now();

    return switch (status) {
      'DA_GIAO_HANG' => _HighlightNotification(
        id: 'ord_delivered_${order['id']}',
        category: _NotificationFilter.order,
        title: 'Đơn $code đã giao thành công',
        subtitle: receiver.isNotEmpty
            ? 'Đã giao tới người nhận $receiver.'
            : 'Kiện hàng đã được giao thành công.',
        timestamp: time,
        icon: Icons.check_circle_rounded,
        color: AppColors.success,
        badgeText: 'Giao thành công',
      ),
      'GIAO_HANG_THAT_BAI' => _HighlightNotification(
        id: 'ord_failed_${order['id']}',
        category: _NotificationFilter.order,
        title: 'Đơn $code giao hàng thất bại',
        subtitle:
            'Shipper báo giao không thành công và đang hoàn hàng về người gửi.',
        timestamp: time,
        icon: Icons.error_rounded,
        color: AppColors.error,
        badgeText: 'Giao thất bại',
      ),
      'HOAN_HANG' => _HighlightNotification(
        id: 'ord_returned_${order['id']}',
        category: _NotificationFilter.order,
        title: 'Đơn $code đã hoàn hàng',
        subtitle: 'Kiện hàng đã được hoàn trả lại cho người gửi.',
        timestamp: time,
        icon: Icons.assignment_return_rounded,
        color: Colors.deepOrange,
        badgeText: 'Hoàn hàng',
      ),
      'DA_HUY' => _HighlightNotification(
        id: 'ord_cancelled_${order['id']}',
        category: _NotificationFilter.order,
        title: 'Đơn $code đã hủy',
        subtitle: '${order['ghi_chu'] ?? 'Đơn hàng đã bị hủy.'}',
        timestamp: time,
        icon: Icons.cancel_rounded,
        color: AppColors.error,
        badgeText: 'Đã hủy',
      ),
      _ => null,
    };
  }

  static String _money(int value) {
    final formatted = value.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
    return '$formattedđ';
  }

  @override
  State<CustomerNotificationsScreen> createState() =>
      _CustomerNotificationsScreenState();
}

class _CustomerNotificationsScreenState
    extends State<CustomerNotificationsScreen> {
  bool _loading = true;
  String? _error;
  _NotificationFilter _filter = _NotificationFilter.all;
  _DateFilterMode _dateMode = _DateFilterMode.all;
  DateTimeRange? _selectedRange;
  DateTime? _selectedDay;
  List<_HighlightNotification> _items = const [];
  Set<String> _readIds = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final values = await Future.wait([
        CustomerNotificationsScreen._fetchAll(),
        CustomerNotificationsScreen.loadReadIds(),
      ]);
      if (!mounted) return;
      setState(() {
        _items = values[0] as List<_HighlightNotification>;
        _readIds = values[1] as Set<String>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Không thể tải thông báo. Vui lòng thử lại.';
        _loading = false;
      });
    }
  }

  Future<void> _markAsRead(String id) async {
    if (_readIds.contains(id)) return;
    final next = <String>{..._readIds, id};
    setState(() => _readIds = next);
    await CustomerNotificationsScreen.saveReadIds(next);
  }

  Future<void> _markAllAsRead() async {
    if (_items.isEmpty) return;
    final next = <String>{..._readIds, ..._items.map((e) => e.id)};
    setState(() => _readIds = next);
    await CustomerNotificationsScreen.saveReadIds(next);
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _selectedRange,
      helpText: 'Chọn khoảng ngày',
      cancelText: 'Hủy',
      confirmText: 'Áp dụng',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedRange = picked;
      _selectedDay = null;
      _dateMode = _DateFilterMode.dateRange;
    });
  }

  Future<void> _pickSingleDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDate: _selectedDay ?? now,
      helpText: 'Chọn ngày',
      cancelText: 'Hủy',
      confirmText: 'Áp dụng',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDay = picked;
      _selectedRange = null;
      _dateMode = _DateFilterMode.singleDay;
    });
  }

  bool _matchesDate(DateTime dt) {
    final day = DateTime(dt.year, dt.month, dt.day);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_dateMode) {
      _DateFilterMode.all => true,
      _DateFilterMode.last7Days => !day.isBefore(
        today.subtract(const Duration(days: 6)),
      ),
      _DateFilterMode.dateRange =>
        _selectedRange == null ||
            (!day.isBefore(
                  DateTime(
                    _selectedRange!.start.year,
                    _selectedRange!.start.month,
                    _selectedRange!.start.day,
                  ),
                ) &&
                !day.isAfter(
                  DateTime(
                    _selectedRange!.end.year,
                    _selectedRange!.end.month,
                    _selectedRange!.end.day,
                  ),
                )),
      _DateFilterMode.singleDay =>
        _selectedDay == null ||
            (day.year == _selectedDay!.year &&
                day.month == _selectedDay!.month &&
                day.day == _selectedDay!.day),
    };
  }

  List<_HighlightNotification> get _dateFilteredItems =>
      _items.where((e) => _matchesDate(e.timestamp)).toList();

  List<_HighlightNotification> get _filteredItems {
    final byDate = _dateFilteredItems;
    if (_filter == _NotificationFilter.all) return byDate;
    return byDate.where((e) => e.category == _filter).toList();
  }

  int get _unreadCount =>
      _items.where((item) => !_readIds.contains(item.id)).length;

  @override
  Widget build(BuildContext context) {
    final byDate = _dateFilteredItems;
    final walletCount = byDate
        .where((e) => e.category == _NotificationFilter.wallet)
        .length;
    final orderCount = byDate
        .where((e) => e.category == _NotificationFilter.order)
        .length;
    final visible = _filteredItems;
    final unread = _unreadCount;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Thông báo'),
            if (unread > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.error,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$unread mới',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (unread > 0)
            TextButton.icon(
              onPressed: _markAllAsRead,
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: const Text('Đọc tất cả'),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: CustomerUi.pagePadding(constraints.maxWidth),
            children: [
              CustomerConstrained(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Bộ lọc ngày gọn đẹp: 7 ngày • Khoảng ngày • Chọn ngày
                    _buildDateFilterBar(context),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _filterChip(
                            label: 'Tất cả (${byDate.length})',
                            value: _NotificationFilter.all,
                          ),
                          const SizedBox(width: 8),
                          _filterChip(
                            label: 'Biến động ví ($walletCount)',
                            value: _NotificationFilter.wallet,
                          ),
                          const SizedBox(width: 8),
                          _filterChip(
                            label: 'Đơn hàng ($orderCount)',
                            value: _NotificationFilter.order,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_loading)
                      const Column(
                        children: [
                          CustomerSkeleton(height: 88),
                          SizedBox(height: 10),
                          CustomerSkeleton(height: 88),
                          SizedBox(height: 10),
                          CustomerSkeleton(height: 88),
                        ],
                      )
                    else if (_error != null)
                      CustomerPanel(
                        child: CustomerEmptyState(
                          icon: Icons.cloud_off_outlined,
                          title: 'Chưa tải được thông báo',
                          message: _error!,
                          actionLabel: 'Thử lại',
                          onAction: _load,
                        ),
                      )
                    else if (visible.isEmpty)
                      const CustomerPanel(
                        child: CustomerEmptyState(
                          icon: Icons.notifications_off_outlined,
                          title: 'Không có thông báo trong thời gian này',
                          message:
                              'Các giao dịch nạp tiền, rút tiền, cộng COD và trạng thái quan trọng của đơn hàng sẽ hiển thị tại đây.',
                        ),
                      )
                    else
                      ...visible.map(_buildCard),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateFilterBar(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    String rangeLabel() {
      if (_dateMode == _DateFilterMode.dateRange && _selectedRange != null) {
        return '${_shortDate(_selectedRange!.start)} - ${_shortDate(_selectedRange!.end)}';
      }
      return 'Khoảng ngày';
    }

    String dayLabel() {
      if (_dateMode == _DateFilterMode.singleDay && _selectedDay != null) {
        return _shortDate(_selectedDay!);
      }
      return 'Chọn ngày';
    }

    Widget segment({
      required String label,
      required IconData icon,
      required bool active,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            decoration: BoxDecoration(
              color: active
                  ? AppColors.primary.withValues(alpha: .14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: active
                  ? Border.all(color: AppColors.primary.withValues(alpha: .45))
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: active ? AppColors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: active ? AppColors.primary : colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .6)),
      ),
      child: Row(
        children: [
          segment(
            label: '7 ngày',
            icon: Icons.history_rounded,
            active: _dateMode == _DateFilterMode.last7Days,
            onTap: () => setState(() {
              if (_dateMode == _DateFilterMode.last7Days) {
                _dateMode = _DateFilterMode.all;
              } else {
                _dateMode = _DateFilterMode.last7Days;
                _selectedRange = null;
                _selectedDay = null;
              }
            }),
          ),
          const SizedBox(width: 4),
          segment(
            label: rangeLabel(),
            icon: Icons.date_range_rounded,
            active: _dateMode == _DateFilterMode.dateRange,
            onTap: _pickDateRange,
          ),
          const SizedBox(width: 4),
          segment(
            label: dayLabel(),
            icon: Icons.event_rounded,
            active: _dateMode == _DateFilterMode.singleDay,
            onTap: _pickSingleDay,
          ),
          if (_dateMode != _DateFilterMode.all) ...[
            const SizedBox(width: 2),
            IconButton(
              tooltip: 'Bỏ lọc ngày',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() {
                _dateMode = _DateFilterMode.all;
                _selectedRange = null;
                _selectedDay = null;
              }),
              icon: const Icon(Icons.close_rounded, size: 17),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required _NotificationFilter value,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == value,
      onSelected: (_) => setState(() => _filter = value),
    );
  }

  Widget _buildCard(_HighlightNotification item) {
    final theme = Theme.of(context);
    final isUnread = !_readIds.contains(item.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isUnread
            ? AppColors.primary.withValues(alpha: .05)
            : theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: isUnread
                ? AppColors.primary.withValues(alpha: .35)
                : theme.colorScheme.outlineVariant.withValues(alpha: .7),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _markAsRead(item.id),
          splashFactory: NoSplash.splashFactory,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(item.icon, color: item.color, size: 22),
                  ),
                  if (isUnread)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.surface,
                            width: 1.8,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: isUnread
                                  ? FontWeight.w900
                                  : FontWeight.w700,
                            ),
                          ),
                        ),
                        if (item.amountText != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            item.amountText!,
                            style: TextStyle(
                              color: item.color,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (item.badgeText != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: item.color.withValues(alpha: .10),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              item.badgeText!,
                              style: TextStyle(
                                color: item.color,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        const SizedBox(width: 6),
                        if (isUnread)
                          const Text(
                            '• Chưa đọc',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        const Spacer(),
                        Text(
                          _formatTime(item.timestamp),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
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
      ),
    ),
    );
  }

  static String _shortDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';

  static String _formatTime(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/'
      '${dt.month.toString().padLeft(2, '0')}/${dt.year} '
      '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}';
}
