import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/order_service.dart';
import '../../widgets/evidence_image_dialog.dart';
import 'create_order_screen.dart';
import 'invoice_preview_screen.dart';
import 'order_tracking_screen.dart';
import 'widgets/customer_design.dart';

class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({
    super.key,
    this.title = 'Lịch sử đơn hàng',
    this.statuses,
  });

  final String title;
  final Set<String>? statuses;

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  final _service = OrderService();
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _orders = [];
  Set<String>? _statusFilter;
  DateTimeRange? _dateRange;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _statusFilter = widget.statuses;
    _searchController.addListener(_applyFilters);
    final cached = OrderService.cachedCustomerOrders;
    if (cached != null) {
      _orders = cached;
      _loading = false;
    }
    _load(silent: cached != null);
  }

  @override
  void didUpdateWidget(covariant OrderHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.statuses != oldWidget.statuses ||
        widget.title != oldWidget.title) {
      setState(() => _statusFilter = widget.statuses);
    }
    // Đồng bộ ngầm khi quay lại tab nếu cache vừa bị xóa sau khi tạo/hủy đơn.
    if (OrderService.cachedCustomerOrders == null && !_loading) {
      _load(silent: _orders.isNotEmpty);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _applyFilters() => setState(() {});

  List<Map<String, dynamic>> get _filteredOrders {
    final query = _searchController.text.trim().toLowerCase();
    return _orders.where((order) {
      final statusMatches =
          _statusFilter == null ||
          _statusFilter!.contains('${order['trang_thai']}');
      final createdAt = DateTime.tryParse('${order['ngay_tao']}')?.toLocal();
      final dateMatches =
          _dateRange == null ||
          (createdAt != null &&
              !createdAt.isBefore(_dateRange!.start) &&
              createdAt.isBefore(_dateRange!.end.add(const Duration(days: 1))));
      final searchable = [
        order['ma_van_don'],
        order['nguoi_gui_dia_chi'],
        order['nguoi_nhan_dia_chi'],
        order['nguoi_nhan_ten'],
        order['nguoi_nhan_sdt'],
      ].join(' ').toLowerCase();
      return statusMatches &&
          dateMatches &&
          (query.isEmpty || searchable.contains(query));
    }).toList();
  }

  Future<void> _load({bool forceRefresh = false, bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final orders = await _service.getCustomerOrders(
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _orders = orders;
          _error = null;
        });
      }
    } on OrderServiceException catch (error) {
      if (mounted && !silent) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTintSoft = Color(0xFFF2FAFA);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _inkPrimary = Color(0xFF0F2421);
  static const _inkSecondary = Color(0xFF4A6360);

  @override
  Widget build(BuildContext context) {
    final filteredOrders = _filteredOrders;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0A1413) : _jadeTintSoft;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark
        ? const Color(0xFF1F3834)
        : _jadeBorder.withValues(alpha: .8);
    final inkPrimary = isDark ? const Color(0xFFF1FAF9) : _inkPrimary;
    final inkSecondary = isDark ? const Color(0xFF93B3AE) : _inkSecondary;
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: pageBg,
      body: RefreshIndicator(
        color: _jadePrimary,
        onRefresh: () => _load(forceRefresh: true),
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
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Jade Header
                      Container(
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [_jadeDeep, _jadePrimary, _jadeDeep],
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
                                      color: _jadeBright.withValues(alpha: .15),
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  16,
                                  topPad + 16,
                                  16,
                                  60,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            widget.title,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 22,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.3,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'Quản lý và theo dõi toàn bộ vận đơn của bạn',
                                            style: TextStyle(
                                              color: Colors.white.withValues(
                                                alpha: .9,
                                              ),
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    FilledButton.icon(
                                      onPressed: () async {
                                        await Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                const CreateOrderScreen(),
                                          ),
                                        );
                                        if (mounted) _load();
                                      },
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor: _jadePrimary,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 9,
                                        ),
                                        minimumSize: const Size(0, 38),
                                        shape: const StadiumBorder(),
                                        elevation: 1,
                                      ),
                                      icon: const Icon(
                                        Icons.add_rounded,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'Tạo đơn',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Floating Search & Filter Card
                      Padding(
                        padding: EdgeInsets.fromLTRB(16, topPad + 86, 16, 0),
                        child: _OrderFilters(
                          searchController: _searchController,
                          selectedStatuses: _statusFilter,
                          dateRange: _dateRange,
                          onStatusesChanged: (value) {
                            setState(() => _statusFilter = value);
                          },
                          onPickDate: _pickDateRange,
                          onClearDate: () => setState(() => _dateRange = null),
                          resultCount: filteredOrders.length,
                          cardBg: cardBg,
                          cardBorder: cardBorder,
                          inkPrimary: inkPrimary,
                          inkSecondary: inkSecondary,
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Orders List
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_loading)
                          const Column(
                            children: [
                              CustomerSkeleton(height: 188),
                              SizedBox(height: 12),
                              CustomerSkeleton(height: 188),
                              SizedBox(height: 12),
                              CustomerSkeleton(height: 188),
                            ],
                          )
                        else if (_error != null)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: cardBorder),
                            ),
                            child: CustomerEmptyState(
                              icon: Icons.cloud_off_outlined,
                              title: 'Chưa tải được đơn hàng',
                              message: _error!,
                              actionLabel: 'Thử lại',
                              onAction: _load,
                            ),
                          )
                        else if (filteredOrders.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: cardBorder),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.inbox_outlined,
                                  size: 32,
                                  color: inkSecondary,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Không có đơn hàng nào phù hợp với bộ lọc hiện tại.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ...filteredOrders.map(
                            (order) => _OrderHistoryCard(
                              order: order,
                              onRated: _load,
                              onCancelled: _load,
                              cardBg: cardBg,
                              cardBorder: cardBorder,
                              inkPrimary: inkPrimary,
                              inkSecondary: inkSecondary,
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

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _dateRange,
      helpText: 'Chọn khoảng ngày tạo đơn',
      saveText: 'Lọc',
    );
    if (picked != null && mounted) setState(() => _dateRange = picked);
  }
}

