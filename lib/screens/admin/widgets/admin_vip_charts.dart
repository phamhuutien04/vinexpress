import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import 'admin_design.dart';

enum AdminChartRange { days7, days14, days30, months12 }

enum AdminChartMetric { combined, revenue, orders }

class AdminChartBucket {
  const AdminChartBucket({
    required this.label,
    required this.fullDateLabel,
    required this.orderCount,
    required this.deliveredCount,
    required this.revenue,
  });

  final String label;
  final String fullDateLabel;
  final int orderCount;
  final int deliveredCount;
  final double revenue;
}

class AdminChartSeries {
  const AdminChartSeries({
    required this.buckets,
    required this.previousOrders,
    required this.previousRevenue,
  });

  final List<AdminChartBucket> buckets;
  final int previousOrders;
  final double previousRevenue;

  int get totalOrders =>
      buckets.fold<int>(0, (sum, bucket) => sum + bucket.orderCount);
  int get totalDelivered =>
      buckets.fold<int>(0, (sum, bucket) => sum + bucket.deliveredCount);
  double get totalRevenue =>
      buckets.fold<double>(0, (sum, bucket) => sum + bucket.revenue);

  double? get ordersGrowthPercent => previousOrders > 0
      ? (totalOrders - previousOrders) / previousOrders * 100
      : null;

  double? get revenueGrowthPercent => previousRevenue > 0
      ? (totalRevenue - previousRevenue) / previousRevenue * 100
      : null;

  AdminChartBucket? get peakRevenueBucket {
    if (buckets.isEmpty) return null;
    return buckets.reduce((a, b) => a.revenue >= b.revenue ? a : b);
  }

  AdminChartBucket? get peakOrderBucket {
    if (buckets.isEmpty) return null;
    return buckets.reduce((a, b) => a.orderCount >= b.orderCount ? a : b);
  }
}

