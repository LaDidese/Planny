import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/money/money.dart';
import 'package:tplanner/core/utils/clock.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/features/expenses/ui/expense_form_screen.dart';
import 'package:tplanner/features/expenses/ui/expense_summary_card.dart';
import 'package:tplanner/features/expenses/ui/expense_tile.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  late AppDatabase db;
  late String tripId;

  Future<void> prepare(WidgetTester tester, {bool withExpenses = true}) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      tripId = await TripRepository(db).createTrip(
        title: 'Giappone 2030',
        destination: 'Tokyo',
        startDate: DateTime(2030, 4, 1),
        endDate: DateTime(2030, 4, 14),
        timeZone: 'Asia/Tokyo',
        baseCurrency: 'JPY',
      );
      if (!withExpenses) return;
      final expenses = ExpenseRepository(db);
      await expenses.createExpense(
        tripId: tripId,
        amountMinor: 1200,
        currency: 'JPY',
        baseAmountMinor: 1200,
        fxRateToBase: 1,
        fxRateDate: DateTime.utc(2030, 4, 1),
        fxSource: FxSource.identity,
        category: ExpenseCategory.food,
        date: DateTime(2030, 4, 1),
        note: 'Ramen',
      );
      await expenses.createExpense(
        tripId: tripId,
        amountMinor: 1250,
        currency: 'EUR',
        baseAmountMinor: 2030,
        fxRateToBase: 162.4,
        fxRateDate: DateTime.utc(2030, 4, 2),
        fxSource: FxSource.ecb,
        category: ExpenseCategory.transport,
        date: DateTime(2030, 4, 2),
      );
    });
  }

  Future<void> open(WidgetTester tester, {Size? size}) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => DateTime(2030, 4, 2, 9)),
        ],
        child: const TPlannerApp(),
      ),
    );
    appRouter.go('/trips/$tripId/expenses');
    await _settle(tester);
    // Il router è unico per tutti i test: lascia finire le animazioni.
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  }

  testWidgets('totale, righe, importo originale e percentuali', (tester) async {
    await prepare(tester);
    await open(tester);

    expect(find.text(formatMoney(3230, 'JPY')), findsOneWidget);
    expect(find.byType(ExpenseTile), findsNWidgets(2));
    expect(find.text('Ramen'), findsOneWidget);
    // La riga senza nota prende il nome della categoria.
    expect(
      find.descendant(
        of: find.byType(ExpenseTile),
        matching: find.text('Trasporti'),
      ),
      findsOneWidget,
    );
    expect(find.text(formatMoney(1250, 'EUR')), findsOneWidget);
    expect(find.text('Trasporti 63% · Cibo 37%'), findsOneWidget);
    // Il giorno della seconda spesa è oggi (orologio fissato al 2 aprile).
    expect(
      find.descendant(
        of: find.byType(SectionHeader),
        matching: find.text('Oggi'),
      ),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('la barra delle categorie si legge con VoiceOver', (
    tester,
  ) async {
    await prepare(tester);
    final semantics = tester.ensureSemantics();
    await open(tester);

    expect(find.bySemanticsLabel('Trasporti 63% · Cibo 37%'), findsWidgets);
    semantics.dispose();
    await close(tester);
  });

  testWidgets('i segmenti della barra sono alti 12 e si vedono', (
    tester,
  ) async {
    await prepare(tester);
    await open(tester);

    final segments = find.descendant(
      of: find.byType(ExpenseSummaryCard),
      matching: find.byType(ColoredBox),
    );
    expect(segments, findsNWidgets(2));
    for (final element in segments.evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      expect(size.height, 12);
      expect(size.width, greaterThan(0));
    }
    await close(tester);
  });

  testWidgets('nessuna spesa: messaggio', (tester) async {
    await prepare(tester, withExpenses: false);
    await open(tester);

    expect(find.text('Nessuna spesa'), findsOneWidget);
    expect(find.text('Tocca Nuova spesa per aggiungerne una'), findsOneWidget);
    expect(find.byType(ExpenseSummaryCard), findsNothing);
    await close(tester);
  });

  testWidgets('"Nuova spesa" apre il modulo', (tester) async {
    await prepare(tester, withExpenses: false);
    await open(tester);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Nuova spesa'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));

    final form = tester.widget<ExpenseFormScreen>(
      find.byType(ExpenseFormScreen),
    );
    expect(form.tripId, tripId);
    expect(form.expenseId, isNull);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Nuova spesa'),
      ),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('iPad: card del totale nella colonna da 840, FAB dentro', (
    tester,
  ) async {
    await prepare(tester);
    await open(tester, size: const Size(1024, 1366));

    final rail = tester.getRect(find.byType(NavigationRail));
    final center = (rail.right + 1024) / 2;
    final card = tester.getRect(find.byType(ExpenseSummaryCard));
    expect(card.width, lessThanOrEqualTo(840));
    expect(card.center.dx, closeTo(center, 1));
    final fab = tester.getRect(find.byType(FloatingActionButton).hitTestable());
    expect(fab.right, lessThanOrEqualTo(center + 420 + 0.5));
    await close(tester);
  });
}
