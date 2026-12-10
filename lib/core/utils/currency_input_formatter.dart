import 'package:flutter/services.dart';

/// Định dạng số tiền VNĐ theo dấu chấm ngăn cách hàng nghìn (VD: 150.000)
/// với tốc độ cao, không dùng RegExp nặng và giữ đúng vị trí con trỏ trên Android.
class VndCurrencyInputFormatter extends TextInputFormatter {
  const VndCurrencyInputFormatter({this.maxDigits = 11});

  final int maxDigits;

  static int parseAmount(String text) {
    final digits = _extractDigits(text);
    if (digits.isEmpty) return 0;
    return int.tryParse(digits) ?? 0;
  }

  static String formatInt(int amount) {
    if (amount <= 0) return '';
    return _formatDigits(amount.toString());
  }

  static String _extractDigits(String input) {
    final buf = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final code = input.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        buf.writeCharCode(code);
      }
    }
    return buf.toString();
  }

  static String _formatDigits(String digits) {
    if (digits.length <= 3) return digits;
    final buf = StringBuffer();
    final firstGroup = digits.length % 3;
    if (firstGroup > 0) {
      buf.write(digits.substring(0, firstGroup));
    }
    for (var i = firstGroup; i < digits.length; i += 3) {
      if (buf.isNotEmpty) buf.write('.');
      buf.write(digits.substring(i, i + 3));
    }
    return buf.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    if (raw.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    // Đếm số chữ số nằm bên trái con trỏ trước khi format để giữ vị trí con trỏ.
    final selEnd = newValue.selection.end.clamp(0, raw.length);
    var digitsBeforeCursor = 0;
    for (var i = 0; i < selEnd; i++) {
      final code = raw.codeUnitAt(i);
      if (code >= 48 && code <= 57) digitsBeforeCursor++;
    }

    var digits = _extractDigits(raw);
    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    // Bỏ số 0 thừa ở đầu (vd: 050000 -> 50000)
    var leadingZeros = 0;
    while (leadingZeros < digits.length &&
        digits.codeUnitAt(leadingZeros) == 48) {
      leadingZeros++;
    }
    if (leadingZeros > 0) {
      digits = digits.substring(leadingZeros);
      digitsBeforeCursor = (digitsBeforeCursor - leadingZeros).clamp(
        0,
        digits.length,
      );
    }

    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    if (digits.length > maxDigits) {
      digits = digits.substring(0, maxDigits);
      if (digitsBeforeCursor > maxDigits) {
        digitsBeforeCursor = maxDigits;
      }
    }

    final formatted = _formatDigits(digits);

    // Ánh xạ lại vị trí con trỏ theo số chữ số bên trái.
    var newCursor = 0;
    var seenDigits = 0;
    while (newCursor < formatted.length && seenDigits < digitsBeforeCursor) {
      final code = formatted.codeUnitAt(newCursor);
      if (code >= 48 && code <= 57) seenDigits++;
      newCursor++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }
}
