import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/services/customer_auth_service.dart';
import 'package:vinexpress/widgets/account_avatar.dart';

void main() {
  testWidgets('sidebar avatar uses shared profile without an edit button', (tester) async {
    CustomerAuthService.currentEmployee = {'ho_ten': 'Lý Gia Kiệt', 'avt': ''};
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: AccountAvatar(size: 50, editable: false, fallbackText: 'LG')),
    ));
    expect(find.text('LG'), findsOneWidget);
    expect(find.byIcon(Icons.camera_alt), findsNothing);
    expect(tester.widget<InkWell>(find.byType(InkWell)).onTap, isNull);
    expect(tester.takeException(), isNull);
  });
  tearDown(() {
    CustomerAuthService.currentCustomer = null;
    CustomerAuthService.currentEmployee = null;
  });
  for (final size in [56.0, 60.0, 64.0]) {
    testWidgets('avatar $size has tappable editor and fallback without photo', (tester) async {
      CustomerAuthService.currentCustomer = {'ho_ten': 'Khách hàng', 'avt': ''};
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AccountAvatar(size: size))));
      expect(find.byTooltip('Bấm để đổi ảnh đại diện'), findsOneWidget);
      expect(find.byIcon(Icons.person), findsOneWidget);
      expect(find.byIcon(Icons.camera_alt), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(tester.getSize(find.byType(AccountAvatar)), Size.square(size));
      expect(tester.widget<InkWell>(find.byType(InkWell)).onTap, isNotNull);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('all employee roles can access avatar editor', (tester) async {
    for (final role in [
      'ADMIN', 'SHIPPER', 'QUAN_LY_KHO', 'NHAN_VIEN_KHO',
      'NHAN_VIEN_LAY_HANG', 'NHAN_VIEN_GIAO_HANG', 'VAN_CHUYEN',
    ]) {
      CustomerAuthService.currentEmployee = {'vai_tro': role, 'avt': ''};
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(role), home: const Scaffold(body: AccountAvatar()),
      ));
      expect(find.byTooltip('Bấm để đổi ảnh đại diện'), findsOneWidget);
      expect(tester.widget<InkWell>(find.byType(InkWell)).onTap, isNotNull);
      expect(tester.takeException(), isNull);
    }
  });
}
