/// One mutually exclusive partition shared by the KPI and status chart.
/// Cancelled orders remain searchable but are excluded from operating totals.
class AdminOrderStatusSummary {
  const AdminOrderStatusSummary._({required this.waiting, required this.delivering,
    required this.delivered, required this.failed});
  final int waiting, delivering, delivered, failed;
  int get total => waiting + delivering + delivered + failed;

  factory AdminOrderStatusSummary.fromOrders(Iterable<Map<String, dynamic>> orders) {
    var waiting = 0, delivering = 0, delivered = 0, failed = 0;
    final seen = <String>{};
    for (final order in orders) {
      final id = order['id'];
      final code = '${order['ma_van_don'] ?? ''}'.trim();
      final key = id != null ? 'id:$id' : code.isNotEmpty ? 'code:$code' : null;
      if (key != null && !seen.add(key)) continue;
      final status = '${order['trang_thai'] ?? ''}'.trim().toUpperCase();
      if (status == 'DA_HUY') continue;
      if (status == 'DA_GIAO_HANG' || status == 'HOAN_THANH') {
        delivered++;
      } else if (status == 'GIAO_HANG_THAT_BAI' || const {
        'HOAN_HANG', 'CHO_HOAN_HANG', 'DANG_HOAN_HANG', 'DA_HOAN_HANG',
        'DANG_GIAO_HOAN', 'CHO_TRA_HANG', 'DANG_TRA_HANG', 'DA_TRA_HANG',
      }.contains(status)) {
        failed++;
      } else if (const {
        'DA_LAY_HANG', 'DA_XEP_HANG', 'DANG_VAN_CHUYEN', 'GIAO_CHO_SHIPPER', 'DANG_GIAO_HANG',
      }.contains(status)) {
        delivering++;
      } else {
        // Includes warehouse states and future/unknown states awaiting handling.
        // No valid order silently disappears from the chart's total.
        waiting++;
      }
    }
    return AdminOrderStatusSummary._(waiting: waiting, delivering: delivering,
      delivered: delivered, failed: failed);
  }
}
