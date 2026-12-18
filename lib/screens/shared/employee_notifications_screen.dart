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
      'TRU_PHI_LAY_HANG' || 'THANH_TOAN_DON_HANG' => _EmpNotificationItem(
        id: stableId,
        isCredit: false,
        title: 'Trừ ví đối soát phí vận chuyển',
        subtitle: detail.isEmpty
            ? 'Đối soát phí vận chuyển tiền mặt shipper đã thu từ người gửi.'
            : detail,
        timestamp: time,
        icon: Icons.remove_circle_outline_rounded,
        color: AppColors.error,
        amountText: '-$money',
        badgeText: 'Đối soát phí ship',
      ),
      _ => () {
        final isDebit =
            type.startsWith('TRU_') ||
            type.startsWith('TAM_GIU_') ||
            type.contains('RUT') ||
            amount < 0;
        return _EmpNotificationItem(
          id: stableId,
          isCredit: !isDebit,
          title: 'Biến động số dư ví',
          subtitle: detail.isEmpty ? 'Cập nhật số dư ví VinExpress.' : detail,
          timestamp: time,
          icon: Icons.account_balance_wallet_rounded,
          color: isDebit ? AppColors.error : AppColors.primary,
          amountText: '${isDebit ? '-' : '+'}$money',
          badgeText: 'Ví',
        );
      }(),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const jadePrimary = Color(0xFF00796B);
    const jadeDeep = Color(0xFF005B4F);
    const jadeBright = Color(0xFF00BFA5);
    const jadeTintSoft = Color(0xFFF2FAFA);
    const jadeBorder = Color(0xFFCBEAE5);
    const inkPrimary = Color(0xFF0F2421);
    const inkSecondary = Color(0xFF4A6360);

    final pageBg = isDark ? const Color(0xFF0A1413) : jadeTintSoft;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark
        ? const Color(0xFF1F3834)
        : jadeBorder.withValues(alpha: .8);
    final textPrimary = isDark ? const Color(0xFFF1FAF9) : inkPrimary;
    final textSecondary = isDark ? const Color(0xFF93B3AE) : inkSecondary;
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: pageBg,
      body: RefreshIndicator(
        color: jadePrimary,
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Jade Contextual Header
                      Container(
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [jadeDeep, jadePrimary, jadeDeep],
                          ),
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(28),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(28),
                          ),
                          child: Stack(
                            children: [
                              Positioned(
                                top: -40,
                                right: -40,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 160,
                                    height: 160,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: jadeBright.withValues(alpha: .15),
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  16,
                                  topPad + 14,
                                  16,
                                  58,
                                ),
                                child: Row(
                                  children: [
                                    Material(
                                      color: Colors.white.withValues(
                                        alpha: .15,
                                      ),
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        onTap: () =>
                                            Navigator.of(context).maybePop(),
                                        customBorder: const CircleBorder(),
                                        child: const SizedBox(
                                          width: 38,
                                          height: 38,
                                          child: Icon(
                                            Icons.arrow_back_rounded,
                                            size: 20,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Row(
                                        children: [
                                          const Flexible(
                                            child: Text(
                                              'Thông báo',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 20,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.25,
                                              ),
                                            ),
                                          ),
                                          if (unread > 0) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 9,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFB91C1C),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                '$unread mới',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (unread > 0) ...[
                                      const SizedBox(width: 8),
                                      Material(
                                        color: jadeDeep.withValues(alpha: .9),
                                        shape: StadiumBorder(
                                          side: BorderSide(
                                            color: Colors.white.withValues(
                                              alpha: .25,
                                            ),
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          onTap: _markAllAsRead,
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 7,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.done_all_rounded,
                                                  size: 16,
                                                  color: Colors.white,
                                                ),
                                                SizedBox(width: 5),
                                                Text(
                                                  'Đọc tất cả',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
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

                      // Floating Date & Category Filter Card
                      Padding(
                        padding: EdgeInsets.fromLTRB(16, topPad + 66, 16, 0),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: cardBorder),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.34 : 0.08,
                                ),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildDateFilterBar(
                                context,
                                isDark: isDark,
                                cardBorder: cardBorder,
                                textPrimary: textPrimary,
                              ),
                              const SizedBox(height: 12),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _filterChip(
                                      label: 'Tất cả (${byDate.length})',
                                      value: _EmpNotifFilter.all,
                                      isDark: isDark,
                                      cardBorder: cardBorder,
                                      textPrimary: textPrimary,
                                    ),
                                    const SizedBox(width: 8),
                                    _filterChip(
                                      label: 'Cộng tiền / Nạp ($creditCount)',
                                      value: _EmpNotifFilter.credit,
                                      isDark: isDark,
                                      cardBorder: cardBorder,
                                      textPrimary: textPrimary,
                                    ),
                                    const SizedBox(width: 8),
                                    _filterChip(
                                      label: 'Rút tiền / COD ($debitCount)',
                                      value: _EmpNotifFilter.debit,
                                      isDark: isDark,
                                      cardBorder: cardBorder,
                                      textPrimary: textPrimary,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Notifications List
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_loading)
                          Column(
                            children: List.generate(
                              3,
                              (index) => Container(
                                height: 92,
                                margin: EdgeInsets.only(
                                  bottom: index < 2 ? 10 : 0,
                                ),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: cardBorder),
                                ),
                              ),
                            ),
                          )
                        else if (_error != null)
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: cardBorder),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.cloud_off_outlined,
                                  size: 44,
                                  color: AppColors.error,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Chưa tải được thông báo',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                FilledButton(
                                  onPressed: _load,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: jadePrimary,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: const Text('Thử lại'),
                                ),
                              ],
                            ),
                          )
                        else if (visible.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(26),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: cardBorder),
                            ),
                            child: Column(
                              children: [
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: jadePrimary.withValues(alpha: .1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.notifications_off_outlined,
                                    size: 28,
                                    color: jadePrimary,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Không có thông báo trong thời gian này',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Các khoản cộng thu nhập, nạp tiền, rút tiền và đối soát COD sẽ hiện tại đây.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: textSecondary,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ...visible.map(
                            (item) => _buildCard(
                              item,
                              cardBg: cardBg,
                              cardBorder: cardBorder,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                              isDark: isDark,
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
      ),
    );
  }

  Widget _buildDateFilterBar(
    BuildContext context, {
    required bool isDark,
    required Color cardBorder,
    required Color textPrimary,
  }) {
    const jadePrimary = Color(0xFF00796B);
    final subtleBg = isDark ? const Color(0xFF172926) : const Color(0xFFF5F9F9);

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
        child: Material(
          color: active ? jadePrimary : Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 14.5,
                    color: active ? Colors.white : textPrimary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: active ? Colors.white : textPrimary,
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

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: subtleBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: cardBorder),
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
          const SizedBox(width: 3),
          segment(
            label: rangeLabel(),
            icon: Icons.date_range_rounded,
            active: _dateMode == _EmpDateFilterMode.dateRange,
            onTap: _pickDateRange,
          ),
          const SizedBox(width: 3),
          segment(
            label: dayLabel(),
            icon: Icons.calendar_today_outlined,
            active: _dateMode == _EmpDateFilterMode.singleDay,
            onTap: _pickSingleDay,
          ),
          if (_dateMode != _EmpDateFilterMode.all) ...[
            const SizedBox(width: 2),
            GestureDetector(
              onTap: () => setState(() {
                _dateMode = _EmpDateFilterMode.all;
                _selectedRange = null;
                _selectedDay = null;
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Icon(Icons.close_rounded, size: 16, color: textPrimary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required _EmpNotifFilter value,
    required bool isDark,
    required Color cardBorder,
    required Color textPrimary,
  }) {
    const jadePrimary = Color(0xFF00796B);
    final selected = _filter == value;
    final subtleBg = isDark ? const Color(0xFF172926) : const Color(0xFFF5F9F9);
    return Material(
      color: selected ? jadePrimary : subtleBg,
      shape: StadiumBorder(
        side: selected ? BorderSide.none : BorderSide(color: cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _filter = value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, size: 15, color: Colors.white),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCard(
    _EmpNotificationItem item, {
    required Color cardBg,
    required Color cardBorder,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    final isUnread = !_readIds.contains(item.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: cardBorder),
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
                        color: item.color.withValues(alpha: isDark ? .2 : .13),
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
                            color: const Color(0xFFEF4444),
                            shape: BoxShape.circle,
                            border: Border.all(color: cardBg, width: 2),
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
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: isUnread
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.amountText,
                            style: TextStyle(
                              color: item.color,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: textSecondary,
                          height: 1.38,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: item.color.withValues(
                                alpha: isDark ? .2 : .12,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              item.badgeText,
                              style: TextStyle(
                                color: item.color,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _formatTime(item.timestamp),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: textSecondary,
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
