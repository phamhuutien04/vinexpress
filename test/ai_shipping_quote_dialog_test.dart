import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/utils/ai_shipping_quote_intent.dart';
import 'package:vinexpress/screens/customer/customer_ai_assistant_screen.dart';
import 'package:vinexpress/screens/customer/widgets/ai_shipping_quote_dialog.dart';
import 'package:vinexpress/services/ai_assistant_service.dart';
import 'package:vinexpress/services/order_service.dart';

class _Quotes extends OrderService {
  final requests = <Map<String, dynamic>>[];
  @override
  Future<OrderQuote> calculateFreshShippingQuote({
    required String senderAddress,
    required String receiverAddress,
    required double weight,
    double? senderLatitude,
    double? senderLongitude,
  }) async {
    requests.add({
      'sender': senderAddress,
      'receiver': receiverAddress,
      'weight': weight,
      'lat': senderLatitude,
      'lng': senderLongitude,
    });
    return const OrderQuote(
      distanceKm: 12,
      shippingFee: 66000,
      vehicle: 'XE_MAY',
    );
  }
}

class _Chat extends AiAssistantService {
  int asks = 0;
  List<AiChatMessage> saved = [];
  @override
  Future<List<AiChatMessage>> loadHistory() async => [
    AiChatMessage(
      role: 'assistant',
      content: 'Giá cũ 50.000đ, điểm lấy cũ trong hồ sơ.',
      timestamp: DateTime(2026),
    ),
  ];
  @override
  Future<void> saveHistory(List<AiChatMessage> messages) async {
    saved = List.of(messages);
  }

  @override
  Future<String> ask(List<AiChatMessage> conversation) async {
    asks++;
    return 'Do not ask the model for live GPS quotes';
  }
}

void main() {
  for (final size in [const Size(320, 800), const Size(1280, 900)]) {
    testWidgets(
      'quote reads GPS on confirmation only and records calculated price at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final service = _Quotes();
        var reads = 0;
        String? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showDialog<String>(
                      context: context,
                      builder: (_) => AiShippingQuoteDialog(
                        draft: const AiShippingQuoteDraft(
                          useCurrentLocation: true,
                          receiverAddress: '12 Nguyễn Huệ, Phường Sài Gòn',
                          weight: '2',
                        ),
                        service: service,
                        readLocation: () async {
                          reads++;
                          return (latitude: 10.123456, longitude: 106.987654);
                        },
                      ),
                    );
                  },
                  child: const Text('Mở'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mở'));
        await tester.pumpAndSettle();
        expect(reads, 0);
        await tester.ensureVisible(find.text('Tính cước mới'));
        await tester.tap(find.text('Tính cước mới'));
        await tester.pumpAndSettle();
        expect(reads, 1);
        expect(service.requests.single['lat'], 10.123456);
        expect(service.requests.single['lng'], 106.987654);
        expect(service.requests.single['weight'], 2);
        expect(result, contains('66.000đ'));
        expect(result, contains('12 Nguyễn Huệ'));
        expect(result, contains('Vị trí hiện tại vừa lấy'));
        expect(
          result,
          isNot(contains('106.987654')),
          reason: 'Precise GPS is not copied into AI conversation/history',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('missing weight cannot trigger location lookup or assume 1 kg', (
    tester,
  ) async {
    var reads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AiShippingQuoteDialog(
          draft: const AiShippingQuoteDraft(
            useCurrentLocation: true,
            receiverAddress: 'Điểm giao mới',
          ),
          service: _Quotes(),
          readLocation: () async {
            reads++;
            return (latitude: 10.0, longitude: 106.0);
          },
        ),
      ),
    );
    await tester.tap(find.text('Tính cước mới'));
    await tester.pumpAndSettle();
    expect(reads, 0);
    expect(find.text('Nhập khối lượng lớn hơn 0'), findsOneWidget);
  });

  testWidgets(
    'denied GPS shows explicit error instead of using old/default address',
    (tester) async {
      final service = _Quotes();
      await tester.pumpWidget(
        MaterialApp(
          home: AiShippingQuoteDialog(
            draft: const AiShippingQuoteDraft(
              useCurrentLocation: true,
              receiverAddress: 'Điểm giao mới',
              weight: '2',
            ),
            service: service,
            readLocation: () async =>
                throw const QuoteLocationException('Chưa có quyền lấy vị trí.'),
          ),
        ),
      );
      await tester.tap(find.text('Tính cước mới'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có quyền lấy vị trí.'), findsOneWidget);
      expect(service.requests, isEmpty);
    },
  );

  testWidgets(
    'from-here chat opens fresh quote without calling AI or forwarding GPS',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final quotes = _Quotes();
      final chat = _Chat();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerAiAssistantScreen(
            service: chat,
            quoteService: quotes,
            readQuoteLocation: () async =>
                (latitude: 10.123456, longitude: 106.987654),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Từ đây đến 12 Nguyễn Huệ, Phường Sài Gòn phí bao nhiêu? 2 kg',
      );
      await tester.tap(find.byIcon(Icons.send_rounded));
      // The typing indicator remains animated behind the modal until it closes.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AiShippingQuoteDialog), findsOneWidget);
      expect(quotes.requests, isEmpty);
      await tester.tap(find.text('Tính cước mới'));
      await tester.pumpAndSettle();
      expect(
        quotes.requests.single['receiver'],
        '12 Nguyễn Huệ, Phường Sài Gòn',
      );
      expect(chat.asks, 0);
      expect(chat.saved.last.content, contains('66.000đ'));
      expect(chat.saved.last.content, isNot(contains('Giá cũ')));
      expect(chat.saved.last.content, isNot(contains('106.987654')));
      expect(tester.takeException(), isNull);
    },
  );
}
