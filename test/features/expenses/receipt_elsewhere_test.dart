import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/utils/clock.dart';
import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/documents/data/screen_brightness_controller.dart';
import 'package:tplanner/features/expenses/data/expense_providers.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/ui/expense_form_screen.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/expenses/ui/receipt_viewer_screen.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

import '../../helpers/settle.dart';
import '../../helpers/shared_trip.dart';
import '../documents/documents_test_helpers.dart';

const _marco = 'File sul telefono di Marco';

class _NoBrightness implements ScreenBrightnessController {
  @override
  Future<void> setMax() async {}

  @override
  Future<void> reset() async {}
}

void main() {
  late AppDatabase db;
  late Directory tmp;
  late String tripId;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tplanner_receipt_else_');
    Directory('${tmp.path}/app').createSync();
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> open(WidgetTester tester, {bool shared = true}) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    tripId = (await tester.runAsync(
      () => TripRepository(db).createTrip(
        title: 'Toscana',
        destination: 'Italia',
        startDate: DateTime(2027, 5, 13),
        endDate: DateTime(2027, 5, 15),
        timeZone: 'Europe/Rome',
        baseCurrency: 'EUR',
      ),
    ))!;
    if (shared) await tester.runAsync(() => shareTrip(db, tripId));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => DateTime(2027, 5, 10, 9)),
          receiptFileStoreProvider.overrideWithValue(
            DocumentFileStore(
              () async => Directory('${tmp.path}/app'),
              folder: 'receipts',
            ),
          ),
          screenBrightnessControllerProvider.overrideWithValue(_NoBrightness()),
        ],
        child: const TPlannerApp(),
      ),
    );
    appRouter.go('/trips/$tripId/more');
    await settle(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    appRouter.go('/trips/$tripId/$path');
    await settleIo(tester);
  }

  /// Una spesa con uno scontrino il cui file non è su questo telefono.
  Future<String> addExpense(WidgetTester tester, {String? addedBy}) async =>
      (await tester.runAsync(
        () => ExpenseRepository(db).createExpense(
          tripId: tripId,
          amountMinor: 1200,
          currency: 'EUR',
          baseAmountMinor: 1200,
          fxRateToBase: 1,
          fxRateDate: DateTime.utc(2027, 5, 13),
          fxSource: FxSource.identity,
          category: ExpenseCategory.food,
          date: DateTime(2027, 5, 13),
          note: 'Cena',
          receiptFileName: 'altrove.pdf',
          addedBy: addedBy,
        ),
      ))!;

  Future<List<Expense>> expenses(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.expenses).get()))!;

  IconButton receiptButton(WidgetTester tester) => tester.widget<IconButton>(
    find.widgetWithIcon(IconButton, Icons.receipt_long),
  );

  testWidgets('elenco: scontrino di un altro, scritta e pulsante spento', (
    tester,
  ) async {
    await open(tester);
    await addExpense(tester, addedBy: 'um');
    await go(tester, 'expenses');
    expect(find.text(_marco), findsOneWidget);
    expect(receiptButton(tester).onPressed, isNull);
    await closeDatabase(tester, db.close);
  });

  testWidgets('spesa mia o viaggio non condiviso: come prima', (tester) async {
    await open(tester);
    await addExpense(tester, addedBy: 'ua');
    await go(tester, 'expenses');
    expect(find.text(_marco), findsNothing);
    expect(receiptButton(tester).onPressed, isNotNull);
    await closeDatabase(tester, db.close);
  });

  testWidgets('modulo: scritta, "Apri" spento, il nome resta salvando', (
    tester,
  ) async {
    await open(tester);
    final id = await addExpense(tester, addedBy: 'um');
    await go(tester, 'expenses/$id');
    // Nel viaggio condiviso ci sono anche Pagato da e Diviso tra: si scorre.
    await tester.scrollUntilVisible(
      find.text(_marco),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ExpenseFormScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text(_marco), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Apri'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Salva'));
    await settleIo(tester);
    final saved = (await expenses(tester)).single;
    expect(saved.receiptFileName, 'altrove.pdf');
    expect(saved.addedBy, 'um');
    await closeDatabase(tester, db.close);
  });

  testWidgets('pagina dello scontrino: scritta col nome', (tester) async {
    await open(tester);
    final id = await addExpense(tester, addedBy: 'um');
    await go(tester, 'expenses/$id/receipt');
    expect(find.byType(ReceiptViewerScreen), findsOneWidget);
    expect(find.text(_marco), findsOneWidget);
    expect(find.text('Scontrino non disponibile'), findsNothing);
    await closeDatabase(tester, db.close);
  });

  Future<void> createFromForm(WidgetTester tester) async {
    await go(tester, 'expenses/new');
    await tester.enterText(find.byKey(const ValueKey('expense-amount')), '12');
    await tester.tap(find.byType(ChoiceChip).first);
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Salva'));
    await settleIo(tester);
  }

  testWidgets('nuova spesa in un viaggio condiviso: addedBy', (tester) async {
    await open(tester);
    await createFromForm(tester);
    expect((await expenses(tester)).single.addedBy, 'ua');
    await closeDatabase(tester, db.close);
  });

  testWidgets('nuova spesa in un viaggio non condiviso: senza addedBy', (
    tester,
  ) async {
    await open(tester, shared: false);
    await createFromForm(tester);
    expect((await expenses(tester)).single.addedBy, isNull);
    await closeDatabase(tester, db.close);
  });
}
