import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';

enum ShipperIncomePeriod { day, week, month, year, custom }

class ShipperDailyIncome {
  const ShipperDailyIncome({
    required this.date,
    required this.amount,
    required this.orderCount,
    required this.label,
  });
  final DateTime date;
  final double amount;
  final int orderCount;
  final String label;
}

class ShipperIncomeTrend {
  const ShipperIncomeTrend({
    required this.days,
    required this.previousTotal,
    required this.start,
    required this.end,
  });
  final List<ShipperDailyIncome> days;
  final double previousTotal;
  final DateTime start;
  final DateTime end;
  double get total => days.fold(0, (sum, day) => sum + day.amount);
  int get orderCount => days.fold(0, (sum, day) => sum + day.orderCount);
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

ShipperIncomeTrend calculateShipperIncomeTrend(
  List<Map<String, dynamic>> entries, {
  DateTime? now,
  ShipperIncomePeriod period = ShipperIncomePeriod.week,
  DateTime? from,
  DateTime? to,
}) {
  final today = _dateOnly(now ?? DateTime.now());
  final start = switch (period) {
    ShipperIncomePeriod.day => today,
    ShipperIncomePeriod.week => DateTime(
      today.year,
      today.month,
      today.day - 6,
    ),
    ShipperIncomePeriod.month => DateTime(today.year, today.month),
    ShipperIncomePeriod.year => DateTime(today.year),
    ShipperIncomePeriod.custom => _dateOnly(from ?? today),
  };
  final end = period == ShipperIncomePeriod.custom
      ? _dateOnly(to ?? today)
      : today;
  final duration = _daysBetween(start, end) + 1;
  if (duration <= 0) {
    return ShipperIncomeTrend(
      days: const [],
      previousTotal: 0,
      start: start,
      end: end,
    );
  }
  final bucketCount = switch (period) {
    ShipperIncomePeriod.day => 6,
    ShipperIncomePeriod.year => 12,
    _ => duration.clamp(1, 7),
  };
  final amounts = List<double>.filled(bucketCount, 0);
  final counts = List<int>.filled(bucketCount, 0);
  var previousTotal = 0.0;

  for (final entry in entries) {
    final deliveredAt = DateTime.tryParse(
      '${entry['ngay_giao_hang'] ?? ''}',
    )?.toLocal();
    final rawAmount = entry['tien_shipper'];
    final amount = rawAmount is num
        ? rawAmount.toDouble()
        : double.tryParse('$rawAmount');
    if (deliveredAt == null ||
        amount == null ||
        !amount.isFinite ||
        amount < 0) {
      continue;
    }
    final dayIndex = _daysBetween(start, _dateOnly(deliveredAt));
    if (dayIndex >= 0 && dayIndex < duration) {
      final bucket = switch (period) {
        ShipperIncomePeriod.day => deliveredAt.hour ~/ 4,
        ShipperIncomePeriod.year => deliveredAt.month - 1,
        _ => (dayIndex * bucketCount ~/ duration).clamp(0, bucketCount - 1),
      };
      amounts[bucket] += amount;
      counts[bucket]++;
    } else if (dayIndex >= -duration && dayIndex < 0) {
      previousTotal += amount;
    }
  }

  return ShipperIncomeTrend(
    days: List.generate(bucketCount, (index) {
      if (period == ShipperIncomePeriod.day) {
        return ShipperDailyIncome(
          date: DateTime(today.year, today.month, today.day, index * 4),
          amount: amounts[index],
          orderCount: counts[index],
          label: '${(index * 4).toString().padLeft(2, '0')}h',
        );
      }
      if (period == ShipperIncomePeriod.year) {
        return ShipperDailyIncome(
          date: DateTime(today.year, index + 1),
          amount: amounts[index],
          orderCount: counts[index],
          label: 'T${index + 1}',
        );
      }
      final firstDay = index * duration ~/ bucketCount;
      final nextDay = (index + 1) * duration ~/ bucketCount;
      final bucketStart = DateTime(
        start.year,
        start.month,
        start.day + firstDay,
      );
      final bucketEnd = DateTime(
        start.year,
        start.month,
        start.day + nextDay - 1,
      );
      final label = period == ShipperIncomePeriod.week
          ? switch (bucketStart.weekday) {
              DateTime.monday => 'T2',
              DateTime.tuesday => 'T3',
              DateTime.wednesday => 'T4',
              DateTime.thursday => 'T5',
              DateTime.friday => 'T6',
              DateTime.saturday => 'T7',
              _ => 'CN',
            }
          : nextDay - firstDay > 1
          ? '${bucketStart.day}–${bucketEnd.day}'
          : '${bucketStart.day}/${bucketStart.month}';
      return ShipperDailyIncome(
        date: bucketStart,
        amount: amounts[index],
        orderCount: counts[index],
        label: label,
      );
    }),
    previousTotal: previousTotal,
    start: start,
    end: end,
  );
}

class ShipperIncomeChart extends StatefulWidget {
  const ShipperIncomeChart({
    super.key,
    required this.entries,
    this.errorMessage,
    this.now,
  });
  final List<Map<String, dynamic>> entries;
  final String? errorMessage;
  final DateTime? now;

  @override
  State<ShipperIncomeChart> createState() => _ShipperIncomeChartState();
}

class _ShipperIncomeChartState extends State<ShipperIncomeChart> {
  ShipperIncomePeriod _period = ShipperIncomePeriod.week;
  DateTimeRange? _customRange;

