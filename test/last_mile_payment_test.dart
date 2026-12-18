import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/services/last_mile_staff_service.dart';
import 'package:vinexpress/widgets/last_mile_payment_banner.dart';

void main() {
  group('LastMilePaymentInfo', () {
    test('pickup cash non-COD collects shipping fee after voucher', () {
      final info = LastMilePaymentInfo.fromOrder(
        {
          'phi_van_chuyen': 23000,
          'tien_giam_voucher': 10000,
          'ma_voucher': 'XANH10',
          'cod': 0,
          'can_nang': 2,
          'phuong_thuc_thanh_toan': 'TIEN_MAT',
          'trang_thai_thanh_toan': 'CHUA_THANH_TOAN',
        },
        isDelivery: false,
      );

      expect(info.hasData, isTrue);
      expect(info.mustCollectCash, isTrue);
      expect(info.amountToCollect, 23000);
      expect(info.originalFee, 33000);
      expect(info.hasVoucher, isTrue);
    });

    test('pickup wallet order collects 0đ', () {
      final info = LastMilePaymentInfo.fromOrder(
        {
          'phi_van_chuyen': 33000,
          'cod': 0,
          'phuong_thuc_thanh_toan': 'VI',
          'trang_thai_thanh_toan': 'DA_THANH_TOAN',
        },
        isDelivery: false,
      );

      expect(info.hasData, isTrue);
      expect(info.mustCollectCash, isFalse);
      expect(info.amountToCollect, 0);
      expect(info.amountCollectedAtPickup, 0);
    });

    test('pickup COD order collects 0đ at sender side', () {
      final info = LastMilePaymentInfo.fromOrder(
        {
          'phi_van_chuyen': 33000,
          'cod': 250000,
          'phuong_thuc_thanh_toan': 'TIEN_MAT',
          'trang_thai_thanh_toan': 'CHUA_THANH_TOAN',
        },
        isDelivery: false,
      );

      expect(info.mustCollectCash, isFalse);
      expect(info.amountToCollect, 0);
      expect(info.cod, 250000);
    });

    test('pickup history tracks cash collected for warehouse handover', () {
      final info = LastMilePaymentInfo.fromOrder(
        {
          'phi_van_chuyen': 36000,
          'cod': 0,
          'phuong_thuc_thanh_toan': 'TIEN_MAT',
          'trang_thai_thanh_toan': 'DA_THANH_TOAN',
        },
        isDelivery: false,
      );

      expect(info.amountCollectedAtPickup, 36000);
    });

    test('delivery collects COD amount only', () {
      final codInfo = LastMilePaymentInfo.fromOrder(
        {
          'phi_van_chuyen': 33000,
          'cod': 180000,
          'phuong_thuc_thanh_toan': 'TIEN_MAT',
          'trang_thai_thanh_toan': 'CHUA_THANH_TOAN',
        },
        isDelivery: true,
      );
      expect(codInfo.amountToCollect, 180000);

      final noCodInfo = LastMilePaymentInfo.fromOrder(
        {
          'phi_van_chuyen': 33000,
          'cod': 0,
          'phuong_thuc_thanh_toan': 'VI',
          'trang_thai_thanh_toan': 'DA_THANH_TOAN',
        },
        isDelivery: true,
      );
      expect(noCodInfo.amountToCollect, 0);
    });

    test('handles legacy rows missing payment columns gracefully', () {
      final info = LastMilePaymentInfo.fromOrder(
        {'id': 1, 'ma_van_don': 'VEX123'},
        isDelivery: false,
      );
      expect(info.hasData, isFalse);
      expect(info.amountToCollect, 0);
    });
  });

  testWidgets('LastMilePaymentBanner renders cleanly at 320px width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final info = LastMilePaymentInfo.fromOrder(
      {
        'phi_van_chuyen': 23000,
        'tien_giam_voucher': 10000,
        'ma_voucher': 'XANH10',
        'cod': 0,
        'can_nang': 2.5,
        'phuong_thuc_thanh_toan': 'TIEN_MAT',
        'trang_thai_thanh_toan': 'CHUA_THANH_TOAN',
      },
      isDelivery: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                LastMilePaymentBanner(
                  info: info,
                  warehouseName: 'Kho trung tâm Thủ Đức',
                ),
                const SizedBox(height: 12),
                LastMilePaymentBanner(
                  info: info,
                  warehouseName: 'Kho trung tâm Thủ Đức',
                  compact: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Thu tiền mặt từ người gửi'), findsOneWidget);
    expect(find.text('23.000đ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
