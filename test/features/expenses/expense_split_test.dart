import 'package:flutter_test/flutter_test.dart';
import 'package:tplanner/features/expenses/data/expense_split.dart';

void main() {
  const anna = SplitMember(id: 'a', name: 'Anna');
  const bea = SplitMember(id: 'b', name: 'Bea');

  const equal = ExpenseSplit(
    payerName: 'Davide',
    mode: SplitMode.equal,
    members: [bea, anna],
  );
  const amounts = ExpenseSplit(
    payerName: 'Davide',
    mode: SplitMode.amounts,
    members: [
      SplitMember(id: 'a', name: 'Anna', amountMinor: 700),
      SplitMember(id: 'b', name: 'Bea', amountMinor: 0),
    ],
  );

  const shares = ExpenseSplit(
    payerName: 'Davide',
    mode: SplitMode.shares,
    members: [
      SplitMember(id: 'b', name: 'Bea', shares: 1),
      SplitMember(id: 'a', name: 'Anna', shares: 2),
    ],
  );

  test('encode ordina i membri per id e scrive le chiavi in ordine', () {
    expect(
      equal.encode(),
      '{"payerName":"Davide","mode":"equal","members":'
      '[{"id":"a","name":"Anna"},{"id":"b","name":"Bea"}]}',
    );
  });

  test('amounts scrive amountMinor', () {
    expect(
      amounts.encode(),
      '{"payerName":"Davide","mode":"amounts","members":'
      '[{"id":"a","name":"Anna","amountMinor":700},'
      '{"id":"b","name":"Bea","amountMinor":0}]}',
    );
  });

  test('shares: encode e tryDecode', () {
    expect(
      shares.encode(),
      '{"payerName":"Davide","mode":"shares","members":'
      '[{"id":"a","name":"Anna","shares":2},'
      '{"id":"b","name":"Bea","shares":1}]}',
    );
    expect(ExpenseSplit.tryDecode(shares.encode()), shares);
  });

  test('tryDecode null per shares assente, 0, negativo o 1.5', () {
    for (final value in ['', ',"shares":0', ',"shares":-1', ',"shares":1.5']) {
      final json =
          '{"payerName":"Davide","mode":"shares",'
          '"members":[{"id":"a","name":"Anna"$value}]}';
      expect(ExpenseSplit.tryDecode(json), isNull, reason: json);
    }
  });

  test('in modo shares conta shares, non amountMinor', () {
    ExpenseSplit one(SplitMode mode, {int? amountMinor, int? shares}) =>
        ExpenseSplit(
          payerName: 'Davide',
          mode: mode,
          members: [
            SplitMember(
              id: 'a',
              name: 'Anna',
              amountMinor: amountMinor,
              shares: shares,
            ),
          ],
        );

    final base = one(SplitMode.shares, shares: 2);
    final withAmount = one(SplitMode.shares, shares: 2, amountMinor: 5);
    expect(withAmount, base);
    expect(withAmount.hashCode, base.hashCode);
    expect(one(SplitMode.shares, shares: 3), isNot(base));
    // Negli altri modi è `shares` a non contare.
    expect(one(SplitMode.equal, shares: 2), one(SplitMode.equal, shares: 3));
    expect(
      one(SplitMode.amounts, amountMinor: 5, shares: 2),
      one(SplitMode.amounts, amountMinor: 5),
    );
  });

  test('tryDecode(encode(x)) == x per i tre modi', () {
    for (final split in [equal, amounts, shares]) {
      final decoded = ExpenseSplit.tryDecode(split.encode());
      expect(decoded, split);
      expect(decoded.hashCode, split.hashCode);
    }
  });

  test('in parti uguali amountMinor non conta: andata e ritorno uguale', () {
    const split = ExpenseSplit(
      payerName: 'Davide',
      mode: SplitMode.equal,
      members: [SplitMember(id: 'a', name: 'Anna', amountMinor: 5)],
    );
    final decoded = ExpenseSplit.tryDecode(split.encode());
    expect(decoded, split);
    expect(decoded.hashCode, split.hashCode);
  });

  test('encode rifiuta una divisione che tryDecode non leggerebbe', () {
    const invalid = <(SplitMode, List<SplitMember>)>[
      (SplitMode.equal, []),
      (SplitMode.equal, [anna, SplitMember(id: 'a', name: 'Bea')]),
      (SplitMode.amounts, [anna]),
      (SplitMode.amounts, [SplitMember(id: 'a', name: 'A', amountMinor: -1)]),
      (SplitMode.shares, [anna]),
      (SplitMode.shares, [SplitMember(id: 'a', name: 'A', shares: 0)]),
    ];
    for (final (mode, members) in invalid) {
      final split = ExpenseSplit(
        payerName: 'Davide',
        mode: mode,
        members: members,
      );
      expect(split.encode, throwsA(isA<AssertionError>()), reason: '$members');
    }
  });

  test('due divisioni diverse non sono uguali', () {
    expect(equal, isNot(amounts));
    expect(
      equal,
      isNot(
        const ExpenseSplit(
          payerName: 'Davide',
          mode: SplitMode.equal,
          members: [anna],
        ),
      ),
    );
  });

  test('tryDecode restituisce null per ciò che non è una divisione', () {
    String split(String mode, String members) =>
        '{"payerName":"Davide","mode":"$mode","members":$members}';
    for (final json in [
      null,
      '',
      '{',
      '[]',
      split('equal', '[]'),
      split('equal', '{}'),
      split('equal', '[{"id":"a"}]'),
      split('equal', '[{"id":1,"name":"Anna"}]'),
      split('percent', '[{"id":"a","name":"Anna"}]'),
      split('amounts', '[{"id":"a","name":"Anna"}]'),
      split('amounts', '[{"id":"a","name":"Anna","amountMinor":-1}]'),
      split('amounts', '[{"id":"a","name":"Anna","amountMinor":1.5}]'),
      split('equal', '[{"id":"a","name":"Anna"},{"id":"a","name":"Bea"}]'),
      '{"mode":"equal","members":[{"id":"a","name":"Anna"}]}',
    ]) {
      expect(ExpenseSplit.tryDecode(json), isNull, reason: '$json');
    }
  });
}
