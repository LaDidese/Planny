import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/money/money.dart';
import 'package:tplanner/core/utils/clock.dart';
import 'package:tplanner/features/account/ui/account_screen.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/expenses/ui/balances_card.dart';
import 'package:tplanner/features/expenses/ui/balances_screen.dart';
import 'package:tplanner/features/expenses/ui/expense_form_screen.dart';
import 'package:tplanner/features/expenses/ui/settlement_form_screen.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';

import '../../helpers/group_expenses.dart';
import '../../helpers/settle.dart';

void main() {
  late AppDatabase db;
  late String tripId;

  String eur(int minor) => formatMoney(minor, 'EUR');

  Future<void> prepare(
    WidgetTester tester,
    Future<void> Function() fill, {
    List<String> others = const ['um', 'ug'],
  }) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      tripId = await createGroupTrip(db, others: others);
      await fill();
    });
  }

  Future<void> open(WidgetTester tester, String path) async {
    tester.view.physicalSize = const Size(500, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => DateTime(2030, 4, 3, 9)),
        ],
        child: const TPlannerApp(),
      ),
    );
    appRouter.go(path);
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> openBalances(WidgetTester tester) =>
      open(tester, '/trips/$tripId/expenses/balances');

  /// Lascia aprire o chiudere un foglio o un dialogo.
  Future<void> animate(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> close(WidgetTester tester) => closeDatabase(tester, db.close);

  /// La riga di "Chi dà a chi" in cui [fromId] dà a [toId].
  Finder transferRow(String fromId, String toId) =>
      find.byKey(ValueKey('transfer-$fromId-$toId'));

  /// "Salva" in fondo al modulo.
  final saveButton = find.ancestor(
    of: find.text('Salva'),
    matching: find.byWidgetPredicate((w) => w is FilledButton),
  );

  Finder inDialog(Finder finder) =>
      find.descendant(of: find.byType(AlertDialog), matching: finder);

  /// I rimborsi salvati nel viaggio.
  Future<List<Expense>> settlements(WidgetTester tester) async {
    final rows = await tester.runAsync(
      () => ExpenseRepository(db).watchExpenses(tripId).first,
    );
    return [
      for (final e in rows!)
        if (e.kind == ExpenseKind.settlement) e,
    ];
  }

  testWidgets('dalla scheda Spese "Vedi chi dà a chi" apre la pagina Saldi', (
    tester,
  ) async {
    await prepare(tester, () => addDinnerForOthers(db, tripId));
    await open(tester, '/trips/$tripId/expenses');

    await tester.tap(find.text('Vedi chi dà a chi'));
    await settle(tester);
    expect(find.byType(BalancesScreen), findsOneWidget);
    expect(find.text('Chi dà a chi'), findsOneWidget);
    expect(transferRow('um', 'ud'), findsOneWidget);
    expect(transferRow('ug', 'ud'), findsOneWidget);
    await close(tester);
  });

  testWidgets('pagina Saldi: Segna come rimborsato con 30,00 → la riga '
      'sparisce', (tester) async {
    await prepare(tester, () => addDinnerForOthers(db, tripId));
    await openBalances(tester);

    expect(
      find.descendant(
        of: transferRow('um', 'ud'),
        matching: find.text(eur(3000)),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: transferRow('um', 'ud'),
        matching: find.text('Segna come rimborsato'),
      ),
    );
    await animate(tester);
    // L'importo parte da quello della riga.
    expect(inDialog(find.text('30,00')), findsOneWidget);

    await tester.tap(
      inDialog(find.widgetWithText(TextButton, 'Segna come rimborsato')),
    );
    await settle(tester);

    expect(transferRow('um', 'ud'), findsNothing);
    expect(transferRow('ug', 'ud'), findsOneWidget);
    final rows = await settlements(tester);
    expect(rows, hasLength(1));
    expect(rows.single.payerId, 'um');
    expect(rows.single.amountMinor, 3000);
    expect(rows.single.currency, 'EUR');
    // Oggi, per l'orologio dei test.
    expect(rows.single.date, DateTime.utc(2030, 4, 3));
    expect(rows.single.addedBy, 'ud');
    await close(tester);
  });

  testWidgets('pagina Saldi: VoiceOver legge saldi e passaggi a parole', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await prepare(tester, () => addDinnerForOthers(db, tripId));
    await openBalances(tester);

    expect(
      find.bySemanticsLabel('Davide (tu) riceve ${eur(4210)}'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Marco dà ${eur(3000)}'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Marco dà a Davide ${eur(3000)}'),
      findsOneWidget,
    );
    // Il pulsante resta un nodo a sé.
    expect(find.bySemanticsLabel('Segna come rimborsato'), findsNWidgets(2));
    semantics.dispose();
    await close(tester);
  });

  testWidgets('saldo a zero: VoiceOver dice "è pari"', (tester) async {
    final semantics = tester.ensureSemantics();
    await prepare(
      tester,
      () => addGroupExpense(
        db,
        tripId,
        amountMinor: 1000,
        payerId: 'ud',
        between: ['ud'],
      ),
      others: const [],
    );
    await openBalances(tester);

    expect(find.bySemanticsLabel('Davide (tu) è pari'), findsOneWidget);
    semantics.dispose();
    await close(tester);
  });

  testWidgets('Chi dà a chi: due iniziali con i nomi; tonale se ci sono io, '
      'di testo altrimenti', (tester) async {
    // Giulia riceve 20,00 da Davide e 10,00 da Marco.
    await prepare(
      tester,
      () => addGroupExpense(
        db,
        tripId,
        amountMinor: 3000,
        payerId: 'ug',
        amounts: {'ud': 2000, 'um': 1000},
      ),
    );
    await openBalances(tester);

    Finder inRow(String from, String to, Finder finder) =>
        find.descendant(of: transferRow(from, to), matching: finder);
    final mine = inRow('ud', 'ug', find.byType(FilledButton));
    expect(mine, findsOneWidget);
    expect(inRow('ud', 'ug', find.byType(TextButton)), findsNothing);
    expect(inRow('um', 'ug', find.byType(FilledButton)), findsNothing);
    expect(inRow('um', 'ug', find.byType(TextButton)), findsOneWidget);

    expect(inRow('ud', 'ug', find.byType(AccountInitial)), findsNWidgets(2));
    expect(inRow('ud', 'ug', find.text('Davide (tu)')), findsOneWidget);
    expect(inRow('ud', 'ug', find.text('Giulia')), findsOneWidget);
    expect(inRow('ud', 'ug', find.byIcon(Icons.arrow_forward)), findsOneWidget);

    // Anche il pulsante di testo segna il rimborso.
    await tester.tap(inRow('um', 'ug', find.byType(TextButton)));
    await animate(tester);
    await tester.tap(
      inDialog(find.widgetWithText(TextButton, 'Segna come rimborsato')),
    );
    await settle(tester);
    expect(transferRow('um', 'ug'), findsNothing);
    await close(tester);
  });

  testWidgets('nell’elenco dei saldi la mia riga dice "Davide (tu)"', (
    tester,
  ) async {
    await prepare(tester, () => addDinnerForOthers(db, tripId));
    await openBalances(tester);

    Finder inBalanceRow(String text) =>
        find.descendant(of: find.byType(BalanceRow), matching: find.text(text));
    expect(inBalanceRow('Davide (tu)'), findsOneWidget);
    expect(inBalanceRow('Davide'), findsNothing);
    expect(inBalanceRow('Marco'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Chi dà a chi: l’iniziale di un ex membro è grigia', (
    tester,
  ) async {
    await prepare(tester, () async {
      await addDinnerForOthers(db, tripId);
      await (db.update(db.members)..where((m) => m.id.equals('um'))).write(
        MembersCompanion(deletedAt: Value(DateTime.utc(2030, 4, 2))),
      );
    });
    await openBalances(tester);

    CircleAvatar avatar(String initial) => tester.widget<CircleAvatar>(
      find.descendant(
        of: transferRow('um', 'ud'),
        matching: find.widgetWithText(CircleAvatar, initial),
      ),
    );
    final colors = Theme.of(tester.element(transferRow('um', 'ud')))
        .colorScheme;
    expect(avatar('M').backgroundColor, colors.surfaceContainerHighest);
    expect(avatar('M').foregroundColor, colors.onSurfaceVariant);
    expect(avatar('D').backgroundColor, colors.primaryContainer);
    expect(avatar('D').foregroundColor, colors.onPrimaryContainer);
    await close(tester);
  });

  testWidgets('Chi dà a chi: l’importo prende solo la sua larghezza, allineato '
      'alla freccia', (tester) async {
    await prepare(tester, () => addDinnerForOthers(db, tripId));
    await openBalances(tester);

    final row = transferRow('um', 'ud');
    final amount = find.descendant(of: row, matching: find.text(eur(3000)));
    final box = find.ancestor(of: amount, matching: find.byType(FittedBox));
    expect(tester.getSize(box).width, tester.getSize(amount).width);
    // Il resto va alle due persone: la seconda colonna finisce 12 prima.
    final to = find
        .ancestor(
          of: find.descendant(of: row, matching: find.text('Davide (tu)')),
          matching: find.byType(Column),
        )
        .first;
    expect(
      tester.getTopRight(to).dx + 12,
      closeTo(tester.getTopLeft(amount).dx, 0.5),
    );
    final arrow = find.descendant(
      of: row,
      matching: find.byIcon(Icons.arrow_forward),
    );
    expect(
      tester.getCenter(amount).dy,
      closeTo(tester.getCenter(arrow).dy, 0.5),
    );
    await close(tester);
  });

  testWidgets('Chi dà a chi a 320 px, testo 2× e importo a sette cifre: la '
      'riga non esce', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await prepare(
      tester,
      () => addGroupExpense(
        db,
        tripId,
        amountMinor: 246913578,
        payerId: 'ud',
        between: ['um', 'ug'],
      ),
    );
    await openBalances(tester);
    tester.view.physicalSize = const Size(320, 2400);
    await settle(tester);

    expect(transferRow('um', 'ud'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('parziale 10,00 → resta Marco → Davide 20,00', (tester) async {
    await prepare(tester, () => addDinnerForOthers(db, tripId));
    await openBalances(tester);

    await tester.tap(
      find.descendant(
        of: transferRow('um', 'ud'),
        matching: find.text('Segna come rimborsato'),
      ),
    );
    await animate(tester);
    final confirm = inDialog(
      find.widgetWithText(TextButton, 'Segna come rimborsato'),
    );

    // Più dell'importo della riga o zero: non si conferma.
    await tester.enterText(inDialog(find.byType(TextField)), '30,01');
    await tester.pump();
    expect(tester.widget<TextButton>(confirm).onPressed, isNull);
    await tester.enterText(inDialog(find.byType(TextField)), '0');
    await tester.pump();
    expect(tester.widget<TextButton>(confirm).onPressed, isNull);

    await tester.enterText(inDialog(find.byType(TextField)), '10,00');
    await tester.pump();
    await tester.tap(confirm);
    await settle(tester);

    expect(
      find.descendant(
        of: transferRow('um', 'ud'),
        matching: find.text(eur(2000)),
      ),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('viaggio non condiviso, da un link diretto: pagina vuota', (
    tester,
  ) async {
    await prepare(tester, () async {
      await addDinnerForOthers(db, tripId);
      await (db.update(db.trips)..where((t) => t.id.equals(tripId))).write(
        const TripsCompanion(sharedAt: Value(null)),
      );
    });
    await openBalances(tester);

    expect(find.byType(BalancesScreen), findsOneWidget);
    expect(find.text('Siete pari'), findsNothing);
    expect(find.text('Chi dà a chi'), findsNothing);
    expect(find.text('Davide'), findsNothing);
    expect(find.text('Segna come rimborsato'), findsNothing);
    await close(tester);
  });

  testWidgets('un solo membro: Siete pari', (tester) async {
    await prepare(
      tester,
      () => addGroupExpense(
        db,
        tripId,
        amountMinor: 1000,
        payerId: 'ud',
        between: ['ud'],
      ),
      others: const [],
    );
    await openBalances(tester);

    final even = tester.widget<Text>(find.text('Siete pari'));
    final theme = Theme.of(tester.element(find.text('Siete pari')));
    expect(even.style, theme.textTheme.bodyLarge);
    final icon = tester.widget<Icon>(find.byIcon(Icons.check_circle_outline));
    expect(icon.size, 64);
    expect(icon.color, theme.colorScheme.primary);
    expect(find.text('Chi dà a chi'), findsNothing);
    expect(find.text('Segna come rimborsato'), findsNothing);
    await close(tester);
  });

  testWidgets('eliminare il rimborso dal suo modulo riapre il debito', (
    tester,
  ) async {
    await prepare(tester, () async {
      await addDinnerForOthers(db, tripId);
      await addGroupSettlement(
        db,
        tripId,
        fromId: 'um',
        toId: 'ud',
        amountMinor: 3000,
      );
    });
    await open(tester, '/trips/$tripId/expenses');

    await tester.tap(find.text('Marco → Davide · rimborso'));
    await settle(tester);
    expect(find.byType(SettlementFormScreen), findsOneWidget);
    await tester.tap(find.text('Elimina rimborso'));
    await animate(tester);
    await tester.tap(inDialog(find.text('Elimina')));
    await settle(tester);
    expect(find.byType(SettlementFormScreen), findsNothing);

    await tester.tap(find.text('Vedi chi dà a chi'));
    await settle(tester);
    expect(
      find.descendant(
        of: transferRow('um', 'ud'),
        matching: find.text(eur(3000)),
      ),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('modulo del rimborso: importo cambiato, resta la differenza', (
    tester,
  ) async {
    late String id;
    await prepare(tester, () async {
      await addDinnerForOthers(db, tripId);
      id = await addGroupSettlement(
        db,
        tripId,
        fromId: 'um',
        toId: 'ud',
        amountMinor: 3000,
      );
    });
    await open(tester, '/trips/$tripId/expenses/$id');

    expect(find.byType(SettlementFormScreen), findsOneWidget);
    expect(find.text('Marco'), findsOneWidget);
    expect(find.text('Davide (tu)'), findsOneWidget);
    expect(find.text('30,00'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '10,00');
    await tester.pump();
    await tester.tap(saveButton);
    await settle(tester);

    final row = await tester.runAsync(
      () => ExpenseRepository(db).watchExpense(id).first,
    );
    expect(row!.amountMinor, 1000);
    expect(row.kind, ExpenseKind.settlement);
    await close(tester);
  });

  testWidgets('modulo del rimborso: la stessa persona da entrambi i lati '
      'non si salva', (tester) async {
    late String id;
    await prepare(tester, () async {
      await addDinnerForOthers(db, tripId);
      id = await addGroupSettlement(
        db,
        tripId,
        fromId: 'um',
        toId: 'ud',
        amountMinor: 3000,
      );
    });
    await open(tester, '/trips/$tripId/expenses/$id');

    await tester.tap(find.byKey(const ValueKey('settlement-from')));
    await animate(tester);
    await tester.tap(find.text('Davide (tu)').last);
    await animate(tester);

    expect(
      find.text('Chi dà e chi riceve devono essere diversi'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);
    await close(tester);
  });

  testWidgets('modulo del rimborso con un ex membro: in grigio, si cambia '
      'con un membro attivo', (tester) async {
    late String id;
    await prepare(tester, () async {
      await addDinnerForOthers(db, tripId);
      id = await addGroupSettlement(
        db,
        tripId,
        fromId: 'um',
        toId: 'ud',
        amountMinor: 1000,
      );
      await (db.update(db.members)..where((m) => m.id.equals('um'))).write(
        MembersCompanion(deletedAt: Value(DateTime.utc(2030, 4, 2))),
      );
    });
    await open(tester, '/trips/$tripId/expenses/$id');

    final marco = tester.widget<Text>(find.text('Marco'));
    final theme = Theme.of(tester.element(find.text('Marco')));
    expect(marco.style?.color, theme.colorScheme.onSurfaceVariant);

    await tester.tap(find.byKey(const ValueKey('settlement-from')));
    await animate(tester);
    // Nel foglio solo i membri attivi: Marco non si rimette.
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Marco'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Giulia'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Giulia'));
    await animate(tester);
    await tester.tap(saveButton);
    await settle(tester);

    final row = await tester.runAsync(
      () => ExpenseRepository(db).watchExpense(id).first,
    );
    expect(row!.payerId, 'ug');
    await close(tester);
  });
  testWidgets('pagina di una riga non ancora arrivata: quando arriva un '
      'rimborso si apre il modulo del rimborso', (tester) async {
    late Expense row;
    await prepare(tester, () async {
      final id = await addGroupSettlement(
        db,
        tripId,
        fromId: 'um',
        toId: 'ud',
        amountMinor: 1000,
      );
      row = await (db.select(
        db.expenses,
      )..where((e) => e.id.equals(id))).getSingle();
      await db.delete(db.expenses).go();
    });
    await open(tester, '/trips/$tripId/expenses/${row.id}');
    expect(find.text('Questa spesa non esiste più'), findsOneWidget);

    // La riga arriva con la sincronizzazione.
    await tester.runAsync(() => db.into(db.expenses).insert(row));
    await settle(tester);

    expect(find.byType(SettlementFormScreen), findsOneWidget);
    expect(find.byType(ExpenseFormScreen), findsNothing);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  test('saldi a parità di importo e di nome: ordine per id', () {
    String sameName(String id) => 'Marco';
    for (final balances in [
      {'ua': -500, 'ub': -500},
      {'ub': -500, 'ua': -500},
    ]) {
      expect(sortedBalances(balances, sameName).map((e) => e.key), [
        'ua',
        'ub',
      ]);
    }
  });
}
