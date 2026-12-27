import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/screens/admin/widgets/admin_change_password_dialog.dart';
import 'package:vinexpress/services/password_change_attributes.dart';

void main() {
  test('current password is sent to Auth, never stored as metadata', () {
    final attributes = PasswordChangeAttributes(currentPassword: 'test-old-password', newPassword: 'test-new-password');
    expect(attributes.toJson(), {'password': 'test-new-password', 'current_password': 'test-old-password'});
    expect(attributes.toJson().containsKey('data'), isFalse);
  });

  Future<void> open(WidgetTester tester, Future<void> Function(String, String) submit) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () => showDialog<bool>(context: context, builder: (_) => AdminChangePasswordDialog(onSubmit: submit)),
      child: const Text('Mở'),
    )))));
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String current, String next, String confirm) async {
    for (final entry in [current, next, confirm].asMap().entries) {
      final field = find.byType(TextFormField).at(entry.key);
      await tester.ensureVisible(field);
      await tester.enterText(field, entry.value);
    }
    await tester.ensureVisible(find.text('Xác nhận đổi mật khẩu'));
    await tester.tap(find.text('Xác nhận đổi mật khẩu'));
    await tester.pumpAndSettle();
  }

  testWidgets('required and mismatched inputs do not submit', (tester) async {
    var calls = 0;
    await open(tester, (_, _) async { calls++; });
    await enter(tester, '', '', '');
    expect(find.text('Vui lòng nhập mật khẩu hiện tại.'), findsOneWidget);
    expect(calls, 0);
    await enter(tester, 'old-password', 'new-password', 'different');
    expect(find.text('Mật khẩu xác nhận chưa khớp.'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('wrong current password leaves dialog open with a clear error', (tester) async {
    await open(tester, (_, _) async => throw const AuthException('Invalid credentials', code: 'invalid_credentials'));
    expect(tester.widgetList<TextField>(find.byType(TextField)).every((field) => field.obscureText), isTrue);
    await enter(tester, 'wrong-password', 'new-password', 'new-password');
    expect(find.text('Mật khẩu hiện tại không đúng. Vui lòng kiểm tra lại.'), findsOneWidget);
    expect(find.byType(AdminChangePasswordDialog), findsOneWidget);
  });

  testWidgets('valid form fits narrow screen and closes only after success', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? submittedOld;
    String? submittedNew;
    await open(tester, (current, next) async { submittedOld = current; submittedNew = next; });
    await enter(tester, 'old-password', 'new-password', 'new-password');
    expect(submittedOld, 'old-password');
    expect(submittedNew, 'new-password');
    expect(find.byType(AdminChangePasswordDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
