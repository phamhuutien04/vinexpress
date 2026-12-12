import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/shipper_service.dart';
import '../../widgets/dots_loading_indicator.dart';
import 'widgets/shipper_design.dart';

enum _HistoryPeriod { day, month, year, range }

class ShipperOrderHistoryScreen extends StatefulWidget {
  const ShipperOrderHistoryScreen({super.key});

  @override
  State<ShipperOrderHistoryScreen> createState() =>
      _ShipperOrderHistoryScreenState();
}

class _ShipperOrderHistoryScreenState extends State<ShipperOrderHistoryScreen> {
  final _service = ShipperService();
  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  String? _error;
  _HistoryPeriod _period = _HistoryPeriod.day;
  DateTime _selectedDate = DateTime.now();
  DateTimeRange? _selectedRange;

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
      final orders = await _service.getDeliveredOrderHistory();
      if (mounted) setState(() => _orders = orders);
    } on ShipperServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredOrders {
    return _orders.where((order) {
      final deliveredAt = _parseDate(order['ngay_giao_hang']);
      if (deliveredAt == null) return false;
      return switch (_period) {
        _HistoryPeriod.day => _sameDay(deliveredAt, _selectedDate),
        _HistoryPeriod.month =>
          deliveredAt.year == _selectedDate.year &&
              deliveredAt.month == _selectedDate.month,
        _HistoryPeriod.year => deliveredAt.year == _selectedDate.year,
        _HistoryPeriod.range => _isInRange(deliveredAt, _selectedRange),
      };
    }).toList();
  }

  double get _totalIncome => _filteredOrders.fold(
    0,
    (total, order) =>
        total + ((order['tien_shipper'] as num?)?.toDouble() ?? 0),
  );

  String get _periodLabel => switch (_period) {
    _HistoryPeriod.day => 'Ngày ${_formatDate(_selectedDate)}',
    _HistoryPeriod.month =>
      'Tháng ${_selectedDate.month}/${_selectedDate.year}',
    _HistoryPeriod.year => 'Năm ${_selectedDate.year}',
    _HistoryPeriod.range =>
      _selectedRange == null
          ? 'Khoảng ngày tùy chỉnh'
          : '${_formatDate(_selectedRange!.start)} – '
                '${_formatDate(_selectedRange!.end)}',
  };

  Future<void> _selectPeriodValue() async {
    final now = DateTime.now();
    if (_period == _HistoryPeriod.range) {
      final range = await showDateRangePicker(
        context: context,
        initialDateRange: _selectedRange,
        firstDate: DateTime(2020),
        lastDate: DateTime(now.year + 1, 12, 31),
        helpText: 'Chọn từ ngày đến ngày',
        cancelText: 'Hủy',
        confirmText: 'Áp dụng',
        saveText: 'Áp dụng',
      );
      if (range != null && mounted) setState(() => _selectedRange = range);
      return;
    }

    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: switch (_period) {
        _HistoryPeriod.day => 'Chọn ngày cần tổng kết',
        _HistoryPeriod.month => 'Chọn một ngày trong tháng cần tổng kết',
        _HistoryPeriod.year => 'Chọn một ngày trong năm cần tổng kết',
        _ => 'Chọn thời gian',
      },
      cancelText: 'Hủy',
      confirmText: 'Chọn',
    );
    if (selected != null && mounted) {
      setState(() => _selectedDate = selected);
    }
  }

  Future<void> _changePeriod(_HistoryPeriod value) async {
    final today = DateTime.now();
    setState(() {
      _period = value;
      if (value != _HistoryPeriod.range) {
        _selectedDate = today;
      }
      if (value == _HistoryPeriod.range && _selectedRange == null) {
        _selectedRange = DateTimeRange(start: today, end: today);
      }
    });
    if (value == _HistoryPeriod.range) await _selectPeriodValue();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: DotsLoadingIndicator());

    return RefreshIndicator(
      color: ShipperUi.jadePrimary,
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ShipperUi.pagePadding(constraints.maxWidth, bottom: 28),
            children: [
              ShipperConstrained(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _IncomeSummary(
                      total: _totalIncome,
                      orderCount: _filteredOrders.length,
                      periodLabel: _periodLabel,
                    ),
                    const SizedBox(height: 14),
                    _PeriodFilter(
                      period: _period,
                      periodLabel: _periodLabel,
                      onPeriodChanged: _changePeriod,
                      onSelectValue: _selectPeriodValue,
                    ),
                    const SizedBox(height: 22),
                    ShipperSectionHeader(
                      title: 'Đơn đã giao',
                      subtitle: 'Chi tiết thu nhập và đối soát từng chuyến',
                      countLabel: '${_filteredOrders.length} đơn',
                    ),
                    const SizedBox(height: 12),
                    if (_error != null)
                      ShipperEmptyStateCard(
                        icon: Icons.error_outline_rounded,
                        title: 'Không thể tải lịch sử đơn',
                        message: _error!,
                        accentColor: AppColors.error,
                        actionLabel: 'Thử lại',
                        onAction: _load,
                      )
                    else if (_filteredOrders.isEmpty)
                      ShipperEmptyStateCard(
                        icon: Icons.history_rounded,
                        title: 'Chưa có đơn trong kỳ này',
                        message: 'Không có đơn giao trong $_periodLabel.',
                        actionLabel: 'Chọn thời gian khác',
                        actionIcon: Icons.date_range_rounded,
                        onAction: _selectPeriodValue,
                      )
                    else
                      ..._filteredOrders.map(
                        (order) => _DeliveredOrderCard(order: order),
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

class _PeriodFilter extends StatelessWidget {
  const _PeriodFilter({
    required this.period,
    required this.periodLabel,
    required this.onPeriodChanged,
    required this.onSelectValue,
  });

  final _HistoryPeriod period;
  final String periodLabel;
  final ValueChanged<_HistoryPeriod> onPeriodChanged;
  final VoidCallback onSelectValue;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final subtleBg = isDark ? const Color(0xFF172926) : ShipperUi.surfaceSubtle;
    final border = isDark ? const Color(0xFF1F3834) : ShipperUi.jadeBorder;
    final tintSoft = isDark ? const Color(0xFF152926) : const Color(0xFFF2FAFA);
    final accentText = isDark ? ShipperUi.jadeBright : ShipperUi.jadeDeep;

    return ShipperSurfaceCard(
      padding: const EdgeInsets.all(14),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: subtleBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border),
            ),
            child: Row(
              children: _HistoryPeriod.values.map((value) {
                final selected = period == value;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => onPeriodChanged(value),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? ShipperUi.jadePrimary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: selected
                            ? [
                                BoxShadow(
                                  color: ShipperUi.jadePrimary.withValues(
                                    alpha: 0.24,
                                  ),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        _periodName(value),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected
                              ? Colors.white
                              : colors.onSurfaceVariant,
                          fontSize: 12.5,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 11),
          Material(
            color: tintSoft,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: onSelectValue,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                ),
                child: Row(
                  children: [
                    Icon(
                      period == _HistoryPeriod.range
                          ? Icons.date_range_rounded
                          : Icons.calendar_today_rounded,
                      size: 18,
                      color: accentText,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        periodLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Đổi ngày',
                      style: TextStyle(
                        color: accentText,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: accentText,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IncomeSummary extends StatelessWidget {
  const _IncomeSummary({
    required this.total,
    required this.orderCount,
    required this.periodLabel,
  });

  final double total;
  final int orderCount;
  final String periodLabel;

  @override
  Widget build(BuildContext context) {
    final avgPerOrder = orderCount > 0 ? total / orderCount : 0.0;

    return ShipperHeroBackdrop(
      borderRadius: 24,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: ShipperUi.jadeDeep.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 14.5,
                  color: ShipperUi.jadeBright,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    periodLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Tổng thu nhập đã ghi nhận',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              ShipperUi.formatMoney(total),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _HeroChip(
                icon: Icons.check_circle_rounded,
                label: '$orderCount đơn thành công',
              ),
              _HeroChip(
                icon: Icons.trending_up_rounded,
                label: 'TB ${ShipperUi.formatMoney(avgPerOrder)}/đơn',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: ShipperUi.jadeDeep.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: ShipperUi.jadeBright),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliveredOrderCard extends StatelessWidget {
  const _DeliveredOrderCard({required this.order});

  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final deliveredDate = _parseDate(order['ngay_giao_hang']);
    final isPaid = order['trang_thai_thanh_toan'] == 'DA_THANH_TOAN';
    final border = isDark ? const Color(0xFF1F3834) : ShipperUi.jadeBorder;
    final subtleBg = isDark ? const Color(0xFF172926) : ShipperUi.surfaceSubtle;

    return ShipperSurfaceCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${order['ma_van_don'] ?? ''}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        letterSpacing: 0.3,
                      ),
                    ),
                    if (deliveredDate != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Giao lúc ${_formatDateTime(deliveredDate)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 12.5,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '+${ShipperUi.formatMoney(order['tien_shipper'])}',
                style: TextStyle(
                  color: isDark ? ShipperUi.jadeBright : ShipperUi.jadeDeep,
                  fontWeight: FontWeight.w800,
                  fontSize: 16.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          Divider(height: 24, color: border),
          ShipperRouteTimeline(
            compact: true,
            pickupTitle: 'Điểm lấy hàng',
            pickupAddress: '${order['nguoi_gui_dia_chi'] ?? ''}',
            dropoffTitle: 'Điểm giao hàng',
            dropoffAddress: '${order['nguoi_nhan_dia_chi'] ?? ''}',
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: subtleBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Phí sàn ${_percent(order['phan_tram_san'])}: '
                    '${ShipperUi.formatMoney(order['tien_san'])}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isPaid
                        ? (isDark
                              ? const Color(0xFF14532D).withValues(alpha: 0.45)
                              : const Color(0xFFDCFCE7))
                        : AppColors.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isPaid
                          ? (isDark
                                ? const Color(0xFF166534)
                                : const Color(0xFFBBF7D0))
                          : AppColors.warning.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isPaid
                            ? Icons.check_circle_rounded
                            : Icons.schedule_rounded,
                        size: 13.5,
                        color: isPaid
                            ? (isDark
                                  ? const Color(0xFF86EFAC)
                                  : const Color(0xFF166534))
                            : AppColors.warning,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isPaid ? 'Đã thanh toán' : 'Chưa thanh toán',
                        style: TextStyle(
                          color: isPaid
                              ? (isDark
                                    ? const Color(0xFF86EFAC)
                                    : const Color(0xFF166534))
                              : AppColors.warning,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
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

String _percent(dynamic value) {
  final number = (value as num?)?.toDouble() ?? 0;
  return number == number.roundToDouble()
      ? '${number.round()}%'
      : '${number.toStringAsFixed(1)}%';
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse('$value')?.toLocal();
}

String _formatDate(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(value.day)}/${two(value.month)}/${value.year}';
}

String _formatDateTime(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');
  return '${_formatDate(value)} ${two(value.hour)}:${two(value.minute)}';
}

bool _sameDay(DateTime first, DateTime second) {
  return first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}

bool _isInRange(DateTime value, DateTimeRange? range) {
  if (range == null) return false;
  final day = DateTime(value.year, value.month, value.day);
  final start = DateTime(range.start.year, range.start.month, range.start.day);
  final end = DateTime(range.end.year, range.end.month, range.end.day);
  return !day.isBefore(start) && !day.isAfter(end);
}

String _periodName(_HistoryPeriod value) => switch (value) {
  _HistoryPeriod.day => 'Ngày',
  _HistoryPeriod.month => 'Tháng',
  _HistoryPeriod.year => 'Năm',
  _HistoryPeriod.range => 'Tùy chỉnh',
};
