import 'package:flutter/services.dart';

/// The largest amount of money any single field accepts.
const double kMaxAmount = 10000000;

/// Reads a money amount: a normal number from 0 to [kMaxAmount], or null.
double? parseAmount(String? text) {
  final v = double.tryParse((text ?? '').trim());
  return v == null || !v.isFinite || v < 0 || v > kMaxAmount ? null : v;
}

/// Lets only a plain number into a field, so what the field shows is always
/// what the app uses. An edit that would make it anything else is ignored.
///
/// A comma becomes a decimal point in a percentage ("16,5" is 16.5) and is
/// dropped as a thousands separator in money ("1,000" is 1000).
class NumberInputFormatter extends TextInputFormatter {
  NumberInputFormatter.percent()
      : max = 100,
        _comma = '.';
  NumberInputFormatter.money()
      : max = kMaxAmount,
        _comma = '';

  final double max;
  final String _comma;
  static final _number = RegExp(r'^\d*\.?\d{0,4}$');

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text.replaceAll(',', _comma);
    if (!_number.hasMatch(text) || (double.tryParse(text) ?? 0) > max) {
      return oldValue;
    }
    if (text == newValue.text) return newValue;
    final cursor = newValue.selection.end.clamp(0, newValue.text.length);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
          offset: newValue.text
              .substring(0, cursor)
              .replaceAll(',', _comma)
              .length),
    );
  }
}
