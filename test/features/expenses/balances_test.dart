import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/expenses/data/balances.dart';
import 'package:tplanner/features/expenses/data/expense_split.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/members/data/members_table.dart';

final _stamp = DateTime.utc(2027, 4, 1);

/// Una divisione in parti uguali; il nome di ognuno è il suo id.
String _equal(List<String> ids, {String payerName = 'P'}) => ExpenseSplit(
  payerName: payerName,
  mode: SplitMode.equal,
  members: [for (final id in ids) SplitMember(id: id, name: id)],
).encode();

/// Una divisione con un importo a testa.
String _amounts(Map<String, int> amounts) => ExpenseSplit(
  payerName: 'P',
  mode: SplitMode.amounts,
  members: [
    for (final e in amounts.entries)
      SplitMember(id: e.key, name: e.key, amountMinor: e.value),
  ],
).encode();

/// Una divisione per quote.
String _shares(Map<String, int> shares) => ExpenseSplit(
  payerName: 'P',
  mode: SplitMode.shares,
  members: [
    for (final e in shares.entries)
      SplitMember(id: e.key, name: e.key, shares: e.value),
  ],
).encode();

Expense _expense(
  String id, {
  String? payer = 'a',
  String? split,
  int base = 300,
  int? amount,
  ExpenseKind kind = ExpenseKind.expense,
  DateTime? updatedAt,
  DateTime? deletedAt,
}) => Expense(
  id: id,
  createdAt: _stamp,
  updatedAt: updatedAt ?? _stamp,
  deletedAt: deletedAt,
  tripId: 'viaggio',
  amountMinor: amount ?? base,
  currency: 'EUR',
  baseAmountMinor: base,
  fxRateToBase: 1,
  fxRateDate: _stamp,
  fxSource: FxSource.identity,
  fxProvisional: false,
  category: ExpenseCategory.food,
  date: _stamp,
  payerId: payer,
  kind: kind,
  split: split,
);

Member _member(String id, String name) => Member(
  id: id,
  createdAt: _stamp,
  updatedAt: _stamp,
  tripId: 'viaggio',
  uid: id,
  displayName: name,
  role: MemberRole.participant,
);

/// I saldi, controllando che la loro somma sia zero.
Map<String, int> _balances(List<Expense> expenses) {
  final balances = balancesOf(expenses);
  expect(balances.values.fold(0, (a, b) => a + b), 0);
  return balances;
}

/// Una spesa di 300 pagata da `a` e il rimborso di `b` ad `a`.
List<Expense> _withSettlement({int paid = 100, DateTime? deletedAt}) => [
  _expense('spesa', split: _equal(['a', 'b', 'c'])),
  _expense(
    'rimborso',
    payer: 'b',
    base: paid,
    split: _equal(['a']),
    kind: ExpenseKind.settlement,
    deletedAt: deletedAt,
  ),
];