class _OrderFilters extends StatelessWidget {
  const _OrderFilters({
    required this.searchController,
    required this.selectedStatuses,
    required this.dateRange,
    required this.onStatusesChanged,
    required this.onPickDate,
    required this.onClearDate,
    required this.resultCount,
    required this.cardBg,
    required this.cardBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.isDark,
  });

  final TextEditingController searchController;
  final Set<String>? selectedStatuses;
  final DateTimeRange? dateRange;
  final ValueChanged<Set<String>?> onStatusesChanged;
  final VoidCallback onPickDate;
  final VoidCallback onClearDate;
  final int resultCount;
  final Color cardBg;
  final Color cardBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final bool isDark;

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTintSoft = Color(0xFFF2FAFA);
  static const _surfaceSubtle = Color(0xFFF5F9F9);

  static const _delivering = {
    'DA_LAY_HANG',
    'DANG_VAN_CHUYEN',
    'DEN_KHO_TRUNG_CHUYEN',
    'DEN_KHO_DICH',
    'GIAO_CHO_SHIPPER',
    'DANG_GIAO_HANG',
  };

  static const _failed = {
    'GIAO_HANG_THAT_BAI',
    'GIAO_THAT_BAI',
    'HOAN_HANG',
    'DANG_HOAN_HANG',
    'DA_HOAN_HANG',
  };

