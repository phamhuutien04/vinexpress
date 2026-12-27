import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/services/last_mile_staff_service.dart';
import 'package:vinexpress/widgets/last_mile_payment_banner.dart';

void main() {
  for (final delivery in [true, false]) {
    testWidgets('shipping fee visibility for delivery=$delivery', (tester) async {
      final info = LastMilePaymentInfo.fromOrder({
        'phi_van_chuyen': 39000,
        'cod': 20000,
        'can_nang': 3,
        'ma_voucher': 'TEST',
        'tien_giam_voucher': 1000,
        'phuong_thuc_thanh_toan': 'TIEN_MAT',
      }, isDelivery: delivery);
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: LastMilePaymentBanner(info: info, warehouseName: 'Kho'),
      )));
      expect(find.textContaining('Phí ship:'), delivery ? findsNothing : findsOneWidget);
      expect(find.textContaining('Voucher TEST'), delivery ? findsNothing : findsOneWidget);
      expect(find.text('COD: 20.000đ'), findsOneWidget);
      expect(find.text('3 kg'), findsOneWidget);
      if (delivery) {
        expect(find.text('Thu tiền COD từ người nhận'), findsOneWidget);
        expect(find.text('20.000đ'), findsOneWidget);
      }
    });
  }
}