void main() {
  group('sharesFor, parti uguali', () {
    test('i centesimi che avanzano vanno a chi ha pagato', () {
      final e = _expense('x', base: 10000, split: _equal(['a', 'b', 'c']));
      expect(sharesFor(e), {'a': 3334, 'b': 3333, 'c': 3333});
    });

    test('anche se chi ha pagato non è nella divisione', () {
      final e = _expense(
        'x',
        payer: 'd',
        base: 10000,
        split: _equal(['a', 'b', 'c']),
      );
      expect(sharesFor(e), {'a': 3333, 'b': 3333, 'c': 3333, 'd': 1});
    });

    test('senza avanzo chi è fuori dalla divisione non ha una quota', () {
      final e = _expense('x', payer: 'd', split: _equal(['a', 'b', 'c']));
      expect(sharesFor(e), {'a': 100, 'b': 100, 'c': 100});
    });
  });

  group('sharesFor, importi diversi', () {
    Expense paidBy(String payer) => _expense(
      'x',
      payer: payer,
      amount: 1000,
      base: 613,
      split: _amounts({'a': 700, 'b': 300}),
    );

    test('quote in proporzione, avanzo a chi ha pagato', () {
      expect(sharesFor(paidBy('a')), {'a': 430, 'b': 183});
      expect(sharesFor(paidBy('b')), {'a': 429, 'b': 184});
    });

    test('importo zero: la spesa non conta, senza errori', () {
      final e = _expense('x', amount: 0, base: 0, split: _amounts({'a': 0}));
      expect(sharesFor(e), isNull);
      expect(needsFixing(e), isTrue);
    });
  });

  test('quote shares: in proporzione, avanzo a chi ha pagato', () {
    Expense paidBy(String payer) => _expense(
      'x',
      payer: payer,
      base: 10000,
      split: _shares({'a': 2, 'b': 1}),
    );

    expect(sharesFor(paidBy('a')), {'a': 6667, 'b': 3333});
    expect(sharesFor(paidBy('b')), {'a': 6666, 'b': 3334});
  });

  test('quote shares, pagatore fuori dalla divisione: solo l\'avanzo', () {
    final e = _expense(
      'x',
      payer: 'c',
      base: 10000,
      split: _shares({'a': 1, 'b': 2}),
    );
    expect(sharesFor(e), {'a': 3333, 'b': 6666, 'c': 1});
  });

  group('spese che non contano', () {
    final broken = {
      'senza pagatore': _expense('x', payer: null, split: _equal(['a'])),
      'senza divisione': _expense('x'),
      'divisione illeggibile': _expense('x', split: '{rotto'),
      'importi che non sommano': _expense(
        'x',
        amount: 1000,
        split: _amounts({'a': 700, 'b': 299}),
      ),
    };
    for (final MapEntry(key: name, value: e) in broken.entries) {
      test('$name: da sistemare', () {
        expect(sharesFor(e), isNull);
        expect(needsFixing(e), isTrue);
        expect(balancesOf([e]), isEmpty);
      });
    }

    test('cancellata: non conta e non è da sistemare', () {
      for (final e in [
        _expense('x', split: _equal(['a']), deletedAt: _stamp),
        _expense('y', payer: null, deletedAt: _stamp),
      ]) {
        expect(sharesFor(e), isNull);
        expect(needsFixing(e), isFalse);
        expect(balancesOf([e]), isEmpty);
      }
    });

    test('un rimborso senza divisione è da sistemare', () {
      final e = _expense('x', kind: ExpenseKind.settlement);
      expect(needsFixing(e), isTrue);
    });
  });

  group('balancesOf', () {
    test('spesa e rimborso', () {
      expect(_balances(_withSettlement()), {'a': 100, 'b': 0, 'c': -100});
    });

    test('rimborso eliminato: il debito torna aperto', () {
      expect(_balances(_withSettlement(deletedAt: _stamp)), {
        'a': 200,
        'b': -100,
        'c': -100,
      });
    });

    test('rimborso parziale: resta la differenza', () {
      expect(_balances(_withSettlement(paid: 40)), {
        'a': 160,
        'b': -60,
        'c': -100,
      });
    });

    test('cambio aggiornato: le quote seguono il nuovo importo', () {
      final e = _expense(
        'x',
        amount: 300,
        base: 303,
        split: _equal(['a', 'b', 'c']),
      );
      expect(sharesFor(e), {'a': 101, 'b': 101, 'c': 101});
      expect(_balances([e]), {'a': 202, 'b': -101, 'c': -101});
    });

    test('un solo membro: saldo 0 e nessun passaggio di soldi', () {
      final balances = _balances([
        _expense('x', split: _equal(['a'])),
      ]);
      expect(balances, {'a': 0});
      expect(settleUp(balances), isEmpty);
    });

    test('chi ha pagato c\'è anche se non è nella divisione', () {
      final e = _expense('x', payer: 'ex', split: _equal(['a', 'b', 'c']));
      expect(_balances([e]), {'ex': 300, 'a': -100, 'b': -100, 'c': -100});
    });
  });

  group('settleUp', () {
    test('il debito più grande al credito più grande, a parità per id', () {
      final balances = {'d': -40, 'b': 30, 'c': -40, 'a': 50};
      expect(settleUp(balances), const [
        Transfer(fromId: 'c', toId: 'a', amountMinor: 40),
        Transfer(fromId: 'd', toId: 'b', amountMinor: 30),
        Transfer(fromId: 'd', toId: 'a', amountMinor: 10),
      ]);
      expect(balances, {'d': -40, 'b': 30, 'c': -40, 'a': 50});
    });

    test('crediti uguali: prima l\'id minore', () {
      expect(settleUp({'b': 20, 'a': 20, 'c': -40}), const [
        Transfer(fromId: 'c', toId: 'a', amountMinor: 20),
        Transfer(fromId: 'c', toId: 'b', amountMinor: 20),
      ]);
    });

    test('tutti pari', () {
      expect(settleUp({'a': 0, 'b': 0}), isEmpty);
      expect(settleUp({}), isEmpty);
    });
  });

  group('la mia parte', () {
    final spesa = _expense(
      'spesa',
      base: 10000,
      split: _equal(['a', 'b', 'c']),
    );
    final rimborso = _expense(
      'rimborso',
      payer: 'b',
      base: 500,
      split: _equal(['a']),
      kind: ExpenseKind.settlement,
    );
    const none = Involvement(InvolvementKind.none, 0);

    test('spesa: hai prestato, devi, niente', () {
      expect(
        involvementFor(spesa, 'a'),
        const Involvement(InvolvementKind.lent, 6666),
      );
      expect(
        involvementFor(spesa, 'b'),
        const Involvement(InvolvementKind.owes, 3333),
      );
      expect(involvementFor(spesa, 'd'), none);
    });

    test('rimborso: hai dato, hai ricevuto, niente', () {
      expect(
        involvementFor(rimborso, 'b'),
        const Involvement(InvolvementKind.gave, 500),
      );
      expect(
        involvementFor(rimborso, 'a'),
        const Involvement(InvolvementKind.received, 500),
      );
      expect(involvementFor(rimborso, 'c'), none);
    });

    test('spesa da sistemare: niente per tutti', () {
      final e = _expense('x');
      expect(involvementFor(e, 'a'), none);
      expect(involvementFor(e, 'b'), none);
    });

    test('spesa solo per sé: non ha prestato niente', () {
      expect(involvementFor(_expense('x', split: _equal(['a'])), 'a'), none);
    });

    test('quota zero: niente, non "devi 0"', () {
      final e = _expense('x', split: _amounts({'a': 300, 'b': 0}));
      expect(involvementFor(e, 'b'), none);
    });

    test('pagata da chi è fuori dalla divisione: ha prestato tutto', () {
      final e = _expense('x', payer: 'd', split: _equal(['a', 'b', 'c']));
      expect(
        involvementFor(e, 'd'),
        const Involvement(InvolvementKind.lent, 300),
      );
    });

    test('rimborso a sé stessi: hai dato', () {
      final e = _expense(
        'x',
        split: _equal(['a']),
        kind: ExpenseKind.settlement,
      );
      expect(
        involvementFor(e, 'a'),
        const Involvement(InvolvementKind.gave, 300),
      );
    });

    test('ownShareTotal: le quote delle spese, senza rimborsi', () {
      final expenses = [spesa, rimborso, _expense('da sistemare')];
      expect(ownShareTotal(expenses, 'b'), 3333);
      expect(ownShareTotal(expenses, 'a'), 3334);
      expect(ownShareTotal(expenses, 'd'), 0);
    });
  });

  group('personName', () {
    String name(
      String id, {
      List<Member> active = const [],
      List<Member> removed = const [],
      List<Expense> expenses = const [],
    }) => personName(
      id,
      active: active,
      removed: removed,
      expenses: expenses,
      exMember: 'Ex membro',
    );

    final old = _expense('v', split: _equal(['b'], payerName: 'Marco'));

    test('membro attivo: il nome attuale', () {
      expect(
        name(
          'a',
          active: [_member('a', 'Anna')],
          removed: [_member('a', 'Vecchia')],
          expenses: [old],
        ),
        'Anna',
      );
    });

    test('tolto: il nome della riga cancellata', () {
      expect(
        name('a', removed: [_member('a', 'Aldo')], expenses: [old]),
        'Aldo',
      );
    });

    test('nessuna riga: il nome di chi ha pagato', () {
      expect(name('a', expenses: [old]), 'Marco');
    });

    test('solo nella divisione: il nome di quel membro', () {
      expect(name('b', expenses: [old]), 'b');
    });

    test('tra più spese vince la più recente', () {
      final recent = _expense(
        'n',
        split: _equal(['b'], payerName: 'Marco R.'),
        updatedAt: _stamp.add(const Duration(days: 1)),
      );
      expect(name('a', expenses: [old, recent]), 'Marco R.');
      expect(name('a', expenses: [recent, old]), 'Marco R.');
    });

    test('a parità di data vince l\'id maggiore, in qualunque ordine', () {
      final first = _expense('m', split: _equal(['b'], payerName: 'Marco'));
      final second = _expense('n', split: _equal(['b'], payerName: 'Marco R.'));
      expect(name('a', expenses: [first, second]), 'Marco R.');
      expect(name('a', expenses: [second, first]), 'Marco R.');
    });

    test('nessuna traccia', () {
      expect(name('z', expenses: [old, _expense('x')]), 'Ex membro');
    });
  });
}