  @override
  Widget build(BuildContext context) {
    final subtleBg = isDark ? const Color(0xFF172926) : _surfaceSubtle;
    final dateBg = isDark
        ? _jadePrimary.withValues(alpha: .18)
        : _jadeTintSoft;
    final dateText = isDark ? _jadeBright : _jadePrimary;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Pill Search Input
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            decoration: BoxDecoration(
              color: subtleBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: cardBorder),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: _jadePrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: searchController,
                    style: TextStyle(fontSize: 14, color: inkPrimary),
                    decoration: InputDecoration(
                      hintText: 'Tìm mã vận đơn, người nhận, địa chỉ...',
                      hintStyle: TextStyle(fontSize: 13.5, color: inkSecondary),
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: 9),
                    ),
                  ),
                ),
                if (searchController.text.isNotEmpty)
                  GestureDetector(
                    onTap: searchController.clear,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: inkSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('Tất cả', null, subtleBg),
                _chip('Chờ lấy', const {'CHO_LAY_HANG'}, subtleBg),
                _chip('Đang giao', _delivering, subtleBg),
                _chip('Đã giao', const {'DA_GIAO_HANG'}, subtleBg),
                _chip('Thất bại', _failed, subtleBg),
                _chip('Đã hủy', const {'DA_HUY'}, subtleBg),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Date Picker Row & Count
          Row(
            children: [
              Expanded(
                child: Material(
                  color: dateBg,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: _jadePrimary.withValues(alpha: 0.35),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onPickDate,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                            color: dateText,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              dateRange == null
                                  ? 'Chọn khoảng ngày'
                                  : '${_date(dateRange!.start)} - ${_date(dateRange!.end)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: dateText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (dateRange != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Bỏ lọc ngày',
                  visualDensity: VisualDensity.compact,
                  onPressed: onClearDate,
                  icon: Icon(Icons.close_rounded, size: 18, color: inkSecondary),
                ),
              ],
              const SizedBox(width: 10),
              Text(
                resultCount == 0 ? '0 đơn hàng' : '$resultCount đơn hàng',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: inkSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Set<String>? statuses, Color subtleBg) {
    final selected = _sameStatuses(selectedStatuses, statuses);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? _jadePrimary : subtleBg,
        shape: StadiumBorder(
          side: selected ? BorderSide.none : BorderSide(color: cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onStatusesChanged(statuses),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  const Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : inkPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static bool _sameStatuses(Set<String>? first, Set<String>? second) {
    if (first == null || second == null) return first == null && second == null;
    return first.length == second.length && first.containsAll(second);
  }

  static String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/${value.year}';
}

class _OrderHistoryCard extends StatelessWidget {
  const _OrderHistoryCard({
    required this.order,
    required this.onRated,
    required this.onCancelled,
    required this.cardBg,
    required this.cardBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.isDark,
  });

  final Map<String, dynamic> order;
  final Future<void> Function() onRated;
  final Future<void> Function() onCancelled;
  final Color cardBg;
  final Color cardBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final bool isDark;

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeBright = Color(0xFF00BFA5);

  @override
  Widget build(BuildContext context) {
    final status = '${order['trang_thai']}';
    final statusInfo = _status(order);
    final createdAt = DateTime.tryParse('${order['ngay_tao']}')?.toLocal();
    final canTrack = const {
      'CHO_LAY_HANG',
      'DA_LAY_HANG',
      'DANG_VAN_CHUYEN',
      'DEN_KHO_TRUNG_CHUYEN',
      'DEN_KHO_DICH',
      'GIAO_CHO_SHIPPER',
      'DANG_GIAO_HANG',
      'GIAO_HANG_THAT_BAI',
    }.contains(status);
    final rating = (order['diem_danh_gia'] as num?)?.toInt();
    final canCancel =
        status == 'CHO_LAY_HANG' && order['nhan_vien_giao_id'] == null;
    final canPrintInvoice =
        (order['phuong_tien'] == 'XE_TAI' ||
            (order['phuong_tien'] == null &&
                ((order['khoang_cach_km'] as num?)?.toDouble() ?? 0) > 30)) &&
        status != 'DA_HUY';

    final subtleBg = isDark ? const Color(0xFF172926) : const Color(0xFFF5F9F9);
    final jadeText = isDark ? _jadeBright : _jadePrimary;
    final badgeStyle = _badgeColors(status, statusInfo.color, isDark);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row: Code + Time + Status pill with dot
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${order['ma_van_don']}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: inkPrimary,
                        ),
                      ),
                      if (createdAt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          _date(createdAt),
                          style: TextStyle(fontSize: 12.5, color: inkSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeStyle.bg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: badgeStyle.fg,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        statusInfo.label,
                        style: TextStyle(
                          color: badgeStyle.fg,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Route Timeline Box
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: subtleBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.radio_button_checked_rounded,
                          size: 17,
                          color: _jadePrimary,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          '${order['nguoi_gui_dia_chi'] ?? ''}',
                          style: TextStyle(
                            fontSize: 13,
                            color: inkPrimary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.location_on_rounded,
                          size: 17,
                          color: Color(0xFF991B1B),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          '${order['nguoi_nhan_dia_chi'] ?? ''}',
                          style: TextStyle(
                            fontSize: 13,
                            color: inkPrimary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Distance + Price Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${_distance(order['khoang_cach_km'])} km',
                  style: TextStyle(fontSize: 13, color: inkSecondary),
                ),
                Text(
                  _money(order['phi_van_chuyen']),
                  style: TextStyle(
                    fontSize: 15.5,
                    color: jadeText,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),

            // Failure / Return Alert Banner
            if (status == 'GIAO_HANG_THAT_BAI' || status == 'HOAN_HANG') ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.error.withValues(alpha: .16)
                      : const Color(0xFFFEE2E2).withValues(alpha: .65),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? AppColors.error.withValues(alpha: .35)
                        : const Color(0xFFFECACA),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: isDark
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFF991B1B),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        status == 'GIAO_HANG_THAT_BAI'
                            ? 'Shipper báo giao không thành công và đang hoàn kiện về người gửi. Bấm "Xem chi tiết" để xem lý do & ảnh minh chứng.'
                            : 'Đơn hàng đã được hoàn trả lại cho người gửi. Bấm "Xem chi tiết" để xem nhật ký xử lý.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.38,
                          color: isDark
                              ? const Color(0xFFFECACA)
                              : const Color(0xFF991B1B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (canTrack) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OrderTrackingScreen(
                        orderId: (order['id'] as num).toInt(),
                      ),
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _jadePrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    status == 'GIAO_HANG_THAT_BAI'
                        ? 'Theo dõi hoàn hàng'
                        : 'Theo dõi đơn hàng',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _showOrderDetailSheet(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: jadeText,
                  side: BorderSide(color: _jadePrimary.withValues(alpha: .42)),
                  minimumSize: const Size(0, 44),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text(
                  'Xem chi tiết đơn hàng',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            if (canPrintInvoice) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => InvoicePreviewScreen(order: order),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: jadeText,
                    side: BorderSide(
                      color: _jadePrimary.withValues(alpha: .42),
                    ),
                    minimumSize: const Size(0, 44),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: const Text(
                    'Xem / In phiếu gửi hàng',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
            if (canCancel) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _confirmCancel(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: BorderSide(
                      color: AppColors.error.withValues(alpha: .45),
                    ),
                    minimumSize: const Size(0, 44),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.cancel_outlined, size: 18),
                  label: const Text(
                    'Hủy đơn hàng',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
            if (status == 'DA_HUY') ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${order['ghi_chu'] ?? 'Không tìm thấy shipper. Vui lòng đặt lại đơn.'}',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CreateOrderScreen(),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: jadeText,
                    side: BorderSide(
                      color: _jadePrimary.withValues(alpha: .42),
                    ),
                    minimumSize: const Size(0, 44),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: const Text(
                    'Đặt lại đơn này',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
            if (status == 'DA_GIAO_HANG') ...[
              const SizedBox(height: 10),
              if (rating == null)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _showRatingDialog(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: jadeText,
                      side: BorderSide(
                        color: _jadePrimary.withValues(alpha: .42),
                      ),
                      minimumSize: const Size(0, 44),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.star_outline_rounded, size: 18),
                    label: Text(
                      'Đánh giá ${order['nhan_vien_giao_ten'] ?? 'nhân viên giao hàng'}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ...List.generate(
                            5,
                            (index) => Icon(
                              index < rating ? Icons.star : Icons.star_border,
                              color: Colors.amber,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Đã đánh giá',
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if ('${order['binh_luan_danh_gia'] ?? ''}'.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('${order['binh_luan_danh_gia']}'),
                      ],
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  ({Color bg, Color fg}) _badgeColors(
    String status,
    Color fallback,
    bool isDark,
  ) {
    switch (status) {
      case 'CHO_LAY_HANG':
        return (
          bg: isDark ? const Color(0xFF3B2E12) : const Color(0xFFFEF3C7),
          fg: isDark ? const Color(0xFFFBBF24) : const Color(0xFF92400E),
        );
      case 'DA_GIAO_HANG':
        return (
          bg: isDark ? const Color(0xFF103322) : const Color(0xFFDCFCE7),
          fg: isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534),
        );
      case 'GIAO_HANG_THAT_BAI':
      case 'GIAO_THAT_BAI':
      case 'DA_HUY':
        return (
          bg: isDark
              ? AppColors.error.withValues(alpha: .22)
              : const Color(0xFFFEE2E2),
          fg: isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B),
        );
      default:
        return (
          bg: fallback.withValues(alpha: isDark ? .22 : .14),
          fg: fallback,
        );
    }
  }

  Future<void> _confirmCancel(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hủy đơn hàng?'),
        content: const Text(
          'Bạn chỉ có thể hủy khi chưa có shipper nhận đơn. Bạn có chắc muốn hủy không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Không'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Hủy đơn'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await OrderService().cancelCustomerOrder(
        orderId: (order['id'] as num).toInt(),
        reason: 'Khách hàng chủ động hủy trước khi shipper nhận',
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(AppSnackBar(content: Text('Đã hủy đơn hàng')));
      await onCancelled();
    } on OrderServiceException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          content: Text(error.message),
          backgroundColor: AppColors.error,
        ),
      );
      await onCancelled();
    }
  }

  Future<void> _showRatingDialog(BuildContext context) async {
    final comment = TextEditingController();
    var stars = 5;
    var saving = false;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Đánh giá nhân viên giao hàng'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${order['nhan_vien_giao_ten'] ?? 'Nhân viên giao hàng'}'),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    5,
                    (index) => IconButton(
                      onPressed: saving
                          ? null
                          : () => setDialogState(() => stars = index + 1),
                      iconSize: 34,
                      icon: Icon(
                        index < stars ? Icons.star : Icons.star_border,
                        color: Colors.amber,
                      ),
                    ),
                  ),
                ),
                TextField(
                  controller: comment,
                  enabled: !saving,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Nhận xét (không bắt buộc)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      try {
                        await OrderService().rateDeliveredOrder(
                          orderId: (order['id'] as num).toInt(),
                          stars: stars,
                          comment: comment.text,
                        );
                        if (context.mounted) Navigator.pop(context, true);
                      } on OrderServiceException catch (error) {
                        setDialogState(() => saving = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            AppSnackBar(
                              content: Text(error.message),
                              backgroundColor: AppColors.error,
                            ),
                          );
                        }
                      }
                    },
              child: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Gửi đánh giá'),
            ),
          ],
        ),
      ),
    );
    comment.dispose();
    if (saved == true) await onRated();
  }

  static String _money(dynamic value) {
    final number = (value as num?)?.round() ?? 0;
    return '${number.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]}.')}đ';
  }

  static String _distance(dynamic value) {
    final distance = (value as num?)?.toDouble() ?? 0;
    return distance.toStringAsFixed(2).replaceFirst('.', ',');
  }

  static String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/${value.year} '
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  static _StatusInfo _status(Map<String, dynamic> order) {
    final status = '${order['trang_thai']}';
    switch (status) {
      case 'CHO_LAY_HANG':
        return const _StatusInfo('Chờ lấy hàng', Colors.orange);
      case 'DA_LAY_HANG':
        final distance = (order['khoang_cach_km'] as num?)?.toDouble();
        final isDirectDelivery =
            order['phuong_tien'] == 'XE_MAY' ||
            (order['phuong_tien'] == null && distance != null && distance <= 30);
        if (isDirectDelivery) {
          return const _StatusInfo('Đang giao', Colors.blue);
        }
        return const _StatusInfo('Đang chuyển về kho', Colors.blue);
      case 'DANG_VAN_CHUYEN':
        return const _StatusInfo('Đang vận chuyển', Colors.blue);
      case 'DEN_KHO_TRUNG_CHUYEN':
        return const _StatusInfo('Đã đến kho trung chuyển', AppColors.primary);
      case 'DEN_KHO_DICH':
        return const _StatusInfo('Đã đến kho đích', AppColors.primary);
      case 'GIAO_CHO_SHIPPER':
        return const _StatusInfo('Chờ giao hàng', Colors.blue);
      case 'DANG_GIAO_HANG':
        return const _StatusInfo('Đang giao hàng', Colors.blue);
      case 'DA_GIAO_HANG':
        return const _StatusInfo('Đã giao', AppColors.success);
      case 'GIAO_HANG_THAT_BAI':
        return const _StatusInfo('Giao hàng thất bại', AppColors.error);
      case 'HOAN_HANG':
        return const _StatusInfo('Đã hoàn hàng', Colors.deepOrange);
      case 'DA_HUY':
        return const _StatusInfo('Đã hủy', AppColors.error);
      default:
        return _StatusInfo(status.replaceAll('_', ' '), Colors.grey);
    }
  }

  void _showOrderDetailSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CustomerOrderDetailSheet(
        order: order,
        statusInfo: _status(order),
      ),
    );
  }
}

