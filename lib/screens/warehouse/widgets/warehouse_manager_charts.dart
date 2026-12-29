import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../admin/widgets/admin_design.dart';
import '../../admin/widgets/admin_vip_charts.dart';

/// Gom số liệu trạng thái đơn của kho để vẽ donut.
({int waiting, int processing, int delivering, int delivered, int failed})
warehouseOrderStatusCounts(List<Map<String, dynamic>> orders) {
  var waiting = 0, processing = 0, delivering = 0, delivered = 0, failed = 0;
  final seen = <String>{};
  for (final o in orders) {
    final id = o['id'];
    final code = '${o['ma_van_don'] ?? ''}'.trim();
    final key = id != null ? 'id:$id' : code.isNotEmpty ? 'code:$code' : null;
    if (key != null && !seen.add(key)) continue;
    switch ('${o['trang_thai'] ?? ''}'.trim().toUpperCase()) {
      case 'DA_HUY':
        continue;
      case 'CHO_XAC_NHAN' || 'CHO_LAY_HANG':
        waiting++;
      case 'DA_LAY_HANG' ||
          'DA_XEP_HANG' ||
          'DEN_KHO_TRUNG_CHUYEN' ||
          'DEN_KHO_DICH':
        processing++;
      case 'DANG_VAN_CHUYEN' || 'GIAO_CHO_SHIPPER' || 'DANG_GIAO_HANG':
        delivering++;
      case 'DA_GIAO_HANG' || 'DA_GIAO' || 'HOAN_THANH':
        delivered++;
      case 'GIAO_HANG_THAT_BAI' || 'HOAN_HANG' || 'CHO_HOAN' || 'DANG_HOAN' || 'DA_HOAN' ||
          'CHO_HOAN_HANG' || 'DANG_HOAN_HANG' || 'DA_HOAN_HANG' || 'DANG_GIAO_HOAN':
        failed++;
      default:
        // Future/unknown states still need handling; never drop their orders.
        processing++;
    }
  }
  return (
    waiting: waiting,
    processing: processing,
    delivering: delivering,
    delivered: delivered,
    failed: failed,
  );
}

/// The KPI and donut use exactly the same order partition. Do not inflate
/// pending counts using whole-trip package totals (which can include unloaded
/// or historical cargo). Raw on-hand inventory is not a status partition.
Map<String, dynamic> warehouseOverviewFromOrders(
  Map<String, dynamic> overview,
  List<Map<String, dynamic>> orders,
) {
  final counts = warehouseOrderStatusCounts(orders);
  return {
    ...overview,
    'don_cho_xu_ly': counts.waiting + counts.processing,
    'dang_van_chuyen': counts.delivering,
    'da_giao': counts.delivered,
    'hoan_giao_that_bai': counts.failed,
  };
}

/// Khu vực "Phân tích kho": biểu đồ xu hướng, donut trạng thái,
/// luồng chuyến xe và cơ cấu nhân sự.
class WarehouseAnalyticsSection extends StatelessWidget {
  const WarehouseAnalyticsSection({
    super.key,
    required this.warehouseId,
    required this.orders,
    required this.trips,
    required this.employees,
    this.onOpenTrips,
    this.onOpenEmployees,
  });

  final int? warehouseId;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> trips;
  final List<Map<String, dynamic>> employees;
  final VoidCallback? onOpenTrips;
  final VoidCallback? onOpenEmployees;

  @override
  Widget build(BuildContext context) {
    final counts = warehouseOrderStatusCounts(orders);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 980;
        final trend = AdminVipRevenueOrderChart(
          key: ValueKey('wh-trend-$warehouseId'),
          orders: orders,
        );
        final donut = AdminVipOrderStatusDonut(
          key: ValueKey('wh-donut-$warehouseId'),
          waiting: counts.waiting + counts.processing,
          delivering: counts.delivering,
          delivered: counts.delivered,
          failedOrCancelled: counts.failed,
        );
        final tripChart = WarehouseTripFlowChart(
          trips: trips,
          warehouseId: warehouseId,
          onViewAll: onOpenTrips,
        );
        final staffChart = WarehouseStaffMixChart(
          employees: employees,
          onViewAll: onOpenEmployees,
        );

        Widget pair(Widget a, Widget b, {int fa = 1, int fb = 1}) => wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: fa, child: a),
                  const SizedBox(width: 16),
                  Expanded(flex: fb, child: b),
                ],
              )
            : Column(children: [a, const SizedBox(height: 16), b]);

        return Column(
          children: [
            pair(trend, donut, fa: 7, fb: 5),
            const SizedBox(height: 16),
            pair(tripChart, staffChart),
          ],
        );
      },
    );
  }
}

/// Biểu đồ cột nhóm: chuyến đi / chuyến đến theo trạng thái.
class WarehouseTripFlowChart extends StatefulWidget {
  const WarehouseTripFlowChart({
    super.key,
    required this.trips,
    required this.warehouseId,
    this.onViewAll,
  });

