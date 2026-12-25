import 'package:flutter_test/flutter_test.dart';
import 'package:tplanner/core/money/money.dart';

void main() {
  group('currencyDecimals', () {
    test('yen e won senza decimali, euro con due', () {
      expect(currencyDecimals('JPY'), 0);
      expect(currencyDecimals('EUR'), 2);
      expect(currencyDecimals('KRW'), 0);
      expect(currencyDecimals('USD'), 2);
    });

    test('codice sconosciuto: due decimali', () {
      expect(currencyDecimals('XYZ'), 2);
    });
  });

  group('convertMinor', () {
    test('il mezzo esatto va lontano dallo zero: 2,01 € × 0,5 = 1,01 €', () {
      expect(
        convertMinor(amountMinor: 201, from: 'EUR', to: 'EUR', rate: 0.5),
        101,
      );
    });

    test('da 3 decimali a 2: 1,005 KWD × 1 = 1,01 (mezzo in su)', () {
      expect(
        convertMinor(amountMinor: 1005, from: 'KWD', to: 'EUR', rate: 1.0),
        101,
      );
    });

    test('1200 yen in euro con 0,0061 fanno 7,32 €', () {
      expect(
        convertMinor(amountMinor: 1200, from: 'JPY', to: 'EUR', rate: 0.0061),
        732,
      );
    });

    test('12,50 € in yen con 162,4 fanno 2030 ¥', () {
      expect(
        convertMinor(amountMinor: 1250, from: 'EUR', to: 'JPY', rate: 162.4),
        2030,
      );
    });

    test('stessa valuta con cambio 1 restituisce l’importo', () {
      expect(
        convertMinor(amountMinor: 1234, from: 'EUR', to: 'EUR', rate: 1.0),
        1234,
      );
    });

    test('zero resta zero', () {
      expect(
        convertMinor(amountMinor: 0, from: 'JPY', to: 'EUR', rate: 0.0061),
        0,
      );
    });

    test('mezzo centesimo si arrotonda lontano dallo zero', () {
      expect(
        convertMinor(amountMinor: 1, from: 'JPY', to: 'EUR', rate: 0.005),
        1,
      );
    });
  });

  group('parseAmount', () {
    test('accetta virgola decimale e punto delle migliaia', () {
      expect(parseAmount('12,50', 'EUR'), 1250);
      expect(parseAmount('12,5', 'EUR'), 1250);
      expect(parseAmount('12', 'EUR'), 1200);
      expect(parseAmount('1.200', 'JPY'), 1200);
      expect(parseAmount('1.200,5', 'EUR'), 120050);
      expect(parseAmount(' 7 ', 'EUR'), 700);
    });

    test('rifiuta troppi decimali, negativi, vuoto e testo', () {
      expect(parseAmount('12,505', 'EUR'), isNull);
      expect(parseAmount('12,5', 'JPY'), isNull);
      expect(parseAmount('', 'EUR'), isNull);
      expect(parseAmount('-3', 'EUR'), isNull);
      expect(parseAmount('abc', 'EUR'), isNull);
      expect(parseAmount('1.20', 'EUR'), isNull);
    });
  });

  group('parseRate', () {
    test('accetta virgola o punto', () {
      expect(parseRate('0,0061'), 0.0061);
      expect(parseRate('162.4'), 162.4);
    });

    test('rifiuta zero, negativi e testo', () {
      expect(parseRate('0'), isNull);
      expect(parseRate('-1'), isNull);
      expect(parseRate(''), isNull);
      expect(parseRate('abc'), isNull);
    });
  });

  group('formatMoney', () {
    // Tra numero e simbolo intl mette uno spazio che non va a capo (U+00A0).
    test('euro con due decimali, yen senza', () {
      expect(formatMoney(1250, 'EUR'), '12,50 €');
      expect(formatMoney(1200, 'JPY'), '1.200 ¥');
      expect(formatMoney(150000, 'KRW'), '150.000 ₩');
    });
  });
}
