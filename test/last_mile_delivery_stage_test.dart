import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/utils/last_mile_delivery_stage.dart';

void main() {
  test('received orders are not mixed with deliveries in progress', () {
    final received = {'trang_thai': 'GIAO_CHO_SHIPPER'};
    final delivering = {'trang_thai': 'DANG_GIAO_HANG'};
    expect(matchesLastMileDeliveryStage(received, delivering: false), isTrue);
    expect(matchesLastMileDeliveryStage(received, delivering: true), isFalse);
    expect(matchesLastMileDeliveryStage(delivering, delivering: true), isTrue);
    expect(matchesLastMileDeliveryStage(delivering, delivering: false), isFalse);
    expect(matchesLastMileDeliveryStage({'trang_thai': 'DEN_KHO_DICH'}, delivering: false), isTrue);
  });
  test('finished, failed and returned orders do not enter either active-delivery group', () {
    for (final status in ['DA_GIAO_HANG', 'GIAO_HANG_THAT_BAI', 'HOAN_HANG', 'DA_HUY']) {
      expect(matchesLastMileDeliveryStage({'trang_thai': status}, delivering: false), isFalse);
      expect(matchesLastMileDeliveryStage({'trang_thai': status}, delivering: true), isFalse);
    }
  });
}
