import 'package:flutter/services.dart';

/// Lascia scrivere in un campo importo solo cifre e una virgola decimale.
///
/// Lettere, spazi e simboli vengono scartati, anche se incollati. Il punto
/// diventa virgola (la tastiera di iOS in inglese mostra il punto); una
/// seconda virgola viene ignorata. Il cursore resta dove l'utente scriveva.
class AmountInputFormatter extends TextInputFormatter {
  const AmountInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final source = newValue.text;
    final cursor = newValue.selection.isValid
        ? newValue.selection.extentOffset
        : source.length;
    final out = StringBuffer();
    var hasComma = false;
    var newCursor = 0;
    for (var i = 0; i < source.length; i++) {
      final char = source[i];
      String? kept;
      if (char.codeUnitAt(0) >= 0x30 && char.codeUnitAt(0) <= 0x39) {
        kept = char;
      } else if ((char == ',' || char == '.') && !hasComma) {
        kept = ',';
        hasComma = true;
      }
      if (kept == null) continue;
      out.write(kept);
      if (i < cursor) newCursor++;
    }
    final text = out.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }
}