AdminChartSeries buildAdminChartSeries(
  List<Map<String, dynamic>> orders, {
  AdminChartRange range = AdminChartRange.days7,
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final today = DateTime(reference.year, reference.month, reference.day);

  if (range == AdminChartRange.months12) {
    final bucketsOrder = List<int>.filled(12, 0);
    final bucketsDelivered = List<int>.filled(12, 0);
    final bucketsRevenue = List<double>.filled(12, 0);
    var prevOrders = 0;
    var prevRevenue = 0.0;

    final startMonth = DateTime(today.year, today.month - 11, 1);
    final prevStartMonth = DateTime(today.year, today.month - 23, 1);

    for (final order in orders) {
      final status = '${order['trang_thai'] ?? ''}';
      if (status == 'DA_HUY') continue;
      final createdAt = DateTime.tryParse(
        '${order['ngay_tao'] ?? ''}',
      )?.toLocal();
      if (createdAt == null) continue;

      final fee = (order['phi_van_chuyen'] as num?)?.toDouble() ?? 0;
      final delivered = status == 'DA_GIAO_HANG' || status == 'HOAN_THANH';
      final monthDiff =
          (createdAt.year - startMonth.year) * 12 +
          (createdAt.month - startMonth.month);
      if (monthDiff >= 0 && monthDiff < 12) {
        bucketsOrder[monthDiff]++;
        if (delivered) bucketsDelivered[monthDiff]++;
        bucketsRevenue[monthDiff] += fee;
      } else {
        final prevDiff =
            (createdAt.year - prevStartMonth.year) * 12 +
            (createdAt.month - prevStartMonth.month);
        if (prevDiff >= 0 && prevDiff < 12) {
          prevOrders++;
          prevRevenue += fee;
        }
      }
    }

    return AdminChartSeries(
      buckets: List.generate(12, (index) {
        final dt = DateTime(startMonth.year, startMonth.month + index, 1);
        return AdminChartBucket(
          label: 'T${dt.month}',
          fullDateLabel: 'Tháng ${dt.month}/${dt.year}',
          orderCount: bucketsOrder[index],
          deliveredCount: bucketsDelivered[index],
          revenue: bucketsRevenue[index],
        );
      }),
      previousOrders: prevOrders,
      previousRevenue: prevRevenue,
    );
  }

  final totalDays = switch (range) {
    AdminChartRange.days7 => 7,
    AdminChartRange.days14 => 14,
    AdminChartRange.days30 => 30,
    AdminChartRange.months12 => 12,
  };

  final bucketCount = totalDays == 30 ? 10 : totalDays;
  final daysPerBucket = totalDays ~/ bucketCount;
  final start = today.subtract(Duration(days: totalDays - 1));
  final prevStart = start.subtract(Duration(days: totalDays));

  final counts = List<int>.filled(bucketCount, 0);
  final deliveredCounts = List<int>.filled(bucketCount, 0);
  final revenues = List<double>.filled(bucketCount, 0);
  var prevOrders = 0;
  var prevRevenue = 0.0;

  for (final order in orders) {
    final status = '${order['trang_thai'] ?? ''}';
    if (status == 'DA_HUY') continue;
    final createdAt = DateTime.tryParse(
      '${order['ngay_tao'] ?? ''}',
    )?.toLocal();
    if (createdAt == null) continue;

    final orderDay = DateTime(createdAt.year, createdAt.month, createdAt.day);
    final diff = DateTime.utc(
      orderDay.year,
      orderDay.month,
      orderDay.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    final fee = (order['phi_van_chuyen'] as num?)?.toDouble() ?? 0;
    final delivered = status == 'DA_GIAO_HANG' || status == 'HOAN_THANH';

    if (diff >= 0 && diff < totalDays) {
      final idx = (diff ~/ daysPerBucket).clamp(0, bucketCount - 1);
      counts[idx]++;
      if (delivered) deliveredCounts[idx]++;
      revenues[idx] += fee;
    } else {
      final prevDiff = DateTime.utc(orderDay.year, orderDay.month, orderDay.day)
          .difference(
            DateTime.utc(prevStart.year, prevStart.month, prevStart.day),
          )
          .inDays;
      if (prevDiff >= 0 && prevDiff < totalDays) {
        prevOrders++;
        prevRevenue += fee;
      }
    }
  }

  return AdminChartSeries(
    buckets: List.generate(bucketCount, (index) {
      final bStart = start.add(Duration(days: index * daysPerBucket));
      final bEnd = start.add(
        Duration(days: math.min(totalDays - 1, (index + 1) * daysPerBucket - 1)),
      );
      final label = daysPerBucket == 1
          ? '${bStart.day}/${bStart.month}'
          : '${bStart.day}–${bEnd.day}/${bEnd.month}';
      final fullLabel = daysPerBucket == 1
          ? '${bStart.day.toString().padLeft(2, '0')}/${bStart.month.toString().padLeft(2, '0')}/${bStart.year}'
          : '${bStart.day}/${bStart.month} – ${bEnd.day}/${bEnd.month}/${bEnd.year}';
      return AdminChartBucket(
        label: label,
        fullDateLabel: fullLabel,
        orderCount: counts[index],
        deliveredCount: deliveredCounts[index],
        revenue: revenues[index],
      );
    }),
    previousOrders: prevOrders,
    previousRevenue: prevRevenue,
  );
}

class AdminVipRevenueOrderChart extends StatefulWidget {
  const AdminVipRevenueOrderChart({
    super.key,
    required this.orders,
    this.now,
  });

  final List<Map<String, dynamic>> orders;
  final DateTime? now;

  @override
  State<AdminVipRevenueOrderChart> createState() =>
      _AdminVipRevenueOrderChartState();
}

class _AdminVipRevenueOrderChartState extends State<AdminVipRevenueOrderChart> {
  AdminChartRange _range = AdminChartRange.days7;
  AdminChartMetric _metric = AdminChartMetric.combined;
  int? _activeIndex;

  void _updateHover(Offset localPosition, double chartWidth, int count) {
    if (count == 0 || chartWidth <= 0) return;
    const leftPad = 52.0;
    const rightPad = 14.0;
    final plotWidth = math.max(1.0, chartWidth - leftPad - rightPad);
    final relX = (localPosition.dx - leftPad).clamp(0.0, plotWidth);
    final slot = plotWidth / count;
    final idx = (relX / slot).floor().clamp(0, count - 1);
    if (_activeIndex != idx) setState(() => _activeIndex = idx);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final series = buildAdminChartSeries(
      widget.orders,
      range: _range,
      now: widget.now,
    );
    final buckets = series.buckets;
    final activeIdx = _activeIndex != null && _activeIndex! < buckets.length
        ? _activeIndex
        : null;
    final activeBucket = activeIdx != null ? buckets[activeIdx] : null;

    final growth = _metric == AdminChartMetric.orders
        ? series.ordersGrowthPercent
        : series.revenueGrowthPercent;
    final peak = _metric == AdminChartMetric.orders
        ? series.peakOrderBucket
        : series.peakRevenueBucket;
    final avgPerOrder = series.totalOrders > 0
        ? series.totalRevenue / series.totalOrders
        : 0.0;

    return AdminSurfaceCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 540;
              final titleBlock = Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: AdminUi.accentGradient,
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.28),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.auto_graph_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Biểu đồ Doanh thu & Sản lượng',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${AdminUi.formatMoney(series.totalRevenue)} · ${series.totalOrders} đơn hợp lệ',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final growthBadge = growth != null
                  ? AdminBadgePill(
                      label:
                          '${growth >= 0 ? '+' : ''}${growth.toStringAsFixed(1)}% vs kỳ trước',
                      color: growth >= 0 ? AppColors.success : AdminUi.coral,
                      icon: growth >= 0
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                    )
                  : const AdminBadgePill(
                      label: 'Dữ liệu trực tiếp',
                      color: AppColors.primary,
                      showDot: true,
                    );

              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: 10),
                    growthBadge,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 12),
                  growthBadge,
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SegmentedPills<AdminChartRange>(
                selected: _range,
                items: const [
                  (AdminChartRange.days7, '7 ngày'),
                  (AdminChartRange.days14, '14 ngày'),
                  (AdminChartRange.days30, '30 ngày'),
                  (AdminChartRange.months12, '12 tháng'),
                ],
                onChanged: (value) => setState(() {
                  _range = value;
                  _activeIndex = null;
                }),
              ),
              _SegmentedPills<AdminChartMetric>(
                selected: _metric,
                accentColor: AdminUi.indigo,
                items: const [
                  (AdminChartMetric.combined, 'Kết hợp'),
                  (AdminChartMetric.revenue, 'Doanh thu'),
                  (AdminChartMetric.orders, 'Sản lượng'),
                ],
                onChanged: (value) => setState(() => _metric = value),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 236,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return MouseRegion(
                  onHover: (event) => _updateHover(
                    event.localPosition,
                    width,
                    buckets.length,
                  ),
                  onExit: (_) => setState(() => _activeIndex = null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) => _updateHover(
                      details.localPosition,
                      width,
                      buckets.length,
                    ),
                    onHorizontalDragUpdate: (details) => _updateHover(
                      details.localPosition,
                      width,
                      buckets.length,
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        TweenAnimationBuilder<double>(
                          key: ValueKey('$_range-$_metric'),
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 520),
                          curve: Curves.easeOutCubic,
                          builder: (context, progress, _) {
                            return CustomPaint(
                              size: Size(width, 236),
                              painter: _VipComboChartPainter(
                                buckets: buckets,
                                metric: _metric,
                                progress: progress,
                                activeIndex: activeIdx,
                                isDark: isDark,
                                textColor: colors.onSurfaceVariant,
                                gridColor: colors.outlineVariant.withValues(
                                  alpha: isDark ? 0.35 : 0.55,
                                ),
                              ),
                            );
                          },
                        ),
                        if (activeBucket != null && activeIdx != null)
                          _FloatingChartTooltip(
                            bucket: activeBucket,
                            index: activeIdx,
                            count: buckets.length,
                            maxWidth: width,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(
                alpha: isDark ? 0.35 : 0.45,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Wrap(
              spacing: 18,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_metric != AdminChartMetric.orders)
                  const _LegendDot(
                    color: AppColors.primary,
                    label: 'Đường doanh thu',
                    isLine: true,
                  ),
                if (_metric != AdminChartMetric.revenue)
                  _LegendDot(
                    color: AdminUi.indigo.withValues(alpha: 0.72),
                    label: 'Cột số đơn',
                  ),
                if (peak != null)
                  _MiniStatChip(
                    icon: Icons.emoji_events_outlined,
                    color: AdminUi.amber,
                    label: _metric == AdminChartMetric.orders
                        ? 'Đỉnh: ${peak.label} (${peak.orderCount} đơn)'
                        : 'Đỉnh: ${peak.label} (${AdminUi.formatCompactMoney(peak.revenue)})',
                  ),
                _MiniStatChip(
                  icon: Icons.receipt_long_outlined,
                  color: AppColors.primary,
                  label: 'TB/đơn: ${AdminUi.formatCompactMoney(avgPerOrder)}',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingChartTooltip extends StatelessWidget {
  const _FloatingChartTooltip({
    required this.bucket,
    required this.index,
    required this.count,
    required this.maxWidth,
  });

  final AdminChartBucket bucket;
  final int index;
  final int count;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    const leftPad = 52.0;
    const rightPad = 14.0;
    const tooltipWidth = 188.0;
    final plotWidth = math.max(1.0, maxWidth - leftPad - rightPad);
    final slot = plotWidth / math.max(1, count);
    final anchorX = leftPad + slot * index + slot / 2;
    final left = (anchorX - tooltipWidth / 2)
        .clamp(8.0, math.max(8.0, maxWidth - tooltipWidth - 8.0))
        .toDouble();

    return Positioned(
      left: left,
      top: 4,
      child: IgnorePointer(
        child: Container(
          width: tooltipWidth,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF0A1F22).withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.45),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                bucket.fullDateLabel,
                style: const TextStyle(
                  color: Color(0xFF8BE5D8),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Doanh thu',
                    style: TextStyle(color: Colors.white70, fontSize: 11.5),
                  ),
                  Text(
                    AdminUi.formatMoney(bucket.revenue),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Đơn hàng',
                    style: TextStyle(color: Colors.white70, fontSize: 11.5),
                  ),
                  Text(
                    '${bucket.orderCount} (${bucket.deliveredCount} giao)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VipComboChartPainter extends CustomPainter {
  const _VipComboChartPainter({
    required this.buckets,
    required this.metric,
    required this.progress,
    required this.activeIndex,
    required this.isDark,
    required this.textColor,
    required this.gridColor,
  });

  final List<AdminChartBucket> buckets;
  final AdminChartMetric metric;
  final double progress;
  final int? activeIndex;
  final bool isDark;
  final Color textColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;

    const leftPad = 52.0;
    const rightPad = 14.0;
    const topPad = 18.0;
    const bottomPad = 28.0;

    final plotRect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(1, size.width - leftPad - rightPad),
      math.max(1, size.height - topPad - bottomPad),
    );

    final maxRevenue = math.max(
      10000.0,
      buckets.fold<double>(0, (m, b) => math.max(m, b.revenue)) * 1.18,
    );
    final maxOrders = math.max(
      4.0,
      buckets.fold<int>(0, (m, b) => math.max(m, b.orderCount)) * 1.25,
    );

    // 1. Horizontal dashed gridlines & Y-axis labels
    const gridSteps = 4;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (var i = 0; i <= gridSteps; i++) {
      final t = i / gridSteps;
      final y = plotRect.bottom - t * plotRect.height;

      // Dashed line
      var x = plotRect.left;
      while (x < plotRect.right) {
        final next = math.min(x + 4, plotRect.right);
        canvas.drawLine(Offset(x, y), Offset(next, y), gridPaint);
        x += 8;
      }

      final axisLabel = metric == AdminChartMetric.orders
          ? '${(maxOrders * t).round()}'
          : AdminUi.formatCompactMoney(maxRevenue * t);
      final tp = TextPainter(
        text: TextSpan(
          text: axisLabel,
          style: TextStyle(
            color: textColor,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 8);
      tp.paint(canvas, Offset(leftPad - tp.width - 8, y - tp.height / 2));
    }

    final count = buckets.length;
    final slotWidth = plotRect.width / count;

    // 2. Active vertical crosshair highlight
    if (activeIndex != null && activeIndex! < count) {
      final cx = plotRect.left + slotWidth * activeIndex! + slotWidth / 2;
      final guidePaint = Paint()
        ..color = AppColors.primary.withValues(alpha: 0.4)
        ..strokeWidth = 1.4;
      var y = plotRect.top;
      while (y < plotRect.bottom) {
        canvas.drawLine(
          Offset(cx, y),
          Offset(cx, math.min(y + 4, plotRect.bottom)),
          guidePaint,
        );
        y += 8;
      }
    }

    // 3. Volume bars (for combined & orders modes)
    if (metric != AdminChartMetric.revenue) {
      final barWidth = (slotWidth * (count > 10 ? 0.44 : 0.36)).clamp(
        6.0,
        24.0,
      );
      for (var i = 0; i < count; i++) {
        final b = buckets[i];
        final ratio = (b.orderCount / maxOrders).clamp(0.0, 1.0) * progress;
        final barH = b.orderCount == 0
            ? 2.0
            : math.max(5.0, ratio * plotRect.height);
        final cx = plotRect.left + slotWidth * i + slotWidth / 2;
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(
            cx - barWidth / 2,
            plotRect.bottom - barH,
            barWidth,
            barH,
          ),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        );
        final isActive = activeIndex == i;
        final barColors = metric == AdminChartMetric.orders
            ? (isActive
                  ? [AppColors.secondary, AppColors.primary]
                  : [
                      AppColors.secondary.withValues(alpha: 0.72),
                      AppColors.primary.withValues(alpha: 0.52),
                    ])
            : (isActive
                  ? [
                      AdminUi.indigo.withValues(alpha: 0.82),
                      AdminUi.indigo.withValues(alpha: 0.38),
                    ]
                  : [
                      AdminUi.indigo.withValues(alpha: isDark ? 0.36 : 0.24),
                      AdminUi.indigo.withValues(alpha: isDark ? 0.14 : 0.08),
                    ]);

        canvas.drawRRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              colors: barColors,
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ).createShader(rect.outerRect),
        );
      }
    }

    // 4. Smooth area spline curve (for combined & revenue modes)
    if (metric != AdminChartMetric.orders) {
      final points = <Offset>[];
      for (var i = 0; i < count; i++) {
        final cx = plotRect.left + slotWidth * i + slotWidth / 2;
        final ratio =
            (buckets[i].revenue / maxRevenue).clamp(0.0, 1.0) * progress;
        final y = plotRect.bottom - ratio * plotRect.height;
        points.add(Offset(cx, y));
      }

      if (points.length >= 2) {
        final linePath = Path()..moveTo(points.first.dx, points.first.dy);
        for (var i = 0; i < points.length - 1; i++) {
          final p0 = points[i];
          final p1 = points[i + 1];
          final ctrlX = (p0.dx + p1.dx) / 2;
          linePath.cubicTo(ctrlX, p0.dy, ctrlX, p1.dy, p1.dx, p1.dy);
        }

        final areaPath = Path.from(linePath)
          ..lineTo(points.last.dx, plotRect.bottom)
          ..lineTo(points.first.dx, plotRect.bottom)
          ..close();

        canvas.drawPath(
          areaPath,
          Paint()
            ..shader = LinearGradient(
              colors: [
                AppColors.primary.withValues(alpha: isDark ? 0.34 : 0.26),
                AppColors.secondary.withValues(alpha: isDark ? 0.12 : 0.08),
                AppColors.primary.withValues(alpha: 0.0),
              ],
              stops: const [0.0, 0.55, 1.0],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ).createShader(plotRect),
        );

        // Soft glow under the line
        canvas.drawPath(
          linePath,
          Paint()
            ..color = AppColors.primary.withValues(alpha: 0.24)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.5
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );

        // Main crisp gradient spline stroke
        canvas.drawPath(
          linePath,
          Paint()
            ..shader = const LinearGradient(
              colors: [AppColors.primary, AppColors.secondary],
            ).createShader(plotRect)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.8
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }

      // Data point nodes
      for (var i = 0; i < points.length; i++) {
        final pt = points[i];
        final isActive = activeIndex == i;
        if (isActive) {
          canvas.drawCircle(
            pt,
            10,
            Paint()..color = AppColors.primary.withValues(alpha: 0.22),
          );
          canvas.drawCircle(pt, 5.5, Paint()..color = AppColors.primary);
          canvas.drawCircle(pt, 2.6, Paint()..color = Colors.white);
        } else if (count <= 14) {
          canvas.drawCircle(pt, 3.6, Paint()..color = AppColors.primary);
          canvas.drawCircle(
            pt,
            1.8,
            Paint()..color = isDark ? const Color(0xFF141C1E) : Colors.white,
          );
        }
      }
    }

    // 5. X-axis labels (thin out automatically on 14+ buckets if tight)
    final labelStep = count > 12 && plotRect.width < 460
        ? 3
        : count > 8 && plotRect.width < 380
        ? 2
        : 1;
    for (var i = 0; i < count; i++) {
      final showLabel =
          i % labelStep == 0 || i == count - 1 || i == activeIndex;
      if (!showLabel) continue;
      final cx = plotRect.left + slotWidth * i + slotWidth / 2;
      final isActive = activeIndex == i;
      final tp = TextPainter(
        text: TextSpan(
          text: buckets[i].label,
          style: TextStyle(
            color: isActive ? AppColors.primary : textColor,
            fontSize: 10.5,
            fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: slotWidth + 18);
      tp.paint(
        canvas,
        Offset(
          (cx - tp.width / 2).clamp(plotRect.left, size.width - tp.width - 2),
          plotRect.bottom + 8,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VipComboChartPainter oldDelegate) =>
      oldDelegate.buckets != buckets ||
      oldDelegate.metric != metric ||
      oldDelegate.progress != progress ||
      oldDelegate.activeIndex != activeIndex ||
      oldDelegate.isDark != isDark;
}

class AdminVipOrderStatusDonut extends StatefulWidget {
  const AdminVipOrderStatusDonut({
    super.key,
    required this.waiting,
    required this.delivering,
    required this.delivered,
    required this.failedOrCancelled,
  });

  final int waiting;
  final int delivering;
  final int delivered;
  final int failedOrCancelled;

  @override
  State<AdminVipOrderStatusDonut> createState() =>
      _AdminVipOrderStatusDonutState();
}

class _AdminVipOrderStatusDonutState extends State<AdminVipOrderStatusDonut> {
  int? _selectedSegment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final segments = [
      (
        'Đã giao thành công',
        widget.delivered,
        AppColors.success,
        Icons.verified_rounded,
      ),
      (
        'Đang vận chuyển',
        widget.delivering,
        AdminUi.blue,
        Icons.local_shipping_rounded,
      ),
      (
        'Chờ lấy / Tại kho / Xử lý',
        widget.waiting,
        AdminUi.amber,
        Icons.schedule_rounded,
      ),
      (
        'Hoàn / Giao thất bại',
        widget.failedOrCancelled,
        AdminUi.coral,
        Icons.error_outline_rounded,
      ),
    ];

    final total = segments.fold<int>(0, (sum, s) => sum + s.$2);
    final activeSeg =
        _selectedSegment != null && _selectedSegment! < segments.length
        ? segments[_selectedSegment!]
        : null;
    final centerValue = activeSeg != null ? '${activeSeg.$2}' : '$total';
    final centerSubtitle = activeSeg != null
        ? '${total == 0 ? 0 : (activeSeg.$2 * 100 / total).toStringAsFixed(1)}%'
        : 'Tổng đơn';
    final centerColor = activeSeg?.$3 ?? AppColors.primary;

    return AdminSurfaceCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AdminUi.blue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.donut_large_rounded,
                  color: AdminUi.blue,
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cơ cấu Trạng thái Đơn',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      'Chạm từng mục để xem tỷ trọng',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Center(
            child: SizedBox.square(
              dimension: 176,
              child: GestureDetector(
                onTap: () => setState(() => _selectedSegment = null),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 650),
                        curve: Curves.easeOutCubic,
                        builder: (context, progress, _) {
                          return CustomPaint(
                            painter: _VipDonutPainter(
                              values: segments.map((s) => s.$2).toList(),
                              colors: segments.map((s) => s.$3).toList(),
                              trackColor: colors.surfaceContainerHighest
                                  .withValues(alpha: isDark ? 0.45 : 0.7),
                              progress: progress,
                              selectedIndex: _selectedSegment,
                            ),
                          );
                        },
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Column(
                        key: ValueKey('center-${_selectedSegment ?? -1}-$total'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            centerValue,
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: centerColor,
                              letterSpacing: -0.6,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            centerSubtitle,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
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
          const SizedBox(height: 18),
          for (var i = 0; i < segments.length; i++) ...[
            _StatusShareRow(
              label: segments[i].$1,
              count: segments[i].$2,
              total: total,
              color: segments[i].$3,
              selected: _selectedSegment == i,
              onTap: () => setState(
                () => _selectedSegment = _selectedSegment == i ? null : i,
              ),
            ),
            if (i < segments.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _StatusShareRow extends StatelessWidget {
  const _StatusShareRow({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final int total;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ratio = total == 0 ? 0.0 : count / total;
    final percent = (ratio * 100).toStringAsFixed(1);

    return Material(
      color: selected ? color.withValues(alpha: 0.10) : Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '$count',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '$percent%',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 5,
                  backgroundColor: colors.surfaceContainerHighest.withValues(
                    alpha: 0.65,
                  ),
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VipDonutPainter extends CustomPainter {
  const _VipDonutPainter({
    required this.values,
    required this.colors,
    required this.trackColor,
    required this.progress,
    required this.selectedIndex,
  });

  final List<int> values;
  final List<Color> colors;
  final Color trackColor;
  final double progress;
  final int? selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = math.min(size.width, size.height) * 0.37;
    final stroke = 17.0;
    final rect = Rect.fromCircle(center: center, radius: baseRadius);

    // Subtle decorative inner ring
    canvas.drawCircle(
      center,
      baseRadius - stroke * 0.85,
      Paint()
        ..color = trackColor.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Outer track
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    final total = values.fold<int>(0, (sum, v) => sum + v);
    if (total == 0) return;

    final nonZeroCount = values.where((v) => v > 0).length;
    final gap = nonZeroCount > 1 ? 0.06 : 0.0;
    var start = -math.pi / 2;

    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final fullSweep = math.pi * 2 * (values[i] / total) * progress;
      final sweep = math.max(0.02, fullSweep - gap);
      final isSelected = selectedIndex == i;
      final dimmed = selectedIndex != null && !isSelected;
      final arcRadius = isSelected ? baseRadius + 4 : baseRadius;
      final arcRect = Rect.fromCircle(center: center, radius: arcRadius);
      final arcColor = dimmed
          ? colors[i].withValues(alpha: 0.32)
          : colors[i];

      if (isSelected) {
        canvas.drawArc(
          arcRect,
          start + gap / 2,
          sweep,
          false,
          Paint()
            ..color = colors[i].withValues(alpha: 0.32)
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke + 8
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
      }

      canvas.drawArc(
        arcRect,
        start + gap / 2,
        sweep,
        false,
        Paint()
          ..color = arcColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? stroke + 3 : stroke
          ..strokeCap = StrokeCap.round,
      );

      start += fullSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _VipDonutPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.progress != progress ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.trackColor != trackColor;
}

class AdminVipServiceRatingChart extends StatelessWidget {
  const AdminVipServiceRatingChart({
    super.key,
    required this.ratings,
    this.onViewAll,
  });

  final List<Map<String, dynamic>> ratings;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final counts = List<int>.filled(5, 0);
    var totalScore = 0;
    var satisfied = 0;

    for (final rating in ratings) {
      final score = (rating['diem_danh_gia'] as num?)?.toInt() ?? 0;
      if (score >= 1 && score <= 5) {
        counts[score - 1]++;
        totalScore += score;
        if (score >= 4) satisfied++;
      }
    }

    final total = ratings.length;
    final avg = total == 0 ? 0.0 : totalScore / total;
    final satisfactionRate = total == 0 ? 0.0 : satisfied * 100 / total;

    return AdminSurfaceCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AdminUi.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.star_rounded,
                  color: AdminUi.amber,
                  size: 22,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Chất lượng Dịch vụ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$total lượt đánh giá khách hàng',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (onViewAll != null)
                TextButton(
                  onPressed: onViewAll,
                  child: const Text('Chi tiết'),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AdminUi.amber.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: AdminUi.amber.withValues(alpha: 0.24)),
            ),
            child: Row(
              children: [
                Text(
                  avg.toStringAsFixed(1),
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: List.generate(5, (i) {
                          final filled = avg >= i + 0.5;
                          return Icon(
                            filled
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: AdminUi.amber,
                            size: 19,
                          );
                        }),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${satisfactionRate.toStringAsFixed(0)}% hài lòng (4–5 sao)',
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
          const SizedBox(height: 16),
          for (var star = 5; star >= 1; star--) ...[
            _StarBarRow(
              star: star,
              count: counts[star - 1],
              total: total,
            ),
            if (star > 1) const SizedBox(height: 9),
          ],
        ],
      ),
    );
  }
}

class _StarBarRow extends StatelessWidget {
  const _StarBarRow({
    required this.star,
    required this.count,
    required this.total,
  });

  final int star;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ratio = total == 0 ? 0.0 : count / total;
    final barColor = star >= 4
        ? AppColors.primary
        : star == 3
        ? AdminUi.amber
        : AdminUi.coral;

    return Row(
      children: [
        SizedBox(
          width: 34,
          child: Row(
            children: [
              Text(
                '$star',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.star_rounded, size: 13, color: AdminUi.amber),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: ratio),
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  backgroundColor: colors.surfaceContainerHighest.withValues(
                    alpha: 0.65,
                  ),
                  valueColor: AlwaysStoppedAnimation(barColor),
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 34,
          child: Text(
            '$count',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class AdminVipNetworkCapacityChart extends StatelessWidget {
  const AdminVipNetworkCapacityChart({
    super.key,
    required this.employees,
    required this.warehouses,
    this.onViewEmployees,
    this.onViewWarehouses,
  });

  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> warehouses;
  final VoidCallback? onViewEmployees;
  final VoidCallback? onViewWarehouses;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    int roleCount(bool Function(String role) predicate) => employees
        .where((e) => predicate('${e['vai_tro'] ?? ''}'))
        .length;

    final groups = [
      (
        'Shipper chặng ngắn',
        roleCount((r) => r == 'SHIPPER'),
        AppColors.primary,
      ),
      (
        'Tài xế xe tải',
        roleCount((r) => r == 'VAN_CHUYEN'),
        AdminUi.indigo,
      ),
      (
        'Nhân sự kho',
        roleCount((r) => r == 'QUAN_LY_KHO' || r == 'NHAN_VIEN_KHO'),
        AdminUi.blue,
      ),
      (
        'Lấy / Giao tuyến',
        roleCount(
          (r) => r == 'NHAN_VIEN_LAY_HANG' || r == 'NHAN_VIEN_GIAO_HANG',
        ),
        AdminUi.amber,
      ),
    ];

    final totalStaff = groups.fold<int>(0, (sum, g) => sum + g.$2);
    final level1Warehouses = warehouses
        .where((w) => ((w['cap_kho'] as num?)?.toInt() ?? 1) == 1)
        .length;
    final level2Warehouses = warehouses.length - level1Warehouses;

    return AdminSurfaceCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AdminUi.indigo.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.hub_rounded,
                  color: AdminUi.indigo,
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Năng lực Nhân sự & Mạng lưới Kho',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${employees.length} nhân sự · ${warehouses.length} điểm kho toàn quốc',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 14,
              child: totalStaff == 0
                  ? Container(color: colors.surfaceContainerHighest)
                  : Row(
                      children: [
                        for (final g in groups)
                          if (g.$2 > 0)
                            Expanded(
                              flex: g.$2,
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 1,
                                ),
                                color: g.$3,
                              ),
                            ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in groups)
                InkWell(
                  onTap: onViewEmployees,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: g.$3.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: g.$3.withValues(alpha: 0.22)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: g.$3,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            '${g.$1}: ',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${g.$2}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(
            height: 1,
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _WarehouseTierTile(
                  label: 'Kho trung tâm (Cấp 1)',
                  count: level1Warehouses,
                  color: AppColors.primary,
                  icon: Icons.hub_outlined,
                  onTap: onViewWarehouses,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _WarehouseTierTile(
                  label: 'Kho chi nhánh (Cấp 2)',
                  count: level2Warehouses,
                  color: AdminUi.blue,
                  icon: Icons.account_tree_outlined,
                  onTap: onViewWarehouses,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WarehouseTierTile extends StatelessWidget {
  const _WarehouseTierTile({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
    this.onTap,
  });

  final String label;
  final int count;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$count kho',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentedPills<T> extends StatelessWidget {
  const _SegmentedPills({
    required this.selected,
    required this.items,
    required this.onChanged,
    this.accentColor = AppColors.primary,
  });

  final T selected;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in items)
              GestureDetector(
                onTap: () => onChanged(item.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 170),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6.5,
                  ),
                  decoration: BoxDecoration(
                    color: selected == item.$1
                        ? accentColor
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: selected == item.$1
                        ? [
                            BoxShadow(
                              color: accentColor.withValues(alpha: 0.25),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    item.$2,
                    style: TextStyle(
                      color: selected == item.$1
                          ? Colors.white
                          : colors.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: selected == item.$1
                          ? FontWeight.w700
                          : FontWeight.w600,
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

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.isLine = false,
  });

  final Color color;
  final String label;
  final bool isLine;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLine)
          Container(
            width: 14,
            height: 3.5,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(99),
            ),
          )
        else
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _MiniStatChip extends StatelessWidget {
  const _MiniStatChip({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14.5, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