class _CustomerOrderDetailSheet extends StatefulWidget {
  const _CustomerOrderDetailSheet({
    required this.order,
    required this.statusInfo,
  });

  final Map<String, dynamic> order;
  final _StatusInfo statusInfo;

  @override
  State<_CustomerOrderDetailSheet> createState() =>
      _CustomerOrderDetailSheetState();
}

class _CustomerOrderDetailSheetState extends State<_CustomerOrderDetailSheet> {
  bool _loadingHistory = true;
  List<Map<String, dynamic>> _history = const [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final orderId = (widget.order['id'] as num?)?.toInt();
    if (orderId == null) {
      if (mounted) setState(() => _loadingHistory = false);
      return;
    }
    try {
      final data = await OrderService().getCustomerOrderTracking(orderId);
      final raw = (data['lich_su'] as List?) ?? const [];
      if (!mounted) return;
      setState(() {
        _history = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loadingHistory = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final status = '${order['trang_thai'] ?? ''}';
    final createdAt = DateTime.tryParse('${order['ngay_tao'] ?? ''}')?.toLocal();
    final failureEntry = _history.cast<Map<String, dynamic>?>().firstWhere(
      (item) =>
          item != null &&
          (item['trang_thai_moi'] == 'GIAO_HANG_THAT_BAI' ||
              item['trang_thai'] == 'GIAO_HANG_THAT_BAI' ||
              '${item['hanh_dong'] ?? ''}'.toLowerCase().contains('thất bại')),
      orElse: () => null,
    );
    final returnEntry = _history.cast<Map<String, dynamic>?>().firstWhere(
      (item) =>
          item != null &&
          (item['trang_thai_moi'] == 'HOAN_HANG' ||
              item['trang_thai'] == 'HOAN_HANG'),
      orElse: () => null,
    );
    final evidenceUrl =
        '${failureEntry?['minh_chung'] ?? returnEntry?['minh_chung'] ?? ''}'
            .trim();
    final hasEvidenceImage =
        evidenceUrl.startsWith('http://') || evidenceUrl.startsWith('https://');
    final failureNote =
        '${failureEntry?['ghi_chu'] ?? failureEntry?['hanh_dong'] ?? ''}'.trim();

    return DraggableScrollableSheet(
      initialChildSize: .84,
      minChildSize: .55,
      maxChildSize: .96,
      expand: false,
      builder: (context, controller) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${order['ma_van_don'] ?? ''}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (createdAt != null)
                        Text(
                          'Tạo lúc ${_OrderHistoryCard._date(createdAt)}',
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
                    color: widget.statusInfo.color.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    widget.statusInfo.label,
                    style: TextStyle(
                      color: widget.statusInfo.color,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            if (status == 'GIAO_HANG_THAT_BAI' || status == 'HOAN_HANG') ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: .28),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.error,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            status == 'GIAO_HANG_THAT_BAI'
                                ? 'Chi tiết giao hàng thất bại'
                                : 'Chi tiết hoàn trả đơn hàng',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      failureNote.isNotEmpty
                          ? failureNote
                          : (_loadingHistory
                                ? 'Đang tải lý do từ nhật ký giao hàng...'
                                : 'Shipper đã báo giao không thành công cho người nhận.'),
                      style: const TextStyle(height: 1.4),
                    ),
                    if (hasEvidenceImage) ...[
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: () => showEvidenceImageDialog(
                          context,
                          imageUrl: evidenceUrl,
                          title: 'Ảnh minh chứng • ${order['ma_van_don'] ?? ''}',
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            evidenceUrl,
                            height: 190,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () => showEvidenceImageDialog(
                            context,
                            imageUrl: evidenceUrl,
                            title:
                                'Ảnh minh chứng • ${order['ma_van_don'] ?? ''}',
                          ),
                          icon: const Icon(Icons.zoom_in_rounded, size: 18),
                          label: const Text('Phóng to ảnh minh chứng'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            _sectionCard(
              context,
              title: 'Người gửi',
              icon: Icons.outbox_outlined,
              rows: [
                ('Họ tên', '${order['nguoi_gui_ten'] ?? '---'}'),
                ('Số điện thoại', '${order['nguoi_gui_sdt'] ?? '---'}'),
                ('Địa chỉ', '${order['nguoi_gui_dia_chi'] ?? '---'}'),
              ],
            ),
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title: 'Người nhận',
              icon: Icons.move_to_inbox_outlined,
              rows: [
                ('Họ tên', '${order['nguoi_nhan_ten'] ?? '---'}'),
                ('Số điện thoại', '${order['nguoi_nhan_sdt'] ?? '---'}'),
                ('Địa chỉ', '${order['nguoi_nhan_dia_chi'] ?? '---'}'),
              ],
            ),
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title: 'Thông tin kiện hàng & cước phí',
              icon: Icons.inventory_2_outlined,
              rows: [
                ('Khối lượng', '${order['can_nang'] ?? 0} kg'),
                ('Giá trị hàng', _OrderHistoryCard._money(order['gia_tri_hang'])),
                ('Thu hộ (COD)', _OrderHistoryCard._money(order['cod'])),
                (
                  'Phí vận chuyển',
                  _OrderHistoryCard._money(order['phi_van_chuyen']),
                ),
                (
                  'Quãng đường',
                  '${_OrderHistoryCard._distance(order['khoang_cach_km'])} km',
                ),
                if ('${order['nhan_vien_giao_ten'] ?? ''}'.trim().isNotEmpty)
                  ('Nhân viên phụ trách', '${order['nhan_vien_giao_ten']}'),
                if ('${order['ghi_chu'] ?? ''}'.trim().isNotEmpty)
                  ('Ghi chú', '${order['ghi_chu']}'),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Nhật ký xử lý đơn hàng',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (_loadingHistory)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_history.isEmpty)
              Text(
                'Chưa có nhật ký chi tiết cho đơn hàng này.',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: _history.map((item) {
                    final dt = DateTime.tryParse(
                      '${item['thoi_gian'] ?? ''}',
                    )?.toLocal();
                    final action =
                        '${item['hanh_dong'] ?? item['trang_thai'] ?? 'Cập nhật đơn hàng'}';
                    final note = '${item['ghi_chu'] ?? ''}'.trim();
                    final img = '${item['minh_chung'] ?? ''}'.trim();
                    final hasImg =
                        img.startsWith('http://') || img.startsWith('https://');
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 5),
                            child: Icon(
                              Icons.circle,
                              size: 8,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  action,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (note.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      note,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ),
                                if (hasImg)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        GestureDetector(
                                          onTap: () => showEvidenceImageDialog(
                                            context,
                                            imageUrl: img,
                                            title: action,
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            child: Image.network(
                                              img,
                                              height: 120,
                                              width: double.infinity,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) =>
                                                  const SizedBox.shrink(),
                                            ),
                                          ),
                                        ),
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 0,
                                              vertical: 2,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () =>
                                              showEvidenceImageDialog(
                                                context,
                                                imageUrl: img,
                                                title: action,
                                              ),
                                          icon: const Icon(
                                            Icons.image_outlined,
                                            size: 16,
                                          ),
                                          label: const Text(
                                            'Xem ảnh minh chứng',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (dt != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      _OrderHistoryCard._date(dt),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<(String, String)> rows,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...rows.map(
            (row) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 118,
                    child: Text(
                      row.$1,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.$2,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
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

class _StatusInfo {
  const _StatusInfo(this.label, this.color);
  final String label;
  final Color color;
}
