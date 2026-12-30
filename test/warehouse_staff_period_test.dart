import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/utils/warehouse_staff_period.dart';

void main() {
  test('day uses midnight and exclusive next day', () {
    final r = warehouseStaffPeriodBounds(
      DateTime(2026, 12, 31, 23, 59),
      WarehouseStaffPeriod.day,
    );
    expect(r.from, DateTime(2026, 12, 31));
    expect(r.until, DateTime(2027));
  });
  test('week starts Monday and crosses month/year correctly', () {
    final r = warehouseStaffPeriodBounds(
      DateTime(2026, 1, 1),
      WarehouseStaffPeriod.week,
    );
    expect(r.from, DateTime(2025, 12, 29));
    expect(r.until, DateTime(2026, 1, 5));
    expect(
      warehouseStaffPeriodBounds(
        DateTime(2026, 1, 4),
        WarehouseStaffPeriod.week,
      ),
      r,
    );
  });
  test('calendar month handles leap year and shifting from month end', () {
    final r = warehouseStaffPeriodBounds(
      DateTime(2024, 2, 29),
      WarehouseStaffPeriod.month,
    );
    expect(r.from, DateTime(2024, 2));
    expect(r.until, DateTime(2024, 3));
    expect(
      shiftWarehouseStaffPeriod(
        DateTime(2026, 1, 31),
        WarehouseStaffPeriod.month,
        1,
      ),
      DateTime(2026, 2),
    );
    expect(
      shiftWarehouseStaffPeriod(
        DateTime(2026, 1, 1),
        WarehouseStaffPeriod.week,
        -1,
      ),
      DateTime(2025, 12, 22),
    );
  });
}
