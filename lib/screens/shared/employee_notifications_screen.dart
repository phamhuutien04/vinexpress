import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/supabase_config.dart';
import '../../core/constants/app_colors.dart';
import '../../services/wallet_service.dart';

enum _EmpNotifFilter { all, credit, debit }

enum _EmpDateFilterMode { all, last7Days, dateRange, singleDay }

class _EmpNotificationItem {
  const _EmpNotificationItem({
    required this.id,
    required this.isCredit,
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.icon,
    required this.color,
    required this.amountText,
    required this.badgeText,
  });

  final String id;
  final bool isCredit;
  final String title;
  final String subtitle;
  final DateTime timestamp;
  final IconData icon;
  final Color color;
  final String amountText;
  final String badgeText;
}

class EmployeeNotificationBellButton extends StatefulWidget {
  const EmployeeNotificationBellButton({super.key});

  @override
  State<EmployeeNotificationBellButton> createState() =>
      _EmployeeNotificationBellButtonState();
}

class _EmployeeNotificationBellButtonState
    extends State<EmployeeNotificationBellButton> {
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _refreshUnread();
  }

  Future<void> _refreshUnread() async {
    final count = await EmployeeNotificationsScreen.countUnread();
    if (mounted) setState(() => _unread = count);
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) => const EmployeeNotificationsScreen(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
    await _refreshUnread();
  }

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return IconButton(
      tooltip: 'Thông báo',
      onPressed: _openNotifications,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_none_rounded),
          if (_unread > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AppColors.error,
                  shape: BoxShape.circle,
                  border: Border.all(color: surface, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class EmployeeNotificationsScreen extends StatefulWidget {
  const EmployeeNotificationsScreen({super.key});

  static String get _prefKey {
    final uid = SupabaseConfig.client.auth.currentUser?.id ?? 'default';
    return 'vinexpress_emp_read_notifications_v1_$uid';
  }

  static Future<Set<String>> loadReadIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_prefKey) ?? const <String>[]).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Future<void> saveReadIds(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = ids.length > 500
          ? ids.skip(ids.length - 500).toList()
          : ids.toList();
      await prefs.setStringList(_prefKey, trimmed);
    } catch (_) {}
  }

  static Future<List<_EmpNotificationItem>> _fetchAll() async {
    final transactions = await WalletService().getTransactions().catchError(
      (_) => <Map<String, dynamic>>[],
    );
    return transactions.map(_fromTransaction).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  static Future<int> countUnread() async {
    try {
      final values = await Future.wait([_fetchAll(), loadReadIds()]);
      final all = values[0] as List<_EmpNotificationItem>;
      final readIds = values[1] as Set<String>;
      return all.where((item) => !readIds.contains(item.id)).length;
    } catch (_) {
      return 0;
    }
  }

  static _EmpNotificationItem _fromTransaction(Map<String, dynamic> tx) {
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
        'emp_tx_${tx['id'] ?? '${type}_${amount}_${time.millisecondsSinceEpoch}'}';

    return switch (type) {
      'THU_NHAP_GIAO_HANG' => _EmpNotificationItem(
        id: stableId,
        isCredit: true,
        title: 'Cộng tiền thu nhập vào ví',
        subtitle: detail.isEmpty
            ? 'Thu nhập hoàn thành đơn/chuyến đã được cộng vào ví.'
            : detail,
        timestamp: time,
        icon: Icons.trending_up_rounded,
        color: const Color(0xFF059669),
        amountText: '+$money',
        badgeText: 'Thu nhập',
      ),
      'NAP_TIEN' => _EmpNotificationItem(
        id: stableId,
        isCredit: true,
        title: 'Nạp tiền vào ví thành công',
        subtitle: detail.isEmpty ? 'Số dư ví đã được cộng thêm.' : detail,
        timestamp: time,
        icon: Icons.add_card_rounded,
        color: const Color(0xFF00A896),
        amountText: '+$money',
        badgeText: 'Nạp tiền',
      ),
      'HOAN_COD' || 'HOAN_RUT' || 'NHAN_COD' => _EmpNotificationItem(
        id: stableId,
        isCredit: true,
        title: switch (type) {
          'HOAN_RUT' => 'Hoàn tiền yêu cầu rút bị từ chối',
          'HOAN_COD' => 'Hoàn tiền COD về ví',
          _ => 'Cộng tiền COD vào ví',
        },
        subtitle: detail.isEmpty
            ? 'Khoản tiền đã được cộng lại vào ví VinExpress.'
            : detail,
        timestamp: time,
        icon: Icons.replay_circle_filled_rounded,
        color: const Color(0xFF0284C7),
        amountText: '+$money',
        badgeText: 'Hoàn / Cộng',
      ),
      'RUT_TIEN' => _EmpNotificationItem(
        id: stableId,
        isCredit: false,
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
      'YEU_CAU_RUT' => _EmpNotificationItem(
        id: stableId,
        isCredit: false,
        title: 'Đã gửi yêu cầu rút tiền',
        subtitle: detail.isEmpty
            ? 'Yêu cầu rút tiền đang chờ quản trị viên duyệt.'
            : detail,
        timestamp: time,
        icon: Icons.hourglass_top_rounded,
        color: const Color(0xFFF59E0B),
        amountText: '-$money',
        badgeText: 'Chờ duyệt rút',
      ),
      'TRU_COD' || 'TAM_GIU_COD' => _EmpNotificationItem(
        id: stableId,
        isCredit: false,
        title: type == 'TAM_GIU_COD' ? 'Tạm giữ tiền thu hộ COD' : 'Khấu trừ COD',
        subtitle: detail.isEmpty
            ? 'Hệ thống đối soát tiền thu hộ COD từ đơn hàng.'
            : detail,
        timestamp: time,
        icon: Icons.receipt_long_rounded,
        color: AppColors.error,
        amountText: '-$money',
        badgeText: 'Đối soát COD',
      ),
      _ => _EmpNotificationItem(
        id: stableId,
        isCredit: amount >= 0,
        title: 'Biến động số dư ví',
        subtitle: detail.isEmpty ? 'Cập nhật số dư ví VinExpress.' : detail,
        timestamp: time,
        icon: Icons.account_balance_wallet_rounded,
        color: AppColors.primary,
        amountText: '${amount >= 0 ? '+' : ''}$money',
        badgeText: 'Ví',
      ),
    };
  }

  static String _money(int value) {
    final formatted = value.abs().toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
    return '$formattedđ';
  }

  @override
  State<EmployeeNotificationsScreen> createState() =>
      _EmployeeNotificationsScreenState();
}

class _EmployeeNotificationsScreenState
    extends State<EmployeeNotificationsScreen> {
  bool _loading = true;
  String? _error;
  _EmpNotifFilter _filter = _EmpNotifFilter.all;
  _EmpDateFilterMode _dateMode = _EmpDateFilterMode.all;
  DateTimeRange? _selectedRange;
  DateTime? _selectedDay;
  List<_EmpNotificationItem> _items = const [];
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
        EmployeeNotificationsScreen._fetchAll(),
        EmployeeNotificationsScreen.loadReadIds(),
      ]);
      if (!mounted) return;
      setState(() {
        _items = values[0] as List<_EmpNotificationItem>;
        _readIds = values[1] as Set<String>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Không thể tải thông báo. Kéo xuống để thử lại.';
        _loading = false;
      });
    }
  }

  Future<void> _markAsRead(String id) async {
    if (_readIds.contains(id)) return;
    final next = <String>{..._readIds, id};
    setState(() => _readIds = next);
    await EmployeeNotificationsScreen.saveReadIds(next);
  }

  Future<void> _markAllAsRead() async {
    if (_items.isEmpty) return;
    final next = <String>{..._readIds, ..._items.map((e) => e.id)};
    setState(() => _readIds = next);
    await EmployeeNotificationsScreen.saveReadIds(next);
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
      _dateMode = _EmpDateFilterMode.dateRange;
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
      _dateMode = _EmpDateFilterMode.singleDay;
    });
  }

  bool _matchesDate(DateTime dt) {
    final day = DateTime(dt.year, dt.month, dt.day);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_dateMode) {
      _EmpDateFilterMode.all => true,
      _EmpDateFilterMode.last7Days => !day.isBefore(
        today.subtract(const Duration(days: 6)),
      ),
      _EmpDateFilterMode.dateRange =>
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
      _EmpDateFilterMode.singleDay =>
        _selectedDay == null ||
            (day.year == _selectedDay!.year &&
                day.month == _selectedDay!.month &&
                day.day == _selectedDay!.day),
    };
  }

  List<_EmpNotificationItem> get _dateFilteredItems =>
      _items.where((e) => _matchesDate(e.timestamp)).toList();

  List<_EmpNotificationItem> get _filteredItems {
    final byDate = _dateFilteredItems;
    return switch (_filter) {
      _EmpNotifFilter.all => byDate,
      _EmpNotifFilter.credit => byDate.where((e) => e.isCredit).toList(),
      _EmpNotifFilter.debit => byDate.where((e) => !e.isCredit).toList(),
    };
  }

  int get _unreadCount =>
      _items.where((item) => !_readIds.contains(item.id)).length;

  @override
  Widget build(BuildContext context) {
    final byDate = _dateFilteredItems;
    final creditCount = byDate.where((e) => e.isCredit).length;
    final debitCount = byDate.where((e) => !e.isCredit).length;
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
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _buildDateFilterBar(context),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('Tất cả (${byDate.length})'),
                    selected: _filter == _EmpNotifFilter.all,
                    onSelected: (_) =>
                        setState(() => _filter = _EmpNotifFilter.all),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text('Cộng tiền / Nạp ($creditCount)'),
                    selected: _filter == _EmpNotifFilter.credit,
                    onSelected: (_) =>
                        setState(() => _filter = _EmpNotifFilter.credit),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text('Rút tiền / COD ($debitCount)'),
                    selected: _filter == _EmpNotifFilter.debit,
                    onSelected: (_) =>
                        setState(() => _filter = _EmpNotifFilter.debit),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    const Icon(
                      Icons.cloud_off_outlined,
                      size: 44,
                      color: AppColors.error,
                    ),
                    const SizedBox(height: 10),
                    Text(_error!, textAlign: TextAlign.center),
                  ],
                ),
              )
            else if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_off_outlined,
                      size: 46,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Chưa có thông báo trong thời gian này',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Các khoản cộng thu nhập, nạp tiền, rút tiền và đối soát COD sẽ hiện tại đây.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              )
            else
              ...visible.map(_buildCard),
          ],
        ),
      ),
    );
  }

  Widget _buildDateFilterBar(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    String rangeLabel() {
      if (_dateMode == _EmpDateFilterMode.dateRange && _selectedRange != null) {
        return '${_shortDate(_selectedRange!.start)} - ${_shortDate(_selectedRange!.end)}';
      }
      return 'Khoảng ngày';
    }

    String dayLabel() {
      if (_dateMode == _EmpDateFilterMode.singleDay && _selectedDay != null) {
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
            active: _dateMode == _EmpDateFilterMode.last7Days,
            onTap: () => setState(() {
              if (_dateMode == _EmpDateFilterMode.last7Days) {
                _dateMode = _EmpDateFilterMode.all;
              } else {
                _dateMode = _EmpDateFilterMode.last7Days;
                _selectedRange = null;
                _selectedDay = null;
              }
            }),
          ),
          const SizedBox(width: 4),
          segment(
            label: rangeLabel(),
            icon: Icons.date_range_rounded,
            active: _dateMode == _EmpDateFilterMode.dateRange,
            onTap: _pickDateRange,
          ),
          const SizedBox(width: 4),
          segment(
            label: dayLabel(),
            icon: Icons.event_rounded,
            active: _dateMode == _EmpDateFilterMode.singleDay,
            onTap: _pickSingleDay,
          ),
          if (_dateMode != _EmpDateFilterMode.all) ...[
            const SizedBox(width: 2),
            IconButton(
              tooltip: 'Bỏ lọc ngày',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() {
                _dateMode = _EmpDateFilterMode.all;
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

  Widget _buildCard(_EmpNotificationItem item) {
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
                        const SizedBox(width: 8),
                        Text(
                          item.amountText,
                          style: TextStyle(
                            color: item.color,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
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
                            item.badgeText,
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
