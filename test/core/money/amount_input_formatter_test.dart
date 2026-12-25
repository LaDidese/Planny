import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tplanner/core/money/amount_input_formatter.dart';

/// Applica il formatter come se l'utente avesse scritto [typed] in fondo a
/// [old].
TextEditingValue _type(String old, String typed, {int decimals = 2}) {
  final text = old + typed;
  return AmountInputFormatter(decimals: decimals).formatEditUpdate(
    TextEditingValue(
      text: old,
      selection: TextSelection.collapsed(offset: old.length),
    ),
    TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    ),
  );
}

void main() {
  test('le cifre passano', () {
    expect(_type('12', '3').text, '123');
  });

  test('lettere e simboli vengono scartati', () {
    expect(_type('12', 'a').text, '12');
    expect(_type('', 'abc').text, '');
    expect(_type('12', '-').text, '12');
    expect(_type('12', ' ').text, '12');
  });

  test('incollato "€ 12,50 EUR" resta "12,50"', () {
    final value = _type('', '€ 12,50 EUR');
    expect(value.text, '12,50');
    expect(value.selection.baseOffset, 5);
  });

  test('il punto diventa virgola', () {
    expect(_type('12', '.').text, '12,');
    expect(_type('12', '.5').text, '12,5');
  });

  test('una sola virgola: la seconda viene ignorata', () {
    expect(_type('12,5', ',').text, '12,5');
    expect(_type('12,5', '.').text, '12,5');
  });

  test('il cursore resta dove scrivi', () {
    final value = const AmountInputFormatter(decimals: 2).formatEditUpdate(
      const TextEditingValue(
        text: '1250',
        selection: TextSelection.collapsed(offset: 2),
      ),
      const TextEditingValue(
        text: '12x50',
        selection: TextSelection.collapsed(offset: 3),
      ),
    );
    expect(value.text, '1250');
    expect(value.selection.baseOffset, 2);
  });

  test('valute senza decimali: il punto delle migliaia sparisce', () {
    expect(_type('1', '.200', decimals: 0).text, '1200');
    expect(_type('', '1.200', decimals: 0).text, '1200');
  });

  test('una virgola scritta prima di quella che c’è viene ignorata', () {
    final value = const AmountInputFormatter(decimals: 2).formatEditUpdate(
      const TextEditingValue(
        text: '12,5',
        selection: TextSelection.collapsed(offset: 1),
      ),
      const TextEditingValue(
        text: '1,2,5',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    expect(value.text, '12,5');
    expect(value.selection.baseOffset, 1);
  });
}