  Future<void> _chooseRange() async {
    final today = _dateOnly(widget.now ?? DateTime.now());
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: today,
      initialDateRange:
          _customRange ??
          DateTimeRange(
            start: DateTime(today.year, today.month, today.day - 6),
            end: today,
          ),
      helpText: 'Chọn khoảng ngày thu nhập',
      saveText: 'Áp dụng',
    );
    if (selected != null && mounted) {
      setState(() {
        _customRange = selected;
        _period = ShipperIncomePeriod.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final trend = calculateShipperIncomeTrend(
      widget.entries,
      now: widget.now,
      period: _period,
      from: _customRange?.start,
      to: _customRange?.end,
    );
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final maxAmount = trend.days.fold<double>(
      0,
      (max, day) => day.amount > max ? day.amount : max,
    );
    final comparison = trend.previousTotal > 0
        ? (trend.total - trend.previousTotal) / trend.previousTotal * 100
        : null;
    final rangeLabel =
        '${trend.start.day}/${trend.start.month}/${trend.start.year} – '
        '${trend.end.day}/${trend.end.month}/${trend.end.year}';

    const jadePrimary = Color(0xFF00796B);
    const jadeDeep = Color(0xFF005B4F);
    const jadeBright = Color(0xFF00BFA5);
    const jadeTint = Color(0xFFE0F7F4);
    const jadeBorder = Color(0xFFCBEAE5);
    const surfaceSubtle = Color(0xFFF5F9F9);
    final border = isDark ? const Color(0xFF1F3834) : jadeBorder;
    final subtleBg = isDark ? const Color(0xFF172926) : surfaceSubtle;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111F1D) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isDark
                        ? jadePrimary.withValues(alpha: 0.2)
                        : jadeTint,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.bar_chart_rounded,
                    color: isDark ? jadeBright : jadeDeep,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Phân tích thu nhập',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        rangeLabel,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (period, label) in [
                  (ShipperIncomePeriod.day, 'Trong ngày'),
                  (ShipperIncomePeriod.week, 'Tuần'),
                  (ShipperIncomePeriod.month, 'Tháng'),
                  (ShipperIncomePeriod.year, 'Năm'),
                ])
                  Material(
                    color: _period == period ? jadePrimary : subtleBg,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => setState(() => _period = period),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _period == period ? jadePrimary : border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_period == period) ...[
                              const Icon(
                                Icons.check_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: _period == period
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: _period == period
                                    ? Colors.white
                                    : colors.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Material(
                  color: _period == ShipperIncomePeriod.custom
                      ? jadePrimary
                      : subtleBg,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: _chooseRange,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _period == ShipperIncomePeriod.custom
                              ? jadePrimary
                              : border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 13.5,
                            color: _period == ShipperIncomePeriod.custom
                                ? Colors.white
                                : colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'Từ ngày - đến ngày',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight:
                                    _period == ShipperIncomePeriod.custom
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: _period == ShipperIncomePeriod.custom
                                    ? Colors.white
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '${_money(trend.total)} từ ${trend.orderCount} đơn đã giao',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 12),
            if (widget.errorMessage != null)
              Text(
                'Không tải được dữ liệu thu nhập.',
                style: TextStyle(color: colors.error),
              )
            else if (trend.orderCount == 0)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 28,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: subtleBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.insert_chart_outlined_rounded,
                      size: 28,
                      color: jadePrimary,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Chưa có đơn giao trong khoảng ngày này',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var index = 0; index < trend.days.length; index++)
                    Expanded(
                      child: _IncomeBar(
                        day: trend.days[index],
                        maximum: maxAmount,
                        isLast: index == trend.days.length - 1,
                        period: _period,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    comparison == null
                        ? Icons.show_chart_rounded
                        : comparison >= 0
                        ? Icons.trending_up_rounded
                        : Icons.trending_down_rounded,
                    size: 16,
                    color: comparison == null
                        ? colors.onSurfaceVariant
                        : comparison >= 0
                        ? AppColors.success
                        : AppColors.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      comparison == null
                          ? 'Chưa có thu nhập ở kỳ trước để so sánh'
                          : '${comparison >= 0 ? 'Tăng' : 'Giảm'} ${comparison.abs().toStringAsFixed(0)}% so với khoảng trước đó',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _IncomeBar extends StatelessWidget {
  const _IncomeBar({
    required this.day,
    required this.maximum,
    required this.isLast,
    required this.period,
  });
  final ShipperDailyIncome day;
  final double maximum;
  final bool isLast;
  final ShipperIncomePeriod period;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final barWidth = period == ShipperIncomePeriod.year ? 12.0 : 22.0;
    final height = day.amount == 0 || maximum == 0
        ? 0.0
        : (day.amount / maximum * 100).clamp(8.0, 100.0);
    final detail = '${day.label}: ${_money(day.amount)}, ${day.orderCount} đơn';
    return Tooltip(
      message: detail,
      child: Semantics(
        label: detail,
        child: Column(
          children: [
            SizedBox(
              height: 104,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Container(
                    width: barWidth,
                    height: 100,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withValues(
                        alpha: 0.45,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: barWidth,
                    height: height,
                    decoration: BoxDecoration(
                      gradient: isLast
                          ? const LinearGradient(
                              colors: [AppColors.secondary, AppColors.primary],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            )
                          : null,
                      color: isLast
                          ? null
                          : AppColors.primary.withValues(alpha: 0.46),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(8),
                        bottom: Radius.circular(4),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              day.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isLast ? AppColors.primary : colors.onSurfaceVariant,
                fontSize: period == ShipperIncomePeriod.year ? 10 : 11,
                fontWeight: isLast ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _money(double amount) {
  final formatted = amount.round().toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}.',
  );
  return '$formattedđ';
}
