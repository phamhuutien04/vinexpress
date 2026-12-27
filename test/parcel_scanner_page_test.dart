import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vinexpress/widgets/parcel_scanner_page.dart';

void main() {
  Future<void> detect(WidgetTester tester, String code) async {
    tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
      BarcodeCapture(barcodes: [Barcode(rawValue: code)]),
    );
    await tester.pump();
  }

  testWidgets('saves multiple parcels without leaving and ignores saved codes', (tester) async {
    final received = <String>[];
    await tester.pumpWidget(MaterialApp(home: ParcelScannerPage(
      onScanCode: (code) async {
        received.add(code);
        return 'Đã nhận kiện';
      },
    )));
    await detect(tester, 'VEX1');
    await detect(tester, 'VEX1');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2600)));
    await detect(tester, 'VEX1');
    expect(find.textContaining('Kiện đã nhận trước đó'), findsOneWidget);
    expect(find.text('Lưu ngay • Đã quét 1 kiện'), findsOneWidget);
    await detect(tester, 'VEX2');
    expect(received, ['VEX1', 'VEX2']);
    expect(find.text('Lưu ngay • Đã quét 2 kiện'), findsOneWidget);
    expect(find.byType(MobileScanner), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('serializes saves and allows scanning after an error', (tester) async {
    final pending = Completer<String>();
    var calls = 0;
    await tester.pumpWidget(MaterialApp(home: ParcelScannerPage(
      onScanCode: (_) {
        calls++;
        if (calls == 1) return pending.future;
        return Future.value('Đã nhận kiện');
      },
    )));
    await detect(tester, 'BAD');
    await detect(tester, 'VEX2');
    expect(calls, 1);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Xong')).onPressed, isNull);
    pending.completeError(const PostgrestException(message: 'Kiện không thuộc kho'));
    await tester.pump();
    expect(find.text('Kiện không thuộc kho'), findsOneWidget);
    expect(find.textContaining('PostgrestException'), findsNothing);
    await detect(tester, 'VEX2');
    expect(calls, 2);
    expect(find.text('Lưu ngay • Đã quét 1 kiện'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
