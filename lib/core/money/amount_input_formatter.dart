import 'package:flutter/services.dart';

/// Lascia scrivere in un campo importo solo cifre e una virgola decimale.
///
/// Lettere, spazi e simboli vengono scartati, anche se incollati. Con
/// [decimals] > 0 il punto diventa virgola (la tastiera di iOS in inglese
/// mostra il punto); per le valute senza decimali (yen) il punto è quello
/// delle migliaia e sparisce: `1.200` diventa `1200`. Una modifica che
/// porterebbe a due virgole viene ignorata. Il cursore resta dove l'utente
/// scriveva.
class AmountInputFormatter extends TextInputFormatter {
  const AmountInputFormatter({required this.decimals});

  /// Decimali della valuta del campo.
  final int decimals;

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
    var commas = 0;
    var newCursor = 0;
    for (var i = 0; i < source.length; i++) {
      final char = source[i];
      final code = char.codeUnitAt(0);
      String? kept;
      if (code >= 0x30 && code <= 0x39) {
        kept = char;
      } else if (char == ',' || (char == '.' && decimals > 0)) {
        kept = ',';
        commas++;
      }
      if (kept == null) continue;
      out.write(kept);
      if (i < cursor) newCursor++;
    }
    // Due virgole: la modifica non ha senso, resta il testo di prima.
    if (commas > 1) return oldValue;
    return TextEditingValue(
      text: out.toString(),
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }
}
