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

  test('tryDecode(encode(x)) == x per i due modi', () {
    for (final split in [equal, amounts]) {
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
