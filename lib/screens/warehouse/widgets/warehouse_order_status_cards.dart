import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import 'warehouse_manager_charts.dart';

/// Four disjoint groups, calculated from the exact same orders as the donut.
class WarehouseOrderStatusCards extends StatelessWidget {
  const WarehouseOrderStatusCards({super.key, required this.orders, this.onOpenOrders});

  final List<Map<String, dynamic>> orders;
  final VoidCallback? onOpenOrders;

  @override
  Widget build(BuildContext context) {
    final counts = warehouseOrderStatusCounts(orders);
    final items = [
      ('Chờ lấy / Tại kho / Xử lý', counts.waiting + counts.processing,
        Icons.pending_actions_rounded, AppColors.warning),
      ('Đang vận chuyển', counts.delivering, Icons.local_shipping_rounded, AppColors.info),
      ('Đã giao thành công', counts.delivered, Icons.task_alt_rounded, AppColors.success),
      ('Hoàn / Giao thất bại', counts.failed, Icons.assignment_return_outlined, AppColors.error),
    ];
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, box) {
      final columns = box.maxWidth >= 680 ? 4 : 2;
      final width = (box.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final (label, value, icon, color) in items)
          SizedBox(width: width, child: Material(
            key: ValueKey('warehouse-status-$label'),
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              onTap: onOpenOrders,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                constraints: const BoxConstraints(minHeight: 148),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: colors.outlineVariant)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Container(width: 38, height: 38,
                      decoration: BoxDecoration(color: color.withValues(alpha: .13),
                        borderRadius: BorderRadius.circular(11)),
                      child: Icon(icon, color: color, size: 20)),
                    Icon(Icons.arrow_outward_rounded, size: 16,
                      color: colors.onSurfaceVariant.withValues(alpha: .6)),
                  ]),
                  const SizedBox(height: 18),
                  Text('$value', style: const TextStyle(fontSize: 24, height: 1.05,
                    fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  // Reserve two lines so long labels are complete and cards
                  // stay equal in height on phones and narrower desktop panes.
                  SizedBox(height: 36, child: Text(label, maxLines: 2,
                    style: TextStyle(fontSize: 12.5, height: 1.4,
                      fontWeight: FontWeight.w600, color: colors.onSurfaceVariant))),
                ]),
              ),
            ),
          )),
      ]);
    });
  }
}
