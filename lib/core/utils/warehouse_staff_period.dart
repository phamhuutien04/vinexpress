enum WarehouseStaffPeriod { day, week, month }

({DateTime from, DateTime until}) warehouseStaffPeriodBounds(
  DateTime anchor,
  WarehouseStaffPeriod period,
) {
  final date = DateTime(anchor.year, anchor.month, anchor.day);
  return switch (period) {
    WarehouseStaffPeriod.day => (
      from: date,
      until: DateTime(date.year, date.month, date.day + 1),
    ),
    WarehouseStaffPeriod.week => (
      from: DateTime(date.year, date.month, date.day - date.weekday + 1),
      until: DateTime(date.year, date.month, date.day - date.weekday + 8),
    ),
    WarehouseStaffPeriod.month => (
      from: DateTime(date.year, date.month),
      until: DateTime(date.year, date.month + 1),
    ),
  };
}

DateTime shiftWarehouseStaffPeriod(
  DateTime anchor,
  WarehouseStaffPeriod period,
  int direction,
) {
  final from = warehouseStaffPeriodBounds(anchor, period).from;
  return switch (period) {
    WarehouseStaffPeriod.day => DateTime(
      from.year,
      from.month,
      from.day + direction,
    ),
    WarehouseStaffPeriod.week => DateTime(
      from.year,
      from.month,
      from.day + 7 * direction,
    ),
    WarehouseStaffPeriod.month => DateTime(from.year, from.month + direction),
  };
}
