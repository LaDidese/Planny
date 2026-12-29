import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/money/money.dart';
import 'package:tplanner/core/utils/clock.dart';
import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/documents/data/document_source_picker.dart';
import 'package:tplanner/features/expenses/data/expense_providers.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expense_split.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/expenses/data/fx_rate_source.dart';
import 'package:tplanner/features/expenses/data/receipt_files.dart';
import 'package:tplanner/features/expenses/ui/expense_form_screen.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

import '../../helpers/localized_app.dart';
import '../../helpers/shared_trip.dart';
import '../documents/documents_test_helpers.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
);

/// Fonte dei cambi finta: risponde con [rate] (null = offline) e conta.
class _FakeSource implements FxRateSource {
  double? rate;
  int calls = 0;

  @override
  Future<FetchedRate> fetch({
    required String from,
    required String to,
    required DateTime date,
  }) async {
    calls++;
    final r = rate;
    if (r == null) throw const FxRateUnavailableException('offline');
    return FetchedRate(rate: r, rateDate: DateTime.utc(2030, 4, 1));
  }
}

void main() {
  late AppDatabase db;
  late Directory tmp;
  late Directory base;
  late DocumentFileStore store;
  late _FakeSource source;
  late _FakeSource market;
  late FakeDocumentSourcePicker picker;
  late String tripId;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tplanner_expense_form_');
    base = Directory('${tmp.path}/app')..createSync();
    store = DocumentFileStore(() async => base, folder: 'receipts');
    source = _FakeSource();
    market = _FakeSource();
    picker = FakeDocumentSourcePicker();
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Directory receiptsDir() => Directory('${base.path}/receipts');

  List<String> receiptFiles() => receiptsDir().existsSync()
      ? [for (final f in receiptsDir().listSync()) f.path.split('/').last]
      : [];

  Future<void> prepare(WidgetTester tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    tripId = (await tester.runAsync(
      () => TripRepository(db).createTrip(
        title: 'Giappone 2030',
        destination: 'Tokyo',
        startDate: DateTime(2030, 4, 1),
        endDate: DateTime(2030, 4, 14),
        timeZone: 'Asia/Tokyo',
        baseCurrency: 'JPY',
      ),
    ))!;
  }

  Future<String> addExpense(
    WidgetTester tester, {
    String currency = 'EUR',
    double rate = 160,
    FxSource fxSource = FxSource.manual,
    bool provisional = false,
    bool withReceipt = false,
  }) async {
    String? receipt;
    if (withReceipt) {
      final path = writeSource(tmp, 'vecchio.png', _png);
      receipt = await tester.runAsync(() => ReceiptFiles(store).import(path));
    }
    return (await tester.runAsync(
      () => ExpenseRepository(db).createExpense(
        tripId: tripId,
        amountMinor: 1250,
        currency: currency,
        baseAmountMinor: 2000,
        fxRateToBase: rate,
        fxRateDate: DateTime.utc(2030, 4, 2),
        fxSource: fxSource,
        fxProvisional: provisional,
        category: ExpenseCategory.transport,
        date: DateTime(2030, 4, 2),
        receiptFileName: receipt,
      ),
    ))!;
  }

  Future<void> open(WidgetTester tester, {String? expenseId}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => DateTime(2030, 4, 2, 9)),
          fxRateSourceProvider.overrideWithValue(source),
          marketRateSourceProvider.overrideWithValue(market),
          receiptFileStoreProvider.overrideWithValue(store),
          documentSourcePickerProvider.overrideWithValue(picker),
        ],
        child: localizedApp(const Scaffold(body: Text('Pagina sotto'))),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ExpenseFormScreen(tripId: tripId, expenseId: expenseId),
          ),
        );
    await settleIo(tester);
  }

  Future<List<Expense>> saved(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.expenses).get()))!;

  Finder amountField() => find.byKey(const ValueKey('expense-amount'));

  Finder rateField() => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(TextField),
  );

  Future<void> tapSave(WidgetTester tester) async {
    await tester.tap(
      find.descendant(of: find.byType(AppBar), matching: find.text('Salva')),
    );
    await settleIo(tester);
  }

  Future<void> chooseCategory(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(ChoiceChip, label));
    await tester.pump();
  }

  Future<void> chooseCurrency(WidgetTester tester, String code) async {
    await tester.tap(find.byKey(const ValueKey('expense-currency')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      code,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(of: find.text(code), matching: find.byType(ListTile)).last,
    );
    await settleIo(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settleIo(tester);
    await tester.runAsync(db.close);
  }

  testWidgets('nella valuta del viaggio: cambio 1, identity', (tester) async {
    await prepare(tester);
    await open(tester);

    expect(find.text('Nuova spesa'), findsOneWidget);
    await tester.enterText(amountField(), '1200');
    await chooseCategory(tester, 'Cibo');
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.amountMinor, 1200);
    expect(e.currency, 'JPY');
    expect(e.baseAmountMinor, 1200);
    expect(e.fxSource, FxSource.identity);
    expect(e.category, ExpenseCategory.food);
    // Viaggio in corso: la data proposta è oggi.
    expect(e.date, DateTime.utc(2030, 4, 2));
    expect(source.calls, 0);
    expect(find.text('Pagina sotto'), findsOneWidget);
    await close(tester);
  });

  testWidgets('in euro con il servizio: "aggiornato", base convertita', (
    tester,
  ) async {
    await prepare(tester);
    source.rate = 162.4;
    await open(tester);

    await chooseCurrency(tester, 'EUR');
    expect(find.textContaining('aggiornato'), findsOneWidget);
    await tester.enterText(amountField(), '12,50');
    await tester.pump();
    expect(find.textContaining('2.030'), findsOneWidget);
    await chooseCategory(tester, 'Trasporti');
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.currency, 'EUR');
    expect(e.amountMinor, 1250);
    expect(e.baseAmountMinor, 2030);
    expect(e.fxRateToBase, 162.4);
    expect(e.fxSource, FxSource.ecb);
    expect(e.fxProvisional, isFalse, reason: 'appena scaricato');
    await close(tester);
  });

  testWidgets('offline con un cambio salvato: "ultimo salvato"', (
    tester,
  ) async {
    await prepare(tester);
    await tester.runAsync(
      () => db
          .into(db.fxRates)
          .insert(
            FxRatesCompanion.insert(
              fromCurrency: 'EUR',
              toCurrency: 'JPY',
              rateDate: DateTime.utc(2030, 3, 30),
              rate: 161,
            ),
          ),
    );
    await open(tester);

    await chooseCurrency(tester, 'EUR');
    expect(find.textContaining('ultimo salvato'), findsOneWidget);
    await tester.enterText(amountField(), '10');
    await chooseCategory(tester, 'Cibo');
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.fxRateToBase, 161);
    expect(e.baseAmountMinor, 1610);
    expect(e.fxSource, FxSource.ecb);
    expect(e.fxProvisional, isTrue, reason: 'ultimo salvato');
    await close(tester);
  });

  testWidgets('offline senza cambi: "Serve un cambio", poi cambio a mano', (
    tester,
  ) async {
    await prepare(tester);
    await open(tester);

    await chooseCurrency(tester, 'EUR');
    expect(
      find.text('Nessun cambio disponibile offline: scrivilo tu'),
      findsOneWidget,
    );
    await tester.enterText(amountField(), '12,50');
    await chooseCategory(tester, 'Cibo');
    await tapSave(tester);
    expect(find.text('Serve un cambio'), findsOneWidget);
    expect(await saved(tester), isEmpty);

    await tester.tap(find.text('Scrivi cambio'));
    await tester.pumpAndSettle();
    // Senza un cambio noto si parte da "1 JPY in EUR": si inverte.
    expect(find.text('1 JPY in EUR'), findsOneWidget);
    await tester.tap(find.byTooltip('Inverti'));
    await tester.pump();
    expect(find.text('1 EUR in JPY'), findsOneWidget);
    await tester.enterText(rateField(), '160');
    await tester.pump();
    // Anteprima in diretta: un errore di verso si vede subito.
    expect(
      find.text('${formatMoney(1250, 'EUR')} ≈ ${formatMoney(2000, 'JPY')}'),
      findsOneWidget,
    );
    await tester.tap(find.text('Usa'));
    await tester.pumpAndSettle();
    expect(find.textContaining('manuale'), findsOneWidget);
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.fxSource, FxSource.manual);
    expect(e.fxRateToBase, 160);
    expect(e.baseAmountMinor, 2000);
    expect(e.fxProvisional, isFalse, reason: 'a mano');
    await close(tester);
  });

  testWidgets('cambio a mano nell’altro verso: 1 JPY = 0,00625 EUR', (
    tester,
  ) async {
    await prepare(tester);
    await open(tester);

    await chooseCurrency(tester, 'EUR');
    await tester.enterText(amountField(), '12,50');
    await chooseCategory(tester, 'Cibo');
    await tester.tap(find.text('Scrivi cambio'));
    await tester.pumpAndSettle();
    await tester.enterText(rateField(), '0.00625');
    await tester.pump();
    expect(find.text('0,00625'), findsOneWidget, reason: 'punto → virgola');
    await tester.tap(find.text('Usa'));
    await tester.pumpAndSettle();
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.fxRateToBase, closeTo(160, 1e-9));
    expect(e.baseAmountMinor, 2000);
    await close(tester);
  });

  testWidgets('offline: il dialogo propone l’ultimo cambio scritto a mano', (
    tester,
  ) async {
    await prepare(tester);
    await addExpense(tester, currency: 'EUR', rate: 160);
    await open(tester);

    // La valuta proposta è quella dell'ultima spesa: EUR, offline.
    await tester.tap(find.text('Scrivi cambio'));
    await tester.pumpAndSettle();
    expect(find.text('1 EUR in JPY'), findsOneWidget);
    expect(tester.widget<TextField>(rateField()).controller!.text, '160');
    await close(tester);
  });

  testWidgets('Correggi: il cambio noto si mostra nel verso sopra 1', (
    tester,
  ) async {
    await prepare(tester);
    source.rate = 0.00625;
    await open(tester);

    await chooseCurrency(tester, 'EUR');
    // 1 EUR = 0,00625 JPY sarebbe illeggibile: si mostra 1 JPY = 160 EUR.
    expect(find.textContaining('1 JPY = 160 EUR'), findsOneWidget);
    await tester.tap(find.text('Correggi'));
    await tester.pumpAndSettle();
    expect(find.text('1 JPY in EUR'), findsOneWidget);
    expect(tester.widget<TextField>(rateField()).controller!.text, '160');
    await close(tester);
  });

  testWidgets('nel dialogo del cambio le lettere non entrano', (tester) async {
    await prepare(tester);
    await open(tester);

    await chooseCurrency(tester, 'EUR');
    await tester.tap(find.text('Scrivi cambio'));
    await tester.pumpAndSettle();
    await tester.enterText(rateField(), '1a6b0');
    await tester.pump();
    expect(find.text('160'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Aggiorna cambio: da "ultimo salvato" ad "aggiornato"', (
    tester,
  ) async {
    await prepare(tester);
    await tester.runAsync(
      () => db
          .into(db.fxRates)
          .insert(
            FxRatesCompanion.insert(
              fromCurrency: 'EUR',
              toCurrency: 'JPY',
              rateDate: DateTime.utc(2030, 3, 30),
              rate: 161,
            ),
          ),
    );
    await open(tester);
    await chooseCurrency(tester, 'EUR');
    expect(find.textContaining('ultimo salvato'), findsOneWidget);
    await tester.enterText(amountField(), '10');
    await chooseCategory(tester, 'Cibo');

    // Torna la rete: dal dialogo si forza il cambio del giorno.
    source.rate = 165;
    await tester.tap(find.text('Correggi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aggiorna cambio'));
    await settleIo(tester);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('aggiornato'), findsOneWidget);
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.fxSource, FxSource.ecb);
    expect(e.fxRateToBase, 165);
    expect(e.baseAmountMinor, 1650);
    expect(e.fxProvisional, isFalse);
    await close(tester);
  });

  testWidgets('Aggiorna cambio senza rete: avviso, il dialogo resta', (
    tester,
  ) async {
    await prepare(tester);
    await open(tester);
    await chooseCurrency(tester, 'EUR');

    await tester.tap(find.text('Scrivi cambio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aggiorna cambio'));
    await settleIo(tester);
    await tester.pump();

    expect(find.text('Nessuna connessione: riprova più tardi'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    // Si può ancora scrivere a mano.
    await tester.enterText(rateField(), '1');
    await tester.tap(find.byTooltip('Inverti'));
    await tester.enterText(rateField(), '160');
    await tester.tap(find.text('Usa'));
    await tester.pumpAndSettle();
    expect(find.textContaining('manuale'), findsOneWidget);
    await close(tester);
  });

  testWidgets('VND con la rete: cambio di mercato, "aggiornato"', (
    tester,
  ) async {
    await prepare(tester);
    market.rate = 0.0062;
    await open(tester);
    await chooseCurrency(tester, 'VND');

    expect(find.textContaining('mercato'), findsOneWidget);
    expect(find.textContaining('aggiornato'), findsOneWidget);
    expect(source.calls, 0, reason: 'il VND non si chiede alla BCE');
    await tester.enterText(amountField(), '50000');
    await chooseCategory(tester, 'Cibo');
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.fxSource, FxSource.market);
    expect(e.fxRateToBase, 0.0062);
    expect(e.baseAmountMinor, 310);
    expect(e.fxProvisional, isFalse);
    await close(tester);
  });

  testWidgets('Aggiorna cambio: c’è anche per il VND e scarica dal mercato', (
    tester,
  ) async {
    await prepare(tester);
    await open(tester);
    await chooseCurrency(tester, 'VND');

    await tester.tap(find.text('Scrivi cambio'));
    await tester.pumpAndSettle();
    market.rate = 0.0062;
    await tester.tap(find.text('Aggiorna cambio'));
    await settleIo(tester);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('mercato'), findsOneWidget);
    expect(find.textContaining('aggiornato'), findsOneWidget);
    await close(tester);
  });

  testWidgets(
    'modifica con cambio a mano: Aggiorna lo sostituisce con la BCE',
    (tester) async {
      await prepare(tester);
      final id = await addExpense(tester);
      await open(tester, expenseId: id);
      expect(source.calls, 0);

      source.rate = 170;
      await tester.tap(find.text('Correggi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aggiorna cambio'));
      await settleIo(tester);
      await tester.pumpAndSettle();
      await tapSave(tester);

      final e = (await saved(tester)).single;
      expect(e.fxSource, FxSource.ecb);
      expect(e.fxRateToBase, 170);
      expect(e.baseAmountMinor, 2125);
      expect(e.fxProvisional, isFalse);
      await close(tester);
    },
  );

  testWidgets('senza categoria: "Scegli una categoria", niente salvato', (
    tester,
  ) async {
    await prepare(tester);
    await open(tester);

    await tester.enterText(amountField(), '1200');
    await tapSave(tester);

    expect(find.text('Scegli una categoria'), findsOneWidget);
    expect(await saved(tester), isEmpty);
    await close(tester);
  });

  testWidgets('importo non valido: errore sotto il campo', (tester) async {
    await prepare(tester);
    await open(tester);

    await tester.enterText(amountField(), '12,5');
    await chooseCategory(tester, 'Cibo');
    await tapSave(tester);

    expect(find.text('Scrivi un importo valido'), findsOneWidget);
    expect(await saved(tester), isEmpty);
    await close(tester);
  });

  testWidgets('importo: tastiera numerica e niente lettere', (tester) async {
    await prepare(tester);
    await open(tester);

    final field = tester.widget<TextField>(
      find.descendant(of: amountField(), matching: find.byType(TextField)),
    );
    expect(
      field.keyboardType,
      const TextInputType.numberWithOptions(decimal: true),
    );

    // Yen, senza decimali: il punto è delle migliaia e sparisce.
    await tester.enterText(amountField(), '1abc.2x00');
    await tester.pump();
    expect(find.text('1200'), findsOneWidget);

    // Euro: il punto diventa la virgola dei decimali.
    await chooseCurrency(tester, 'EUR');
    await tester.enterText(amountField(), '12abc.5x0');
    await tester.pump();
    expect(find.text('12,50'), findsOneWidget);
    await close(tester);
  });

  testWidgets('la tastiera dell’importo si chiude toccando fuori o scorrendo', (
    tester,
  ) async {
    await prepare(tester);
    await open(tester);

    final field = find.descendant(
      of: amountField(),
      matching: find.byType(EditableText),
    );
    bool focused() => tester.widget<EditableText>(field).focusNode.hasFocus;
    expect(focused(), isTrue, reason: 'nuova spesa: cursore già nel campo');

    await tester.tap(find.text('Categoria'));
    await tester.pump();
    expect(focused(), isFalse);

    final list = tester.widget<ListView>(
      find.descendant(
        of: find.byType(ExpenseFormScreen),
        matching: find.byType(ListView),
      ),
    );
    expect(
      list.keyboardDismissBehavior,
      ScrollViewKeyboardDismissBehavior.onDrag,
    );
    await close(tester);
  });

  testWidgets('modifica con cambio manuale: cambia solo l’importo', (
    tester,
  ) async {
    await prepare(tester);
    final id = await addExpense(tester);
    source.rate = 170;
    await open(tester, expenseId: id);

    expect(find.text('Modifica spesa'), findsOneWidget);
    expect(find.textContaining('manuale'), findsOneWidget);
    await tester.enterText(amountField(), '20');
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.amountMinor, 2000);
    expect(e.fxSource, FxSource.manual);
    expect(e.fxRateToBase, 160);
    expect(e.baseAmountMinor, 3200);
    expect(source.calls, 0);
    await close(tester);
  });

  testWidgets('modifica di una provvisoria cambiando l’importo: resta tale', (
    tester,
  ) async {
    await prepare(tester);
    final id = await addExpense(
      tester,
      fxSource: FxSource.ecb,
      rate: 161,
      provisional: true,
    );
    await open(tester, expenseId: id);

    await tester.enterText(amountField(), '20');
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.fxRateToBase, 161);
    expect(e.fxProvisional, isTrue);
    expect(source.calls, 0);
    await close(tester);
  });

  testWidgets('modifica di una provvisoria con il cambio a mano: definitiva', (
    tester,
  ) async {
    await prepare(tester);
    final id = await addExpense(
      tester,
      fxSource: FxSource.ecb,
      rate: 161,
      provisional: true,
    );
    await open(tester, expenseId: id);

    await tester.tap(find.text('Correggi'));
    await tester.pumpAndSettle();
    await tester.enterText(rateField(), '165');
    await tester.tap(find.text('Usa'));
    await tester.pumpAndSettle();
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.fxSource, FxSource.manual);
    expect(e.fxRateToBase, 165);
    expect(e.fxProvisional, isFalse);
    await close(tester);
  });

  testWidgets('modifica: cambiando valuta il cambio si richiede', (
    tester,
  ) async {
    await prepare(tester);
    final id = await addExpense(tester);
    source.rate = 150;
    await open(tester, expenseId: id);

    await chooseCurrency(tester, 'USD');
    expect(source.calls, 1);
    await tapSave(tester);

    final e = (await saved(tester)).single;
    expect(e.currency, 'USD');
    expect(e.fxSource, FxSource.ecb);
    expect(e.fxRateToBase, 150);
    await close(tester);
  });

  testWidgets('modifica: Elimina chiede conferma e toglie la spesa', (
    tester,
  ) async {
    await prepare(tester);
    final id = await addExpense(tester);
    await open(tester, expenseId: id);

    await tester.ensureVisible(find.text('Elimina spesa'));
    await tester.tap(find.text('Elimina spesa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Elimina'));
    await settleIo(tester);

    expect((await saved(tester)).single.deletedAt, isNotNull);
    expect(find.text('Pagina sotto'), findsOneWidget);
    await close(tester);
  });

  group('scontrino', () {
    Future<void> attach(WidgetTester tester, String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Da File'));
      await settleIo(tester);
    }

    testWidgets('aggiunto e salvato: nome nella spesa, file presente', (
      tester,
    ) async {
      await prepare(tester);
      picker.file = writeSource(tmp, 'scontrino.png', _png);
      await open(tester);

      await tester.enterText(amountField(), '1200');
      await chooseCategory(tester, 'Cibo');
      await attach(tester, 'Allega scontrino');
      await tapSave(tester);

      final e = (await saved(tester)).single;
      expect(e.receiptFileName, isNotNull);
      expect(receiptFiles(), [e.receiptFileName]);
      await close(tester);
    });

    testWidgets('sostituito e chiuso con la X: resta il vecchio', (
      tester,
    ) async {
      await prepare(tester);
      final id = await addExpense(tester, withReceipt: true);
      final old = (await saved(tester)).single.receiptFileName!;
      picker.file = writeSource(tmp, 'nuovo.png', _png);
      await open(tester, expenseId: id);

      await attach(tester, 'Sostituisci');
      expect(receiptFiles(), hasLength(2));
      await tester.tap(find.byTooltip('Chiudi'));
      await settleIo(tester);

      expect(receiptFiles(), [old]);
      expect((await saved(tester)).single.receiptFileName, old);
      await close(tester);
    });

    testWidgets('sostituito e salvato: il vecchio non c’è più', (tester) async {
      await prepare(tester);
      final id = await addExpense(tester, withReceipt: true);
      final old = (await saved(tester)).single.receiptFileName!;
      picker.file = writeSource(tmp, 'nuovo.png', _png);
      await open(tester, expenseId: id);

      await attach(tester, 'Sostituisci');
      await tapSave(tester);

      final now = (await saved(tester)).single.receiptFileName!;
      expect(now, isNot(old));
      expect(receiptFiles(), [now]);
      await close(tester);
    });

    testWidgets('tolto e salvato: niente scontrino, file cancellato', (
      tester,
    ) async {
      await prepare(tester);
      final id = await addExpense(tester, withReceipt: true);
      await open(tester, expenseId: id);

      await tester.ensureVisible(find.text('Togli'));
      await tester.tap(find.text('Togli'));
      await tester.pump();
      await tapSave(tester);

      expect((await saved(tester)).single.receiptFileName, isNull);
      expect(receiptFiles(), isEmpty);
      await close(tester);
    });
  });

  group('spese di gruppo', () {
    /// Viaggio in euro condiviso: questo telefono è di Anna (`ua`), c'è
    /// anche Marco (`um`).
    Future<void> prepareShared(WidgetTester tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      db = AppDatabase(NativeDatabase.memory());
      tripId = (await tester.runAsync(() async {
        final id = await TripRepository(db).createTrip(
          title: 'Lisbona',
          destination: 'Lisbona',
          startDate: DateTime(2030, 4, 1),
          endDate: DateTime(2030, 4, 14),
          timeZone: 'Europe/Lisbon',
          baseCurrency: 'EUR',
        );
        await shareTrip(db, id);
        return id;
      }))!;
    }

    Future<String> addShared(
      WidgetTester tester, {
      int amountMinor = 3000,
      String? payerId,
      String? split,
    }) async {
      return (await tester.runAsync(() async {
        final id = await ExpenseRepository(db).createExpense(
          tripId: tripId,
          amountMinor: amountMinor,
          currency: 'EUR',
          baseAmountMinor: amountMinor,
          fxRateToBase: 1,
          fxRateDate: DateTime.utc(2030, 4, 2),
          fxSource: FxSource.identity,
          category: ExpenseCategory.food,
          date: DateTime(2030, 4, 2),
        );
        await (db.update(db.expenses)..where((e) => e.id.equals(id))).write(
          ExpensesCompanion(payerId: Value(payerId), split: Value(split)),
        );
        return id;
      }))!;
    }

    Future<void> removeMember(WidgetTester tester, String id) async {
      await tester.runAsync(
        () => (db.update(db.members)..where((m) => m.id.equals(id))).write(
          MembersCompanion(deletedAt: Value(DateTime.utc(2030, 4, 3))),
        ),
      );
    }

    Finder saveButton() =>
        find.descendant(of: find.byType(AppBar), matching: find.text('Salva'));

    bool saveEnabled(WidgetTester tester) =>
        tester
            .widget<TextButton>(
              find.ancestor(
                of: saveButton(),
                matching: find.byType(TextButton),
              ),
            )
            .onPressed !=
        null;

    Future<void> openSplit(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('expense-split')));
      await tester.pumpAndSettle();
    }

    Future<void> closeSheet(WidgetTester tester) async {
      await tester.tap(find.text('Fatto'));
      await tester.pumpAndSettle();
    }

    Finder splitAmount(String id) => find.byKey(ValueKey('split-amount-$id'));

    Finder person(String id) => find.byKey(ValueKey('split-person-$id'));

    CheckboxListTile checkbox(WidgetTester tester, String id) =>
        tester.widget<CheckboxListTile>(
          find.descendant(
            of: person(id),
            matching: find.byType(CheckboxListTile),
          ),
        );

    ExpenseSplit savedSplit(Expense e) => ExpenseSplit.tryDecode(e.split)!;

    testWidgets('viaggio non condiviso: niente Pagato da né Diviso tra', (
      tester,
    ) async {
      await prepare(tester);
      await open(tester);

      expect(find.text('Pagato da'), findsNothing);
      expect(find.text('Diviso tra'), findsNothing);
      await close(tester);
    });

    testWidgets(
      'nuova spesa condivisa: salvo solo l’importo → payerId mio, split equal su tutti',
      (tester) async {
        await prepareShared(tester);
        await open(tester);

        expect(find.text('Pagato da'), findsOneWidget);
        expect(find.text('Anna (tu)'), findsOneWidget);
        expect(find.text('Tutti (2) · in parti uguali'), findsOneWidget);
        await tester.enterText(amountField(), '30');
        await chooseCategory(tester, 'Cibo');
        await tapSave(tester);

        final e = (await saved(tester)).single;
        expect(e.payerId, 'ua');
        expect(
          savedSplit(e),
          const ExpenseSplit(
            payerName: 'Anna',
            mode: SplitMode.equal,
            members: [
              SplitMember(id: 'ua', name: 'Anna'),
              SplitMember(id: 'um', name: 'Marco'),
            ],
          ),
        );
        await close(tester);
      },
    );

    testWidgets('Pagato da: scelgo Marco dal foglio', (tester) async {
      await prepareShared(tester);
      await open(tester);

      await tester.enterText(amountField(), '30');
      await chooseCategory(tester, 'Cibo');
      await tester.tap(find.byKey(const ValueKey('expense-payer')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Marco'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      await tapSave(tester);

      final e = (await saved(tester)).single;
      expect(e.payerId, 'um');
      expect(savedSplit(e).payerName, 'Marco');
      await close(tester);
    });

    testWidgets(
      'Importi diversi: con 700+200 su 1000 Salva è disabilitato e si legge Restano 1,00 €; con 700+300 salva',
      (tester) async {
        await prepareShared(tester);
        await open(tester);

        await tester.enterText(amountField(), '10');
        await chooseCategory(tester, 'Cibo');
        await openSplit(tester);
        await tester.tap(find.text('Importi diversi'));
        await tester.pumpAndSettle();
        await tester.enterText(splitAmount('ua'), '7');
        await tester.enterText(splitAmount('um'), '2');
        await tester.pump();
        expect(find.text('Restano ${formatMoney(100, 'EUR')}'), findsWidgets);
        await closeSheet(tester);
        expect(saveEnabled(tester), isFalse);
        expect(find.text('Restano ${formatMoney(100, 'EUR')}'), findsOneWidget);

        await openSplit(tester);
        await tester.enterText(splitAmount('um'), '4');
        await tester.pump();
        expect(find.text('Troppo di ${formatMoney(100, 'EUR')}'), findsWidgets);
        await tester.enterText(splitAmount('um'), '3');
        await tester.pump();
        await closeSheet(tester);
        expect(saveEnabled(tester), isTrue);
        expect(find.text('Tutti (2) · importi diversi'), findsOneWidget);
        await tapSave(tester);

        final split = savedSplit((await saved(tester)).single);
        expect(split.mode, SplitMode.amounts);
        expect(
          {for (final m in split.members) m.id: m.amountMinor},
          {'ua': 700, 'um': 300},
        );
        await close(tester);
      },
    );

    testWidgets(
      'Importi diversi, poi l’importo passa a 1200: Salva torna disabilitato',
      (tester) async {
        await prepareShared(tester);
        await open(tester);

        await tester.enterText(amountField(), '10');
        await chooseCategory(tester, 'Cibo');
        await openSplit(tester);
        await tester.tap(find.text('Importi diversi'));
        await tester.pumpAndSettle();
        await tester.enterText(splitAmount('ua'), '7');
        await tester.enterText(splitAmount('um'), '3');
        await closeSheet(tester);
        expect(saveEnabled(tester), isTrue);

        await tester.enterText(amountField(), '12');
        await tester.pump();
        expect(saveEnabled(tester), isFalse);
        expect(find.text('Restano ${formatMoney(200, 'EUR')}'), findsOneWidget);
        await tester.tap(saveButton(), warnIfMissed: false);
        await settleIo(tester);
        expect(await saved(tester), isEmpty);
        await close(tester);
      },
    );

    testWidgets(
      'Importi diversi 7,00 + 3,00 su 10,00 €, poi la valuta passa a JPY: Salva disabilitato',
      (tester) async {
        await prepareShared(tester);
        source.rate = 160;
        await open(tester);

        await tester.enterText(amountField(), '10,00');
        await chooseCategory(tester, 'Cibo');
        await openSplit(tester);
        await tester.tap(find.text('Importi diversi'));
        await tester.pumpAndSettle();
        await tester.enterText(splitAmount('ua'), '7,00');
        await tester.enterText(splitAmount('um'), '3,00');
        await closeSheet(tester);
        expect(saveEnabled(tester), isTrue);

        await chooseCurrency(tester, 'JPY');
        expect(saveEnabled(tester), isFalse);
        await tester.tap(saveButton(), warnIfMissed: false);
        await settleIo(tester);
        expect(await saved(tester), isEmpty);
        await close(tester);
      },
    );

    testWidgets('Importi diversi con importo 0: Salva disabilitato', (
      tester,
    ) async {
      await prepareShared(tester);
      await open(tester);

      await tester.enterText(amountField(), '0');
      await chooseCategory(tester, 'Cibo');
      await openSplit(tester);
      await tester.tap(find.text('Importi diversi'));
      await tester.pumpAndSettle();
      await tester.enterText(splitAmount('ua'), '0');
      await tester.enterText(splitAmount('um'), '0');
      await closeSheet(tester);

      expect(saveEnabled(tester), isFalse);
      await close(tester);
    });

    testWidgets(
      'Quote: Davide 2, Marco 1 su 100,00 € → accanto 66,66 € e 33,33 €; salva mode shares',
      (tester) async {
        await prepareShared(tester);
        await tester.runAsync(
          () => addMember(db, tripId, 'ud', 'Davide', MemberRole.participant),
        );
        await open(tester);

        await tester.enterText(amountField(), '100');
        await chooseCategory(tester, 'Cibo');
        await openSplit(tester);
        await tester.tap(find.text('Quote'));
        await tester.pumpAndSettle();
        // Paga Anna, che non è nella divisione: il centesimo che avanza è
        // suo e non si vede accanto agli altri.
        await tester.tap(person('ua'));
        await tester.pump();
        await tester.tap(find.byTooltip('Una quota in più a Davide'));
        await tester.pump();

        expect(find.text(formatMoney(6666, 'EUR')), findsOneWidget);
        expect(find.text(formatMoney(3333, 'EUR')), findsOneWidget);
        await closeSheet(tester);
        expect(find.text('2 persone · per quote'), findsOneWidget);
        await tapSave(tester);

        final split = savedSplit((await saved(tester)).single);
        expect(split.mode, SplitMode.shares);
        expect(
          {for (final m in split.members) m.id: m.shares},
          {'ud': 2, 'um': 1},
        );
        await close(tester);
      },
    );

    testWidgets('Diviso tra: l’ultimo spuntato non si toglie', (tester) async {
      await prepareShared(tester);
      await open(tester);

      await openSplit(tester);
      await tester.tap(person('ua'));
      await tester.pump();
      final last = checkbox(tester, 'um');
      expect(last.value, isTrue);
      expect(last.onChanged, isNull);
      await close(tester);
    });

    testWidgets(
      'spesa con un ex membro: è spuntato e in grigio; tolto non torna; cambiando solo l’importo split resta con le stesse persone',
      (tester) async {
        await prepareShared(tester);
        await tester.runAsync(
          () => addMember(db, tripId, 'ul', 'Luca', MemberRole.participant),
        );
        await removeMember(tester, 'ul');
        const stored = ExpenseSplit(
          payerName: 'Luca',
          mode: SplitMode.equal,
          members: [
            SplitMember(id: 'ua', name: 'Anna'),
            SplitMember(id: 'ul', name: 'Luca'),
            SplitMember(id: 'um', name: 'Marco'),
          ],
        );
        final id = await addShared(
          tester,
          payerId: 'ul',
          split: stored.encode(),
        );

        // Solo l'importo: stesse persone, ex pagatore compreso.
        await open(tester, expenseId: id);
        expect(find.text('Luca'), findsOneWidget, reason: 'ex pagatore');
        await tester.enterText(amountField(), '45');
        await tapSave(tester);
        var e = (await saved(tester)).single;
        expect(e.amountMinor, 4500);
        expect(e.payerId, 'ul');
        expect(savedSplit(e), stored);

        await open(tester, expenseId: id);
        await openSplit(tester);
        final luca = checkbox(tester, 'ul');
        expect(luca.value, isTrue);
        final colors = Theme.of(tester.element(person('ul'))).colorScheme;
        expect(
          tester
              .widget<Text>(
                find.descendant(of: person('ul'), matching: find.text('Luca')),
              )
              .style
              ?.color,
          colors.onSurfaceVariant,
        );
        await tester.tap(person('ul'));
        await tester.pump();
        expect(person('ul'), findsNothing, reason: 'tolto, non si rimette');
        await closeSheet(tester);
        await tapSave(tester);

        e = (await saved(tester)).single;
        expect(savedSplit(e).members.map((m) => m.id), ['ua', 'um']);
        expect(e.payerId, 'ul', reason: 'l’ex pagatore resta');
        await close(tester);
      },
    );

    testWidgets(
      'spesa vecchia senza pagatore: Nessuno; salvare senza sceglierlo lascia null',
      (tester) async {
        await prepareShared(tester);
        final id = await addShared(tester);
        await open(tester, expenseId: id);

        expect(find.text('Nessuno'), findsOneWidget);
        await tester.enterText(amountField(), '45');
        await tapSave(tester);

        final e = (await saved(tester)).single;
        expect(e.amountMinor, 4500);
        expect(e.payerId, isNull);
        expect(e.split, isNull);
        await close(tester);
      },
    );

    testWidgets(
      'spesa vecchia: scelto il pagatore, divisione in parti uguali su tutti',
      (tester) async {
        await prepareShared(tester);
        final id = await addShared(tester);
        await open(tester, expenseId: id);

        await tester.tap(find.byKey(const ValueKey('expense-payer')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Marco'),
          ),
        );
        await tester.pumpAndSettle();
        await tapSave(tester);

        final e = (await saved(tester)).single;
        expect(e.payerId, 'um');
        expect(savedSplit(e).mode, SplitMode.equal);
        expect(savedSplit(e).members.map((m) => m.id), ['ua', 'um']);
        await close(tester);
      },
    );

    testWidgets(
      'divisione illeggibile: cambiando solo l’importo payerId e split restano',
      (tester) async {
        await prepareShared(tester);
        final id = await addShared(
          tester,
          payerId: 'um',
          split: '{"futuro":true}',
        );
        await open(tester, expenseId: id);

        expect(find.text('Divisione da sistemare'), findsOneWidget);
        expect(find.text('Tutti (2) · in parti uguali'), findsNothing);
        await tester.enterText(amountField(), '45');
        await tapSave(tester);

        final e = (await saved(tester)).single;
        expect(e.amountMinor, 4500);
        expect(e.payerId, 'um');
        expect(e.split, '{"futuro":true}');
        await close(tester);
      },
    );

    testWidgets(
      'divisione illeggibile: aperto il foglio si salva la proposta in parti uguali',
      (tester) async {
        await prepareShared(tester);
        final id = await addShared(
          tester,
          payerId: 'um',
          split: '{"futuro":true}',
        );
        await open(tester, expenseId: id);

        await openSplit(tester);
        await closeSheet(tester);
        expect(find.text('Tutti (2) · in parti uguali'), findsOneWidget);
        await tapSave(tester);

        final e = (await saved(tester)).single;
        expect(e.payerId, 'um');
        expect(savedSplit(e).mode, SplitMode.equal);
        expect(savedSplit(e).members.map((m) => m.id), ['ua', 'um']);
        await close(tester);
      },
    );

    testWidgets('membri non ancora sul telefono: pagatore senza divisione '
        'resta salvando', (tester) async {
      await prepareShared(tester);
      final id = await addShared(tester, payerId: 'um');
      // Il viaggio è condiviso ma le righe dei membri non ci sono ancora.
      await tester.runAsync(() => db.delete(db.members).go());
      await open(tester, expenseId: id);

      await tester.enterText(amountField(), '45');
      await tester.pump();
      await tapSave(tester);

      final e = (await saved(tester)).single;
      expect(e.amountMinor, 4500);
      expect(e.payerId, 'um');
      expect(e.split, isNull);
      await close(tester);
    });
  });
}
