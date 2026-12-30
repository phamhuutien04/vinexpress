import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/utils/ai_shipping_quote_intent.dart';

void main() {
  test(
    'recognizes fresh from-here and explicit route estimates, not formula/tracking',
    () {
      for (final text in [
        'Từ đây đến Phường Thủ Dầu Một phí bao nhiêu?',
        'tu day den 12 Nguyen Hue 2 kg gia bao nhieu',
        'Tính phí từ Sài Gòn đến Đà Nẵng',
        'Vị trí hiện tại đến Phường Sài Gòn phí bao nhiêu?',
        'Tính cước theo địa chỉ mới',
      ]) {
        expect(shouldOpenAiShippingQuote(text), isTrue, reason: text);
      }
      for (final text in [
        'Cách tính phí vận chuyển?',
        'Đơn nào đang chờ lấy?',
        'Đơn của tôi lấy từ đây đã giao chưa?',
        'Liên Quân là game gì?',
      ]) {
        expect(shouldOpenAiShippingQuote(text), isFalse, reason: text);
      }
    },
  );

  test('draft only uses the current message and never invents weight', () {
    final draft = AiShippingQuoteDraft.fromMessage(
      'Từ đây đến 12 Nguyễn Huệ, Phường Sài Gòn phí bao nhiêu? 2 kg',
    );
    expect(draft.useCurrentLocation, isTrue);
    expect(draft.senderAddress, isEmpty);
    expect(draft.receiverAddress, '12 Nguyễn Huệ, Phường Sài Gòn');
    expect(draft.weight, '2');
    final current = AiShippingQuoteDraft.fromMessage(
      'Vị trí hiện tại đến Phường Sài Gòn phí bao nhiêu?',
    );
    expect(current.useCurrentLocation, isTrue);
    expect(current.receiverAddress, 'Phường Sài Gòn');
    expect(
      AiShippingQuoteDraft.fromMessage('Từ đây đến Phường Thủ Dầu Một').weight,
      isEmpty,
    );
    expect(
      AiShippingQuoteDraft.fromMessage('Từ đây đến đâu?').receiverAddress,
      isEmpty,
    );
    final manual = AiShippingQuoteDraft.fromMessage(
      'Tính phí từ Kho Sài Gòn đến Kho Đà Nẵng 1,5 kg',
    );
    expect(manual.useCurrentLocation, isFalse);
    expect(manual.senderAddress, 'Kho Sài Gòn');
    expect(manual.receiverAddress, 'Kho Đà Nẵng');
    expect(manual.weight, '1.5');
  });
}
