import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/constants/app_colors.dart';
import 'package:vinexpress/widgets/app_snack_bar.dart';

void main() {
  test('all notification call sites use the shared card and no demo remains', () {
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final source = file.readAsStringSync();
      expect(RegExp(r'\bSnackBar\(').hasMatch(source), isFalse, reason: file.path);
      expect(source.contains('Xem thử thông báo'), isFalse, reason: file.path);
      expect(source.contains('Xem thử cảnh báo lỗi'), isFalse, reason: file.path);
    }
  });

  test('normal and error notices retain 4s/6s default durations', () {
    expect(AppSnackBar(content: const Text('Thông tin')).duration, const Duration(seconds: 4));
    expect(AppSnackBar(content: const Text('Lỗi'), error: true).duration, const Duration(seconds: 6));
    expect(AppSnackBar(content: const Text('Lỗi cũ'), backgroundColor: AppColors.error).duration, const Duration(seconds: 6));
    expect(AppSnackBar(content: const Text('Sao chép'), duration: const Duration(seconds: 2)).duration, const Duration(seconds: 2));
  });

  for (final width in [320.0, 1200.0]) {
    for (final message in [
      'Email hoặc mật khẩu không đúng.',
      'Không thể kết nối đến máy chủ. Vui lòng kiểm tra mạng rồi thử đăng nhập lại.',
    ]) {
      testWidgets('notice icon, message and close are centered at $width: $message', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
          builder: (context) => TextButton(
            onPressed: () => AppNotice.show(context,
              AppSnackBar(content: Text(message), error: true)),
            child: const Text('Hiện'),
          ),
        ))));
        await tester.tap(find.text('Hiện'));
        await tester.pumpAndSettle();
        final icon = find.byIcon(Icons.error_outline_rounded);
        final close = find.byTooltip('Đóng thông báo');
        final box = find.ancestor(of: icon, matching: find.byType(Container)).first;
        expect(tester.getSize(box), const Size(40, 40));
        expect(tester.getCenter(icon).dy, closeTo(tester.getCenter(close).dy, 0.5));
        expect(tester.getCenter(find.text(message)).dy,
          closeTo(tester.getCenter(icon).dy, 0.5));
        expect(tester.takeException(), isNull);
        await tester.tap(close);
        await tester.pumpAndSettle();
      });
    }
  }

  for (final size in [const Size(320, 800), const Size(1200, 800)]) {
    testWidgets('shared card keeps text, close and action at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var acted = false;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(
          content: const Text('Thông báo mẫu dài để kiểm tra bố cục trên điện thoại và máy tính.'),
          backgroundColor: AppColors.error,
          action: SnackBarAction(label: 'Thử lại', onPressed: () => acted = true),
        )),
        child: const Text('Hiện'),
      )))));
      await tester.tap(find.text('Hiện'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(find.byTooltip('Đóng thông báo'), findsOneWidget);
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(acted, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
