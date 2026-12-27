import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/admin/widgets/admin_authenticator_enrollment_dialog.dart';

void main() {
  const testUri = 'otpauth://totp/VinExpress:test?secret=JBSWY3DPEHPK3PXP&issuer=VinExpress';
  Future<void> open(WidgetTester tester, {
    required Future<void> Function(String) verify,
    required Future<bool> Function() cancel,
  }) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => Column(children: [
      const Text('Trang bảo mật nền'),
      TextButton(onPressed: () => showDialog<bool>(context: context, barrierDismissible: false,
        builder: (_) => AdminAuthenticatorEnrollmentDialog(uri: testUri, onVerify: verify, onCancel: cancel)),
        child: const Text('Thiết lập')),
    ])))));
    await tester.tap(find.text('Thiết lập'));
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(320, 800), const Size(1280, 900)]) {
    testWidgets('modal preserves background and cancels without a code at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var cancelled = 0;
      var verified = 0;
      await open(tester, verify: (_) async { verified++; }, cancel: () async { cancelled++; return false; });
      expect(find.text('Trang bảo mật nền', skipOffstage: false), findsOneWidget);
      expect(find.byType(ModalBarrier), findsWidgets);
      expect(tester.widget<FilledButton>(find.byWidgetPredicate((widget) => widget is FilledButton)).onPressed, isNull);
      await tester.ensureVisible(find.text('Hủy thiết lập'));
      await tester.tap(find.text('Hủy thiết lập'));
      await tester.pumpAndSettle();
      expect(cancelled, 1);
      expect(verified, 0);
      expect(find.byType(AdminAuthenticatorEnrollmentDialog), findsNothing);
      expect(find.text('Trang bảo mật nền'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty and partial codes cannot verify; six digits can', (tester) async {
    String? submitted;
    await open(tester, verify: (code) async { submitted = code; }, cancel: () async => false);
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, '123');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byWidgetPredicate((widget) => widget is FilledButton)).onPressed, isNull);
    expect(submitted, isNull);
    await tester.enterText(field, '123456');
    await tester.pump();
    await tester.ensureVisible(find.text('Xác nhận và bật bảo vệ'));
    await tester.tap(find.text('Xác nhận và bật bảo vệ'));
    await tester.pumpAndSettle();
    expect(submitted, '123456');
    expect(find.byType(AdminAuthenticatorEnrollmentDialog), findsNothing);
  });

  testWidgets('failed cancel keeps dialog open and allows retry', (tester) async {
    var attempts = 0;
    await open(tester, verify: (_) async {}, cancel: () async {
      if (attempts++ == 0) throw Exception('test network failure');
      return false;
    });
    await tester.ensureVisible(find.text('Hủy thiết lập'));
    await tester.tap(find.text('Hủy thiết lập'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa hủy được thiết lập. Kiểm tra kết nối rồi bấm hủy lại.'), findsOneWidget);
    expect(find.byType(AdminAuthenticatorEnrollmentDialog), findsOneWidget);
    await tester.ensureVisible(find.text('Hủy thiết lập'));
    await tester.tap(find.text('Hủy thiết lập'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminAuthenticatorEnrollmentDialog), findsNothing);
  });
}
