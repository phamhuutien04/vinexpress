String _plain(String value) {
  const from =
      'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  const to =
      'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  var text = value.toLowerCase();
  for (var i = 0; i < from.length; i++) {
    text = text.replaceAll(from[i], to[i]);
  }
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool shouldOpenAiShippingQuote(String text) {
  final value = _plain(text);
  if (value == 'tinh cuoc theo dia chi moi') return true;
  final route =
      RegExp(r'\btu\b.+\b(den|toi|qua|ve)\b').hasMatch(value) ||
      RegExp(
        r'\b(vi tri hien tai|cho toi|cho minh|o day)\b.+\b(den|toi|qua|ve)\b',
      ).hasMatch(value);
  return route &&
      (RegExp(r'\b(phi|cuoc|gia|bao nhieu|km|kg)\b').hasMatch(value) ||
          value.startsWith('tu day '));
}

class AiShippingQuoteDraft {
  const AiShippingQuoteDraft({
    this.useCurrentLocation = false,
    this.senderAddress = '',
    this.receiverAddress = '',
    this.weight = '',
  });
  final bool useCurrentLocation;
  final String senderAddress;
  final String receiverAddress;
  final String weight;

  factory AiShippingQuoteDraft.fromMessage(String text) {
    final route =
        RegExp(
          r'(?:từ|tu)\s+(.+?)\s+(?:đến|den|tới|toi|qua|về|ve)\s+(.+)',
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'(vị trí hiện tại|vi tri hien tai|chỗ tôi|cho toi|chỗ mình|cho minh|ở đây|o day)\s+(?:đến|den|tới|toi|qua|về|ve)\s+(.+)',
          caseSensitive: false,
        ).firstMatch(text);
    final origin = route?.group(1)?.trim() ?? '';
    var destination = route?.group(2)?.trim() ?? '';
    final current = RegExp(
      r'\b(tu day|vi tri hien tai|cho toi|cho minh|o day)\b',
    ).hasMatch(_plain(text));
    destination = destination.replaceFirst(
      RegExp(
        r'\s+(?:(?:phí|phi|cước|cuoc|giá|gia)\s+)?(?:bao nhiêu|bao nhieu|hết bao nhiêu|het bao nhieu|thế nào|the nao).*$',
        caseSensitive: false,
      ),
      '',
    );
    final weight =
        RegExp(
          r'(\d+(?:[.,]\d+)?)\s*kg\b',
          caseSensitive: false,
        ).firstMatch(text)?.group(1) ??
        '';
    destination = destination.replaceFirst(
      RegExp(
        r'[,;\s]+(?:(?:hàng|hang|nặng|nang)\s+)?\d+(?:[.,]\d+)?\s*kg\b.*$',
        caseSensitive: false,
      ),
      '',
    );
    destination = destination.replaceAll(RegExp(r'[?.!]+$'), '').trim();
    if (['dau', 'cho nao'].contains(_plain(destination))) destination = '';
    return AiShippingQuoteDraft(
      useCurrentLocation: current,
      senderAddress: current ? '' : origin,
      receiverAddress: destination,
      weight: weight.replaceAll(',', '.'),
    );
  }
}
