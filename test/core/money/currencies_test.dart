import 'package:flutter_test/flutter_test.dart';
import 'package:tplanner/core/money/currencies.dart';

void main() {
  test('elenco senza codici doppi, di tre lettere maiuscole, in ordine', () {
    final codes = allCurrencies.map((c) => c.code).toList();
    expect(codes.toSet().length, codes.length);
    for (final code in codes) {
      expect(code, matches(RegExp(r'^[A-Z]{3}$')));
    }
    expect(codes, [...codes]..sort());
    expect(codes, containsAll(['EUR', 'JPY', 'USD', 'VND']));
  });

  test('ogni nome italiano è scritto', () {
    for (final c in allCurrencies) {
      expect(c.nameIt.trim(), isNotEmpty, reason: c.code);
    }
  });

  test('ogni valuta della BCE è nell’elenco', () {
    final codes = allCurrencies.map((c) => c.code).toSet();
    for (final code in ecbCurrencies) {
      expect(codes, contains(code), reason: code);
    }
  });

  test('currencyInfo trova lo yen e non inventa codici', () {
    expect(currencyInfo('JPY')!.nameIt, 'Yen giapponese');
    expect(currencyInfo('XYZ'), isNull);
  });
}