  final List<Map<String, dynamic>> trips;
  final int? warehouseId;
  final VoidCallback? onViewAll;

  @override
  State<WarehouseTripFlowChart> createState() => _WarehouseTripFlowChartState();
}

class _WarehouseTripFlowChartState extends State<WarehouseTripFlowChart> {
  int? _active;

  static const _groups = [
    ('Chờ / Xếp', {'CHO_KHOI_HANH', 'DANG_XEP_HANG'}),
    ('Đang chạy', {'DANG_DI'}),
    ('Đã đến', {'DA_DEN'}),
    ('Hoàn thành', {'DA_HOAN_THANH'}),
    ('Đã hủy', {'DA_HUY'}),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final outbound = List<int>.filled(_groups.length, 0);
    final inbound = List<int>.filled(_groups.length, 0);
    var outPackages = 0, inPackages = 0;

    for (final t in widget.trips) {
      final status = '${t['trang_thai'] ?? ''}';
      final idx = _groups.indexWhere((g) => g.$2.contains(status));
      if (idx < 0) continue;
      final kien = (t['so_kien'] as num?)?.toInt() ?? 0;
      if ((t['kho_di_id'] as num?)?.toInt() == widget.warehouseId) {
        outbound[idx]++;
        outPackages += kien;
      } else {
        inbound[idx]++;
        inPackages += kien;
      }
    }
    final totalOut = outbound.fold<int>(0, (s, v) => s + v);
    final totalIn = inbound.fold<int>(0, (s, v) => s + v);

    return AdminSurfaceCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ChartHeader(
            icon: Icons.local_shipping_rounded,
            color: AdminUi.blue,
            title: 'Luồng chuyến xe',
            subtitle: '$totalOut chuyến đi · $totalIn chuyến đến',
            onViewAll: widget.onViewAll,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  icon: Icons.north_east_rounded,
                  color: AppColors.primary,
                  label: 'Kiện xuất kho',
                  value: '$outPackages',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  icon: Icons.south_west_rounded,
                  color: AdminUi.amber,
                  label: 'Kiện nhập kho',
                  value: '$inPackages',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: LayoutBuilder(
              builder: (context, c) {
                void hover(Offset p) {
                  const left = 30.0;
                  final slot = (c.maxWidth - left) / _groups.length;
                  final i = ((p.dx - left) / slot).floor().clamp(
                    0,
                    _groups.length - 1,
                  );
                  if (i != _active) setState(() => _active = i);
                }

                return MouseRegion(
                  onHover: (e) => hover(e.localPosition),
                  onExit: (_) => setState(() => _active = null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => hover(d.localPosition),
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey('$totalOut-$totalIn'),
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (context, progress, _) => CustomPaint(
                        size: Size(c.maxWidth, 200),
                        painter: _GroupedBarPainter(
                          labels: _groups.map((g) => g.$1).toList(),
                          seriesA: outbound,
                          seriesB: inbound,
                          colorA: AppColors.primary,
                          colorB: AdminUi.amber,
                          progress: progress,
                          activeIndex: _active,
                          textColor: colors.onSurfaceVariant,
                          gridColor: colors.outlineVariant.withValues(
                            alpha: isDark ? 0.35 : 0.55,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const _Legend(color: AppColors.primary, label: 'Chuyến đi'),
              const _Legend(color: AdminUi.amber, label: 'Chuyến đến'),
              if (_active != null)
                Text(
                  '${_groups[_active!].$1}: ${outbound[_active!]} đi · ${inbound[_active!]} đến',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GroupedBarPainter extends CustomPainter {
  const _GroupedBarPainter({
    required this.labels,
    required this.seriesA,
    required this.seriesB,
    required this.colorA,
    required this.colorB,
    required this.progress,
    required this.activeIndex,
    required this.textColor,
    required this.gridColor,
  });

  final List<String> labels;
  final List<int> seriesA;
  final List<int> seriesB;
  final Color colorA;
  final Color colorB;
  final double progress;
  final int? activeIndex;
  final Color textColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 30.0, top = 10.0, bottom = 26.0;
    final plot = Rect.fromLTWH(
      left,
      top,
      size.width - left,
      size.height - top - bottom,
    );
    final maxVal = math.max(
      4,
      [...seriesA, ...seriesB].fold<int>(0, math.max),
    ).toDouble();
    final niceMax = (maxVal * 1.2).ceilToDouble();

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = plot.bottom - plot.height * i / 4;
      var x = plot.left;
      while (x < plot.right) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, plot.right), y), grid);
        x += 8;
      }
      final tp = TextPainter(
        text: TextSpan(
          text: '${(niceMax * i / 4).round()}',
          style: TextStyle(color: textColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(left - tp.width - 6, y - tp.height / 2));
    }

    final slot = plot.width / labels.length;
    final barW = (slot * 0.26).clamp(6.0, 22.0);
    for (var i = 0; i < labels.length; i++) {
      final cx = plot.left + slot * i + slot / 2;
      if (activeIndex == i) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - slot / 2 + 4, plot.top, slot - 8, plot.height),
            const Radius.circular(10),
          ),
          Paint()..color = colorA.withValues(alpha: 0.07),
        );
      }
      void bar(int v, double x, Color color) {
        final h = v == 0 ? 2.0 : math.max(4.0, v / niceMax * plot.height * progress);
        final r = RRect.fromRectAndCorners(
          Rect.fromLTWH(x, plot.bottom - h, barW, h),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        );
        canvas.drawRRect(
          r,
          Paint()
            ..shader = LinearGradient(
              colors: [color, color.withValues(alpha: 0.55)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ).createShader(r.outerRect),
        );
        if (v > 0 && progress > 0.95) {
          final tp = TextPainter(
            text: TextSpan(
              text: '$v',
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(
            canvas,
            Offset(x + barW / 2 - tp.width / 2, plot.bottom - h - tp.height - 2),
          );
        }
      }

      bar(seriesA[i], cx - barW - 2, colorA);
      bar(seriesB[i], cx + 2, colorB);

      final lp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
            color: activeIndex == i ? colorA : textColor,
            fontSize: 10.5,
            fontWeight: activeIndex == i ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: slot);
      lp.paint(canvas, Offset(cx - lp.width / 2, plot.bottom + 8));
    }
  }

  @override
  bool shouldRepaint(covariant _GroupedBarPainter old) =>
      old.progress != progress ||
      old.activeIndex != activeIndex ||
      old.seriesA != seriesA ||
      old.seriesB != seriesB;
}

/// Cơ cấu nhân sự kho theo vai trò + tỷ lệ đang hoạt động.
class WarehouseStaffMixChart extends StatelessWidget {
  const WarehouseStaffMixChart({
    super.key,
    required this.employees,
    this.onViewAll,
  });

  final List<Map<String, dynamic>> employees;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    int count(String role) =>
        employees.where((e) => '${e['vai_tro']}' == role).length;
    final groups = [
      ('Nhân viên kho', count('NHAN_VIEN_KHO'), AppColors.primary, Icons.badge_rounded),
      ('Tài xế xe tải', count('VAN_CHUYEN'), AdminUi.blue, Icons.local_shipping_rounded),
      ('Lấy hàng', count('NHAN_VIEN_LAY_HANG'), AdminUi.amber, Icons.inventory_2_rounded),
      ('Giao hàng', count('NHAN_VIEN_GIAO_HANG'), AppColors.success, Icons.delivery_dining_rounded),
      ('Quản lý', count('QUAN_LY_KHO'), AdminUi.indigo, Icons.manage_accounts_rounded),
    ];
    final total = employees.length;
    final active = employees.where((e) => e['trang_thai'] == 'HOAT_DONG').length;
    final activeRate = total == 0 ? 0.0 : active / total;
    final maxCount = groups.fold<int>(0, (m, g) => math.max(m, g.$2));

    return AdminSurfaceCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ChartHeader(
            icon: Icons.groups_rounded,
            color: AdminUi.indigo,
            title: 'Cơ cấu nhân sự',
            subtitle: '$total nhân sự thuộc kho',
            onViewAll: onViewAll,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox.square(
                dimension: 92,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: activeRate),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: v,
                          strokeWidth: 10,
                          strokeCap: StrokeCap.round,
                          backgroundColor: colors.surfaceContainerHighest,
                          valueColor: const AlwaysStoppedAnimation(
                            AppColors.success,
                          ),
                        ),
                      ),
                      Text(
                        '${(v * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tỷ lệ đang hoạt động',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$active / $total tài khoản hoạt động'
                      '${total - active > 0 ? ' · ${total - active} tạm khóa / nghỉ' : ''}',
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
          for (final g in groups) ...[
            Row(
              children: [
                Icon(g.$4, size: 16, color: g.$3),
                const SizedBox(width: 8),
                SizedBox(
                  width: 96,
                  child: Text(
                    g.$1,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: 0,
                        end: maxCount == 0 ? 0 : g.$2 / maxCount,
                      ),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) => LinearProgressIndicator(
                        value: v,
                        minHeight: 9,
                        backgroundColor: colors.surfaceContainerHighest
                            .withValues(alpha: 0.65),
                        valueColor: AlwaysStoppedAnimation(g.$3),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 34,
                  child: Text(
                    '${g.$2}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _ChartHeader extends StatelessWidget {
  const _ChartHeader({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.onViewAll,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 21),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
        if (onViewAll != null)
          TextButton(onPressed: onViewAll, child: const Text('Chi tiết')),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: 0.22)),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 17,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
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
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ],
  );
}
