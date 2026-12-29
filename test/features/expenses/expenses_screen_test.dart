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
import 'package:tplanner/features/expenses/data/expense_split.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/expenses/data/fx_rate_source.dart';
import 'package:tplanner/core/widgets/app_navigation_bar.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/features/expenses/ui/expense_form_screen.dart';
import 'package:tplanner/features/expenses/ui/expense_summary_card.dart';
import 'package:tplanner/features/expenses/ui/expense_tile.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';
import 'package:tplanner/features/expenses/ui/balances_card.dart';

import '../../helpers/group_expenses.dart';

/// Fonte dei cambi finta: [rate] null = offline.
class _FakeSource implements FxRateSource {
  double? rate;

  @override
  Future<FetchedRate> fetch({
    required String from,
    required String to,
    required DateTime date,
  }) async {
    final r = rate;
    if (r == null) throw const FxRateUnavailableException('offline');
    return FetchedRate(rate: r, rateDate: date);
  }
}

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

  Future<void> open(
    WidgetTester tester, {
    Size? size,
    FxRateSource? source,
    FxRateSource? market,
  }) async {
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
          if (source != null) fxRateSourceProvider.overrideWithValue(source),
          if (market != null)
            marketRateSourceProvider.overrideWithValue(market),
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

  Future<void> addProvisional(WidgetTester tester) async {
    await tester.runAsync(
      () => ExpenseRepository(db).createExpense(
        tripId: tripId,
        amountMinor: 1000,
        currency: 'EUR',
        baseAmountMinor: 1600,
        fxRateToBase: 160,
        fxRateDate: DateTime.utc(2030, 3, 28),
        fxSource: FxSource.ecb,
        fxProvisional: true,
        category: ExpenseCategory.shopping,
        date: DateTime(2030, 4, 2),
        note: 'Libro',
      ),
    );
  }

  testWidgets('aprendo Spese il cambio provvisorio si aggiorna', (
    tester,
  ) async {
    await prepare(tester, withExpenses: false);
    await addProvisional(tester);
    // All'avvio niente rete: l'app parte da un'altra scheda.
    final source = _FakeSource();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => DateTime(2030, 4, 2, 9)),
          fxRateSourceProvider.overrideWithValue(source),
        ],
        child: const TPlannerApp(),
      ),
    );
    appRouter.go('/trips/$tripId/today');
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));

    // Torna la rete; si entra nella scheda Spese.
    source.rate = 170;
    appRouter.go('/trips/$tripId/expenses');
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(formatMoney(1700, 'JPY')), findsWidgets);
    expect(find.text(formatMoney(1600, 'JPY')), findsNothing);
    expect(find.text('Cambio provvisorio'), findsNothing);
    await close(tester);
  });

  testWidgets('tornando alla scheda Spese il cambio provvisorio si aggiorna', (
    tester,
  ) async {
    await prepare(tester, withExpenses: false);
    await addProvisional(tester);
    final source = _FakeSource();
    // Telefono: barra in basso.
    await open(tester, source: source, size: const Size(390, 844));
    expect(find.text('Cambio provvisorio'), findsOneWidget);

    // Si passa a Oggi, torna la rete, si torna su Spese dalla barra.
    Finder tab(String label) => find.descendant(
      of: find.byType(AppNavigationBar),
      matching: find.text(label),
    );
    await tester.tap(tab('Oggi'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));
    source.rate = 170;
    await tester.tap(tab('Spese'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(formatMoney(1700, 'JPY')), findsWidgets);
    expect(find.text('Cambio provvisorio'), findsNothing);
    await close(tester);
  });

  testWidgets('una spesa in VND provvisoria si aggiorna dal mercato', (
    tester,
  ) async {
    await prepare(tester, withExpenses: false);
    await tester.runAsync(
      () => ExpenseRepository(db).createExpense(
        tripId: tripId,
        amountMinor: 50000,
        currency: 'VND',
        baseAmountMinor: 300,
        fxRateToBase: 0.006,
        fxRateDate: DateTime.utc(2030, 3, 28),
        fxSource: FxSource.market,
        fxProvisional: true,
        category: ExpenseCategory.food,
        date: DateTime(2030, 4, 2),
        note: 'Pho',
      ),
    );
    final market = _FakeSource()..rate = 0.0062;
    await open(tester, source: _FakeSource(), market: market);

    expect(find.text(formatMoney(310, 'JPY')), findsWidgets);
    expect(find.text('Cambio provvisorio'), findsNothing);
    await close(tester);
  });

  testWidgets('tornando in primo piano il cambio provvisorio si aggiorna', (
    tester,
  ) async {
    await prepare(tester, withExpenses: false);
    await addProvisional(tester);
    final source = _FakeSource();
    await open(tester, source: source);
    expect(find.text(formatMoney(1600, 'JPY')), findsWidgets);
    expect(find.text('Cambio provvisorio'), findsOneWidget);

    // Torna la rete mentre l'app è in background.
    source.rate = 170;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(tester);

    expect(find.text(formatMoney(1700, 'JPY')), findsWidgets);
    expect(find.text('Cambio provvisorio'), findsNothing);
    await close(tester);
  });

  testWidgets('nessuna spesa: messaggio', (tester) async {
    await prepare(tester, withExpenses: false);
    await open(tester);

    expect(find.text('Nessuna spesa'), findsOneWidget);
    expect(find.text('Tocca Nuova spesa per aggiungerne una'), findsOneWidget);
    final theme = Theme.of(tester.element(find.text('Nessuna spesa')));
    final icon = tester.widget<Icon>(
      find.byIcon(Icons.payments_outlined).first,
    );
    expect(icon.size, 64);
    expect(icon.color, theme.colorScheme.primary);
    expect(
      tester.widget<Text>(find.text('Nessuna spesa')).style,
      theme.textTheme.bodyLarge,
    );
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

  group('spese di gruppo', () {
    String eur(int minor) => formatMoney(minor, 'EUR');

    Future<void> prepareGroup(
      WidgetTester tester,
      Future<void> Function() fill,
    ) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() async {
        tripId = await createGroupTrip(db);
        await fill();
      });
    }

    /// Alta, così l'elenco intero è costruito.
    Future<void> openTall(WidgetTester tester) =>
        open(tester, size: const Size(500, 2400));

    Finder inCard(Finder finder) =>
        find.descendant(of: find.byType(BalancesCard), matching: finder);

    testWidgets('viaggio non condiviso: nessuna scheda Saldi', (tester) async {
      await prepare(tester);
      await open(tester);

      expect(find.byType(BalancesCard), findsNothing);
      expect(find.text('Saldi'), findsNothing);
      expect(
        find.textContaining('Pagato da', findRichText: true),
        findsNothing,
      );
      await close(tester);
    });

    testWidgets('scheda Saldi con +42,10 / −30,00 / −12,10 nell’ordine', (
      tester,
    ) async {
      await prepareGroup(tester, () => addDinnerForOthers(db, tripId));
      await openTall(tester);

      expect(inCard(find.text('Saldi')), findsOneWidget);
      // La mia posizione in testa, a parole; io non sono nell'elenco.
      final mine = tester.getTopLeft(
        inCard(find.text('Ti devono ${eur(4210)}')),
      );
      expect(inCard(find.text('Davide')), findsNothing);
      final marco = tester.getTopLeft(inCard(find.text('Marco')));
      final giulia = tester.getTopLeft(inCard(find.text('Giulia')));
      expect(mine.dy, lessThan(marco.dy));
      expect(inCard(find.byType(Divider)), findsOneWidget);
      expect(marco.dy, lessThan(giulia.dy));
      expect(inCard(find.text('+${eur(4210)}')), findsNothing);
      expect(inCard(find.text('−${eur(3000)}')), findsOneWidget);
      expect(inCard(find.text('−${eur(1210)}')), findsOneWidget);
      expect(inCard(find.text('Vedi chi dà a chi')), findsOneWidget);
      // Davide non ha quote: la sua parte non si mostra.
      expect(find.textContaining('La tua parte del viaggio'), findsNothing);
      await close(tester);
    });

    testWidgets(
      'La tua parte del viaggio: 33,33 € dopo una spesa di 100,00 € tra 3 '
      'pagata da un altro',
      (tester) async {
        await prepareGroup(
          tester,
          () => addGroupExpense(
            db,
            tripId,
            amountMinor: 10000,
            payerId: 'um',
            between: ['ud', 'um', 'ug'],
          ),
        );
        await openTall(tester);

        expect(
          inCard(find.text('La tua parte del viaggio: ${eur(3333)}')),
          findsOneWidget,
        );
        await close(tester);
      },
    );

    testWidgets(
      'elenco: Hai prestato 66,66 € sulla propria spesa, Devi 33,33 € su '
      'quella di un altro',
      (tester) async {
        await prepareGroup(tester, () async {
          await addGroupExpense(
            db,
            tripId,
            amountMinor: 10000,
            payerId: 'ud',
            between: ['ud', 'um', 'ug'],
            note: 'Museo',
          );
          await addGroupExpense(
            db,
            tripId,
            amountMinor: 10000,
            payerId: 'um',
            between: ['ud', 'um', 'ug'],
            note: 'Taxi',
          );
        });
        await openTall(tester);

        expect(
          find.text(
            'Pagato da Davide (tu) · Hai prestato ${eur(6666)}',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.text('Pagato da Marco · Devi ${eur(3333)}', findRichText: true),
          findsOneWidget,
        );
        await close(tester);
      },
    );

    testWidgets('riga da sistemare: 2 spese, il tocco filtra l’elenco, il '
        'chip lo toglie', (tester) async {
      await prepareGroup(tester, () async {
        await addDinnerForOthers(db, tripId);
        await addGroupExpense(db, tripId, amountMinor: 500, payerId: null);
        await addGroupExpense(db, tripId, amountMinor: 700, payerId: null);
      });
      await openTall(tester);
      expect(find.byType(ExpenseTile), findsNWidgets(3));
      expect(find.byType(InputChip), findsNothing);

      await tester.tap(find.text('2 spese da sistemare: non contano'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ExpenseTile), findsNWidgets(2));
      expect(find.text('Cena'), findsNothing);
      final chip = find.widgetWithText(InputChip, 'Da sistemare');
      expect(chip, findsOneWidget);

      await tester.tap(
        find.descendant(of: chip, matching: find.byIcon(Icons.close)),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ExpenseTile), findsNWidgets(3));
      expect(find.byType(InputChip), findsNothing);

      // Anche il tocco sul chip stesso toglie il filtro.
      await tester.tap(find.text('2 spese da sistemare: non contano'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Da sistemare'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ExpenseTile), findsNWidgets(3));
      expect(find.byType(InputChip), findsNothing);
      await close(tester);
    });

    testWidgets('un rimborso non allarga il segmento «Altro» della barra', (
      tester,
    ) async {
      await prepareGroup(tester, () async {
        await addDinnerForOthers(db, tripId);
        await ExpenseRepository(db).createExpense(
          tripId: tripId,
          amountMinor: 4210,
          currency: 'EUR',
          baseAmountMinor: 4210,
          fxRateToBase: 1,
          fxRateDate: DateTime(2030, 4, 2),
          fxSource: FxSource.identity,
          category: ExpenseCategory.other,
          date: DateTime(2030, 4, 2),
        );
        await addGroupSettlement(
          db,
          tripId,
          fromId: 'um',
          toId: 'ud',
          amountMinor: 3000,
        );
      });
      await openTall(tester);

      final segments = find.descendant(
        of: find.byType(ExpenseSummaryCard),
        matching: find.byType(ColoredBox),
      );
      expect(segments, findsNWidgets(2));
      final widths = [
        for (final element in segments.evaluate())
          tester.getSize(find.byWidget(element.widget)).width,
      ];
      expect(widths.first, closeTo(widths.last, 1));
      await close(tester);
    });

    testWidgets('La tua parte non si mostra a chi ha solo pagato (100,01 € '
        'tra due altri)', (tester) async {
      await prepareGroup(
        tester,
        () => addGroupExpense(
          db,
          tripId,
          amountMinor: 10001,
          payerId: 'ud',
          between: ['um', 'ug'],
        ),
      );
      await openTall(tester);

      // Davide ha il centesimo avanzato, ma non è nella divisione.
      expect(find.textContaining('La tua parte del viaggio'), findsNothing);
      await close(tester);
    });

    testWidgets('sistemate tutte, il filtro si spegne e non torna da solo', (
      tester,
    ) async {
      late String first;
      late String second;
      await prepareGroup(tester, () async {
        await addDinnerForOthers(db, tripId);
        first = await addGroupExpense(
          db,
          tripId,
          amountMinor: 500,
          payerId: null,
        );
        second = await addGroupExpense(
          db,
          tripId,
          amountMinor: 700,
          payerId: null,
        );
      });
      await openTall(tester);
      await tester.tap(find.text('2 spese da sistemare: non contano'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ExpenseTile), findsNWidgets(2));

      // Le due spese ricevono chi ha pagato (per esempio da un altro telefono).
      Future<void> fix(String id) => ExpenseRepository(db).updateExpense(
        id,
        amountMinor: 500,
        currency: 'EUR',
        baseAmountMinor: 500,
        fxRateToBase: 1,
        fxRateDate: DateTime(2030, 4, 2),
        fxSource: FxSource.identity,
        category: ExpenseCategory.food,
        date: DateTime(2030, 4, 2),
        payerId: 'ud',
        split: const ExpenseSplit(
          payerName: 'Davide',
          mode: SplitMode.equal,
          members: [SplitMember(id: 'ud', name: 'Davide')],
        ),
      );
      // Una scrittura alla volta, lasciando ridisegnare in mezzo.
      await tester.runAsync(() => fix(first));
      await _settle(tester);
      await tester.runAsync(() => fix(second));
      await _settle(tester);
      expect(find.byType(ExpenseTile), findsNWidgets(3));
      expect(find.byType(InputChip), findsNothing);

      // Una nuova spesa da sistemare non riaccende il filtro.
      await tester.runAsync(
        () => addGroupExpense(db, tripId, amountMinor: 900, payerId: null),
      );
      await _settle(tester);
      expect(find.byType(ExpenseTile), findsNWidgets(4));
      expect(find.byType(InputChip), findsNothing);
      await close(tester);
    });

    testWidgets('elenco svuotato con il filtro acceso: il filtro si spegne', (
      tester,
    ) async {
      await prepareGroup(
        tester,
        () => addGroupExpense(db, tripId, amountMinor: 500, payerId: null),
      );
      await openTall(tester);
      await tester.tap(find.text('1 spesa da sistemare: non conta'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(InputChip), findsOneWidget);

      await tester.runAsync(() => db.delete(db.expenses).go());
      await _settle(tester);
      expect(find.byType(ExpenseTile), findsNothing);

      // Una nuova spesa da sistemare non riaccende il filtro.
      await tester.runAsync(
        () => addGroupExpense(db, tripId, amountMinor: 900, payerId: null),
      );
      await _settle(tester);
      expect(find.byType(ExpenseTile), findsOneWidget);
      expect(find.byType(InputChip), findsNothing);
      await close(tester);
    });

    testWidgets('il rimborso nell’elenco: Marco → Davide · rimborso, fuori '
        'dal totale del giorno', (tester) async {
      await prepareGroup(tester, () async {
        await addDinnerForOthers(db, tripId);
        await addGroupSettlement(
          db,
          tripId,
          fromId: 'um',
          toId: 'ud',
          amountMinor: 3000,
        );
      });
      await openTall(tester);

      expect(find.text('Marco → Davide · rimborso'), findsOneWidget);
      expect(
        find.text('Hai ricevuto ${eur(3000)}', findRichText: true),
        findsOneWidget,
      );
      // Il giorno conta solo la cena.
      expect(
        find.descendant(
          of: find.byType(SectionHeader),
          matching: find.text(eur(4210)),
        ),
        findsOneWidget,
      );
      expect(find.text(eur(7210)), findsNothing);

      // L'importo del rimborso è in grigio; cifre tabulari per tutti.
      final theme = Theme.of(tester.element(find.byType(ExpenseTile).first));
      final settled = tester.widget<Text>(find.text(eur(3000)).last);
      expect(settled.style?.color, theme.colorScheme.onSurfaceVariant);
      const tabular = [FontFeature.tabularFigures()];
      expect(settled.style?.fontFeatures, tabular);
      final dayTotal = tester.widget<Text>(
        find.descendant(
          of: find.byType(SectionHeader),
          matching: find.text(eur(4210)),
        ),
      );
      expect(dayTotal.style?.fontFeatures, tabular);
      await close(tester);
    });

    testWidgets('la riga da sistemare dice "Divisione da sistemare", le altre '
        'no', (tester) async {
      await prepareGroup(tester, () async {
        await addDinnerForOthers(db, tripId);
        await addGroupExpense(
          db,
          tripId,
          amountMinor: 500,
          payerId: null,
          note: 'Taxi',
        );
      });
      await openTall(tester);

      final warning = find.text('Divisione da sistemare');
      expect(warning, findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ExpenseTile, 'Taxi'),
          matching: warning,
        ),
        findsOneWidget,
      );
      final theme = Theme.of(tester.element(warning));
      expect(
        tester.widget<Text>(warning).style?.color,
        theme.colorScheme.error,
      );
      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(ExpenseTile),
          matching: find.byIcon(Icons.error_outline),
        ),
      );
      expect(icon.size, 16);

      // Anche con il filtro.
      await tester.tap(find.text('1 spesa da sistemare: non conta'));
      await tester.pump(const Duration(seconds: 1));
      expect(warning, findsOneWidget);
      await close(tester);
    });

    testWidgets('viaggio non condiviso: nessuna riga da sistemare', (
      tester,
    ) async {
      await prepare(tester);
      await open(tester);

      expect(find.text('Divisione da sistemare'), findsNothing);
      await close(tester);
    });

    testWidgets('scheda Saldi: in debito dico "Devi", in errore', (
      tester,
    ) async {
      await prepareGroup(
        tester,
        () => addGroupExpense(
          db,
          tripId,
          amountMinor: 3000,
          payerId: 'um',
          between: ['ud'],
        ),
      );
      await openTall(tester);

      final text = tester.widget<Text>(inCard(find.text('Devi ${eur(3000)}')));
      final theme = Theme.of(tester.element(find.byType(BalancesCard)));
      expect(text.style?.color, theme.colorScheme.error);
      expect(text.style?.fontSize, theme.textTheme.headlineSmall?.fontSize);
      await close(tester);
    });

    testWidgets('scheda Saldi: non sono in nessuna spesa → "Sei pari"', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await prepareGroup(
        tester,
        () => addGroupExpense(
          db,
          tripId,
          amountMinor: 2000,
          payerId: 'um',
          between: ['ug'],
        ),
      );
      await openTall(tester);

      final text = tester.widget<Text>(inCard(find.text('Sei pari')));
      final theme = Theme.of(tester.element(find.byType(BalancesCard)));
      expect(text.style?.color, theme.colorScheme.onSurface);
      expect(
        find.bySemanticsLabel('Marco riceve ${eur(2000)}'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Giulia dà ${eur(2000)}'), findsOneWidget);
      semantics.dispose();
      await close(tester);
    });
  });
}
