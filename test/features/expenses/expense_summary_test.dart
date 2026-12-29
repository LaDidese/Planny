import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/expenses/data/expense_summary.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';

Expense _expense(
  String id, {
  required DateTime date,
  required int base,
  ExpenseCategory category = ExpenseCategory.food,
  ExpenseKind kind = ExpenseKind.expense,
}) {
  final stamp = DateTime.utc(2027, 4, 1);
  return Expense(
    id: id,
    createdAt: stamp,
    updatedAt: stamp,
    tripId: 'viaggio',
    amountMinor: base,
    currency: 'EUR',
    baseAmountMinor: base,
    fxRateToBase: 1,
    fxRateDate: stamp,
    fxSource: FxSource.identity,
    fxProvisional: false,
    category: category,
    date: date,
    kind: kind,
  );
}

void main() {
  test('groupByDay: due giorni, il più recente prima, totali giusti', () {
    final day1 = DateTime.utc(2027, 4, 1);
    final day2 = DateTime.utc(2027, 4, 2);
    final groups = groupByDay([
      _expense('a', date: day1, base: 500),
      _expense('b', date: day2, base: 300),
      _expense('c', date: day1, base: 250),
    ]);

    expect(groups.map((g) => g.day), [day2, day1]);
    expect(groups[0].expenses.map((e) => e.id), ['b']);
    expect(groups[0].totalBaseMinor, 300);
    expect(groups[1].expenses.map((e) => e.id), ['a', 'c']);
    expect(groups[1].totalBaseMinor, 750);
  });

  test('totalBaseMinor somma gli importi nella valuta del viaggio', () {
    final day = DateTime.utc(2027, 4, 1);
    expect(
      totalBaseMinor([
        _expense('a', date: day, base: 500),
        _expense('b', date: day, base: 732),
      ]),
      1232,
    );
    expect(totalBaseMinor([]), 0);
  });

  test('percentByCategory: tre terzi fanno 34/33/33, somma 100', () {
    final day = DateTime.utc(2027, 4, 1);
    final percent = percentByCategory([
      _expense('a', date: day, base: 1, category: ExpenseCategory.food),
      _expense('b', date: day, base: 1, category: ExpenseCategory.transport),
      _expense('c', date: day, base: 1, category: ExpenseCategory.lodging),
    ]);

    expect(percent.values.toList()..sort(), [33, 33, 34]);
    expect(percent.values.fold(0, (a, b) => a + b), 100);
    expect(percent.keys, hasLength(3));
  });

  test('percentByCategory: più spese nella stessa categoria si sommano', () {
    final day = DateTime.utc(2027, 4, 1);
    final percent = percentByCategory([
      _expense('a', date: day, base: 500, category: ExpenseCategory.transport),
      _expense('b', date: day, base: 130, category: ExpenseCategory.transport),
      _expense('c', date: day, base: 370, category: ExpenseCategory.food),
    ]);

    expect(percent, {ExpenseCategory.transport: 63, ExpenseCategory.food: 37});
  });

  test('percentByCategory: totale zero dà una mappa vuota', () {
    final day = DateTime.utc(2027, 4, 1);
    expect(percentByCategory([]), isEmpty);
    expect(percentByCategory([_expense('a', date: day, base: 0)]), isEmpty);
  });

  test('il totale e le percentuali ignorano i rimborsi; il totale del giorno '
      'anche, ma il rimborso resta nella lista', () {
    final day = DateTime.utc(2027, 4, 1);
    final onlySettlement = DateTime.utc(2027, 4, 2);
    final list = [
      _expense('a', date: day, base: 500, category: ExpenseCategory.food),
      _expense(
        'r',
        date: day,
        base: 900,
        category: ExpenseCategory.other,
        kind: ExpenseKind.settlement,
      ),
      _expense(
        's',
        date: onlySettlement,
        base: 100,
        category: ExpenseCategory.other,
        kind: ExpenseKind.settlement,
      ),
    ];

    expect(totalBaseMinor(list), 500);
    expect(percentByCategory(list), {ExpenseCategory.food: 100});
    final groups = groupByDay(list);
    expect(groups.map((g) => g.totalBaseMinor), [0, 500]);
    expect(groups[0].expenses.map((e) => e.id), ['s']);
    expect(groups[1].expenses.map((e) => e.id), ['a', 'r']);
  });
}
