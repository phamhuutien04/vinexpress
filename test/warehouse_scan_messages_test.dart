import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/utils/warehouse_scan_messages.dart';

void main() {
  test('return load and inbound messages explicitly identify return parcels', () {
    expect(warehouseScanSuccessMessage('DA_XEP_KIEN_HOAN'), startsWith('Đơn hoàn'));
    expect(warehouseScanSuccessMessage('DA_NHAP_KIEN_HOAN'), startsWith('Đơn hoàn'));
    expect(warehouseScanSuccessMessage('DA_XEP_HANG'), 'Đã xếp kiện lên xe');
  });
  test('return route rejection is labeled without changing unrelated errors', () {
    expect(warehouseScanErrorMessage('Tuyến xe không qua kho gửi hoặc kho trung tâm phía gửi'),
      startsWith('Đơn hoàn:'));
    expect(warehouseScanErrorMessage('Xe đã niêm phong'), 'Xe đã niêm phong');
  });
}
