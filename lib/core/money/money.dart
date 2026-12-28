import 'dart:math' as math;

import 'package:intl/intl.dart';

/// Utilità per i soldi. Gli importi sono sempre interi in unità minori
/// (centesimi per l'euro, yen interi per lo yen), come un `int32_t` in C:
/// niente `double`, così le somme non perdono centesimi.

/// Quanti decimali ha la valuta [code]: 2 per EUR e USD, 0 per JPY e KRW.
/// Un codice che `intl` non conosce vale 2.
int currencyDecimals(String code) {
  final format = NumberFormat.currency(locale: 'en', name: code);
  return format.decimalDigits ?? 2;
}

int _pow10(int exponent) => math.pow(10, exponent).toInt();

/// Converte [amountMinor] dalla valuta [from] alla valuta [to] con il cambio
/// [rate] (quante unità di [to] vale una unità di [from]). Il risultato si
/// arrotonda all'intero più vicino, il mezzo lontano dallo zero.
int convertMinor({
  required int amountMinor,
  required String from,
  required String to,
  required double rate,
}) {
  // Prima importo × cambio, poi la differenza di decimali: dividere subito
  // per 10^decimali farebbe perdere i mezzi esatti (2,01 × 0,5 → 1,00).
  final shift = currencyDecimals(to) - currencyDecimals(from);
  final converted = amountMinor * rate;
  final scaled = shift >= 0
      ? converted * _pow10(shift)
      : converted / _pow10(-shift);
  return scaled.round();
}

/// Scrive l'importo come lo legge un italiano: `12,50 €`, `1.200 ¥`.
String formatMoney(int amountMinor, String currency) {
  final decimals = currencyDecimals(currency);
  final format = NumberFormat.simpleCurrency(
    locale: 'it_IT',
    name: currency,
    decimalDigits: decimals,
  );
  return format.format(amountMinor / _pow10(decimals));
}

// Intero con o senza punti delle migliaia, poi una virgola e i decimali.
final _amountPattern = RegExp(r'^(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d+))?$');

/// Legge un importo scritto all'italiana (`12,50`, `1.200`, `1.200,5`) e lo
/// restituisce in unità minori di [currency]. Restituisce `null` se il testo
/// è vuoto, negativo, non è un numero o ha più decimali della valuta.
int? parseAmount(String text, String currency) {
  final match = _amountPattern.firstMatch(text.trim());
  if (match == null) return null;
  final decimals = currencyDecimals(currency);
  final whole = int.parse(match.group(1)!.replaceAll('.', ''));
  final fraction = match.group(2) ?? '';
  if (fraction.length > decimals) return null;
  final fractionMinor = fraction.isEmpty
      ? 0
      : int.parse(fraction.padRight(decimals, '0'));
  return whole * _pow10(decimals) + fractionMinor;
}

/// Legge un cambio scritto con la virgola o con il punto (`0,0061`, `162.4`).
/// Restituisce `null` se non è un numero maggiore di zero.
double? parseRate(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  if (value == null || !value.isFinite || value <= 0) return null;
  return value;
}

/// [minor] scritto come si scrive nel campo di un importo: all'italiana e
/// senza punti delle migliaia (`12,50`, `1200`). [parseAmount] lo rilegge.
String amountFieldText(int minor, String currency) {
  final decimals = currencyDecimals(currency);
  if (decimals == 0) return '$minor';
  final unit = _pow10(decimals);
  final fraction = (minor % unit).toString().padLeft(decimals, '0');
  return '${minor ~/ unit},$fraction';
}
