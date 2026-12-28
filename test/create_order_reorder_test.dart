import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/theme/app_theme.dart';
import 'package:vinexpress/screens/customer/create_order_screen.dart';
import 'package:vinexpress/services/customer_auth_service.dart';
import 'package:vinexpress/services/order_service.dart';

class _OrderServiceFake extends OrderService {
  int quotes = 0;
  int creates = 0;
  double? quotedWeight;
  String? quotedSender;
  String? quotedReceiver;
  double? submittedItemValue;
  double? submittedCod;
  String? submittedNote;

  @override
  Future<OrderQuote> calculateShippingQuote({
    required String senderAddress, required String receiverAddress,
    double weight = 0, double? senderLatitude, double? senderLongitude,
  }) async {
    quotes++;
    quotedWeight = weight;
    quotedSender = senderAddress;
    quotedReceiver = receiverAddress;
    return const OrderQuote(distanceKm: 12, shippingFee: 81000, vehicle: 'XE_MAY');
  }

  @override
  Future<Map<String, dynamic>> createOrder({
    required String senderName, required String senderPhone,
    required String senderAddress, required String receiverName,
    required String receiverPhone, required String receiverAddress,
    required double weight, required double itemValue,
    required double shippingFee, required double cod,
    required String paymentMethod, double? senderLatitude,
    double? senderLongitude, String? note,
  }) async {
    creates++;
    submittedItemValue = itemValue;
    submittedCod = cod;
    submittedNote = note;
    // Stop before the success sheet: no network or real order in a widget test.
    throw const OrderServiceException('Kiểm thử gửi đơn');
  }
}

void main() {
  const previous = <String, dynamic>{
    'id': 123, 'ma_van_don': 'OLD123', 'trang_thai': 'DA_HUY',
    'nguoi_gui_ten': 'Người gửi cũ', 'nguoi_gui_sdt': '0900000001',
    'nguoi_gui_dia_chi': '300/30 Phú Lợi, Xã Phú Nghĩa, Đồng Nai',
    'nguoi_nhan_ten': 'Người nhận cũ', 'nguoi_nhan_sdt': '0900000002',
    'nguoi_nhan_dia_chi': '30/4, Phường Phú Lợi, Hồ Chí Minh',
    'can_nang': 7, 'cod': 150000, 'gia_tri_hang': 800000,
    'phi_van_chuyen': 4750, 'ghi_chu': 'Gọi trước khi đến',
    'phuong_thuc_thanh_toan': 'TIEN_MAT',
    'ma_voucher': 'OLDVOUCHER', 'tien_giam_voucher': 1000,
  };
  setUp(() {
    CustomerAuthService.currentCustomer = {
      'ho_ten': 'Hồ sơ hiện tại', 'so_dien_thoai': '0900999999',
      'dia_chi': 'Địa chỉ hồ sơ',
    };
  });
  tearDown(() => CustomerAuthService.currentCustomer = null);

  List<String> values(WidgetTester tester) => tester
      .widgetList<EditableText>(find.byType(EditableText))
      .map((field) => field.controller.text).toList();

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('reorder prefills complete form and recalculates at $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final service = _OrderServiceFake();
      await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme,
        home: CreateOrderScreen(initialOrder: previous, orderService: service)));
      await tester.pumpAndSettle();
      expect(values(tester), containsAll([
        'Người gửi cũ', '0900000001', previous['nguoi_gui_dia_chi'],
        'Người nhận cũ', '0900000002', previous['nguoi_nhan_dia_chi'],
        '7.0', '150.000', 'Gọi trước khi đến',
      ]));
      expect(find.text('Giá trị hàng (đ)'), findsNothing);
      expect(values(tester), isNot(contains('800000')));
      expect(values(tester), isNot(contains('OLDVOUCHER')));
      expect(service.quotedSender, previous['nguoi_gui_dia_chi']);
      expect(service.quotedReceiver, previous['nguoi_nhan_dia_chi']);
      expect(service.quotedWeight, 7);
      expect(service.quotes, 1);
      expect(service.creates, 0, reason: 'Reorder opens an editable draft, not an automatic purchase');
      expect(find.text('81.000đ'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Tạo đơn'));
      await tester.pumpAndSettle();
      expect(service.creates, 1);
      expect(service.submittedItemValue, 0);
      expect(service.submittedCod, 150000);
      expect(service.submittedNote, 'Gọi trước khi đến');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 7));
    });
  }

  testWidgets('system cancellation reason is not copied to new driver note', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme,
      home: CreateOrderScreen(initialOrder: {
        ...previous, 'cod': 0, 'ghi_chu': 'Hệ thống hủy: không tìm thấy shipper',
      }, orderService: _OrderServiceFake())));
    await tester.pumpAndSettle();
    expect(values(tester).where((value) => value.contains('Hệ thống hủy')), isEmpty);
    expect(find.text('Số tiền cần thu hộ (đ)'), findsNothing);
  });
}
