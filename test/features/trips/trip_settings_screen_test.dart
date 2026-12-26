import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/documents/data/document_providers.dart';
import 'package:tplanner/features/documents/data/documents_table.dart';
import 'package:tplanner/features/expenses/data/expense_providers.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/itinerary/data/itinerary_items_table.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';
import 'package:tplanner/features/trips/ui/trip_form_screen.dart';
import 'package:tplanner/features/trips/ui/trip_more_screen.dart';
import 'package:tplanner/features/trips/ui/trip_settings_screen.dart';
import 'package:tplanner/features/trips/ui/trips_list_screen.dart';
import 'package:tplanner/l10n/app_localizations.dart';

import '../../helpers/settle.dart';

void main() {
  late AppDatabase db;
  late String tripId;
  late Directory tmp;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tmp = await Directory.systemTemp.createTemp('tplanner_settings_');
  });

  tearDown(() => tmp.delete(recursive: true));

  /// Stesse pagine dell'app: Altro → Impostazioni → Modifica.
  Future<GoRouter> open(WidgetTester tester, {String start = 'more'}) async {
    db = AppDatabase(NativeDatabase.memory());
    tripId = (await tester.runAsync(
      () => TripRepository(db).createTrip(
        title: 'Giappone 2027',
        destination: 'Tokyo',
        startDate: DateTime(2027, 4, 1),
        endDate: DateTime(2027, 4, 15),
        timeZone: 'Asia/Tokyo',
        baseCurrency: 'JPY',
      ),
    ))!;
    final router = GoRouter(
      initialLocation: '/trips/$tripId/$start',
      routes: [
        GoRoute(path: '/trips', builder: (_, _) => const TripsListScreen()),
        GoRoute(
          path: '/trips/:tripId/more',
          builder: (_, s) =>
              TripMoreScreen(tripId: s.pathParameters['tripId']!),
          routes: [
            GoRoute(
              path: 'settings',
              builder: (_, s) =>
                  TripSettingsScreen(tripId: s.pathParameters['tripId']!),
              routes: [
                GoRoute(
                  path: 'edit',
                  builder: (_, s) =>
                      TripFormScreen(tripId: s.pathParameters['tripId']),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          documentFileStoreProvider.overrideWithValue(
            DocumentFileStore(() async => tmp),
          ),
          receiptFileStoreProvider.overrideWithValue(
            DocumentFileStore(() async => tmp, folder: 'receipts'),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('it'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await settle(tester);
    return router;
  }

  Future<void> addExpense(
    WidgetTester tester,
    DateTime date, {
    String? receipt,
  }) => tester.runAsync(
    () => ExpenseRepository(db).createExpense(
      tripId: tripId,
      amountMinor: 1000,
      currency: 'JPY',
      baseAmountMinor: 1000,
      fxRateToBase: 1,
      fxRateDate: date,
      fxSource: FxSource.identity,
      category: ExpenseCategory.food,
      date: date,
      receiptFileName: receipt,
    ),
  );

  Future<void> addItem(WidgetTester tester, DateTime date) => tester.runAsync(
    () => db
        .into(db.itineraryItems)
        .insert(
          ItineraryItemsCompanion.insert(
            tripId: tripId,
            date: date,
            kind: ItemKind.activity,
            title: 'Voce',
          ),
        ),
  );

  Future<void> pickDates(WidgetTester tester, String from, String to) async {
    await tester.tap(find.byIcon(Icons.date_range));
    await settle(tester);
    final dialog = find.byType(DateRangePickerDialog);
    await tester.tap(
      find.descendant(of: dialog, matching: find.text(from)).first,
    );
    await tester.pump();
    await tester.tap(
      find.descendant(of: dialog, matching: find.text(to)).first,
    );
    await tester.pump();
    await tester.tap(find.descendant(of: dialog, matching: find.text('Salva')));
    await settle(tester);
  }

  Future<void> tapSave(WidgetTester tester) async {
    await tester.tap(
      find.descendant(of: find.byType(AppBar), matching: find.text('Salva')),
    );
    await settle(tester);
  }

  testWidgets('Altro: "Impostazioni del viaggio" apre la pagina con tre voci', (
    tester,
  ) async {
    await open(tester);
    final tile = find.widgetWithText(ListTile, 'Impostazioni del viaggio');
    expect(tester.widget<ListTile>(tile).enabled, isTrue);

    await tester.tap(tile);
    await settle(tester);

    expect(find.byType(TripSettingsScreen), findsOneWidget);
    expect(find.text('Modifica viaggio'), findsOneWidget);
    expect(find.text('Archivia viaggio'), findsOneWidget);
    expect(find.text('Elimina viaggio'), findsOneWidget);
    await closeDatabase(tester, db.close);
  });

  testWidgets('Modifica: modulo compilato, salvare cambia il viaggio', (
    tester,
  ) async {
    await open(tester, start: 'more/settings');
    await tester.tap(find.text('Modifica viaggio'));
    await settle(tester);

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Modifica viaggio'),
      ),
      findsOneWidget,
    );
    expect(find.text('Giappone 2027'), findsOneWidget);
    expect(find.text('Tokyo'), findsOneWidget);
    expect(find.text('Asia/Tokyo'), findsOneWidget);
    expect(find.text('JPY'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Giappone 2027'),
      'Giappone e Corea',
    );
    await tapSave(tester);

    expect(find.byType(TripFormScreen), findsNothing);
    expect(find.byType(TripSettingsScreen), findsOneWidget);
    final trip = (await tester.runAsync(
      () =>
          (db.select(db.trips)..where((t) => t.id.equals(tripId))).getSingle(),
    ))!;
    expect(trip.title, 'Giappone e Corea');
    expect(trip.startDate, DateTime.utc(2027, 4, 1));
    await closeDatabase(tester, db.close);
  });

  testWidgets('con spese la valuta è bloccata e spiegata', (tester) async {
    await open(tester, start: 'more/settings');
    await addExpense(tester, DateTime.utc(2027, 4, 2));
    await tester.tap(find.text('Modifica viaggio'));
    await settle(tester);

    final field = tester.widget<DropdownButtonFormField<String>>(
      find.widgetWithText(DropdownButtonFormField<String>, 'JPY'),
    );
    expect(field.onChanged, isNull);
    expect(
      find.text(
        'Ci sono già delle spese: la valuta del viaggio non si può cambiare',
      ),
      findsOneWidget,
    );
    await closeDatabase(tester, db.close);
  });

  testWidgets('date accorciate: avviso con i numeri; Annulla non salva', (
    tester,
  ) async {
    await open(tester, start: 'more/settings');
    await addItem(tester, DateTime.utc(2027, 4, 2));
    await addItem(tester, DateTime.utc(2027, 4, 14));
    await addItem(tester, DateTime.utc(2027, 4, 7));
    await addExpense(tester, DateTime.utc(2027, 4, 12));
    await tester.tap(find.text('Modifica viaggio'));
    await settle(tester);

    await pickDates(tester, '5', '10');
    await tapSave(tester);

    expect(find.text('Fuori dalle date'), findsOneWidget);
    expect(
      find.text(
        '2 voci, 1 spesa restano salvate ma fuori dalle date del viaggio.',
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Annulla'),
      ),
    );
    await settle(tester);
    expect(find.byType(TripFormScreen), findsOneWidget);
    var trip = (await tester.runAsync(
      () =>
          (db.select(db.trips)..where((t) => t.id.equals(tripId))).getSingle(),
    ))!;
    expect(trip.startDate, DateTime.utc(2027, 4, 1));

    // Di nuovo, e questa volta si salva.
    await tapSave(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Salva'),
      ),
    );
    await settle(tester);
    expect(find.byType(TripFormScreen), findsNothing);
    trip = (await tester.runAsync(
      () =>
          (db.select(db.trips)..where((t) => t.id.equals(tripId))).getSingle(),
    ))!;
    expect(trip.startDate, DateTime.utc(2027, 4, 5));
    expect(trip.endDate, DateTime.utc(2027, 4, 10));
    await closeDatabase(tester, db.close);
  });

  Future<Trip?> trip(WidgetTester tester) async =>
      (await tester.runAsync<Trip?>(
        () => (db.select(
          db.trips,
        )..where((t) => t.id.equals(tripId))).getSingleOrNull(),
      ));

  testWidgets('Archivia: torna all\'elenco, sta negli Archiviati; Annulla', (
    tester,
  ) async {
    await open(tester, start: 'more/settings');
    await tester.tap(find.text('Archivia viaggio'));
    await settle(tester);

    expect(find.byType(TripsListScreen), findsOneWidget);
    expect(find.text('Viaggio archiviato'), findsOneWidget);
    expect((await trip(tester))!.archivedAt, isNotNull);
    expect(find.text('Archiviati (1)'), findsOneWidget);
    expect(find.text('Giappone 2027'), findsNothing);

    await tester.tap(find.text('Annulla'));
    await settle(tester);
    expect((await trip(tester))!.archivedAt, isNull);
    expect(find.text('Giappone 2027'), findsOneWidget);
    expect(find.text('Archiviati (1)'), findsNothing);
    await closeDatabase(tester, db.close);
  });

  testWidgets('archiviato: "Ripristina viaggio" lo toglie dagli archiviati', (
    tester,
  ) async {
    await open(tester, start: 'more/settings');
    await tester.runAsync(
      () => TripRepository(db).setArchived(tripId, archived: true),
    );
    await settle(tester);

    expect(find.text('Archivia viaggio'), findsNothing);
    await tester.tap(find.text('Ripristina viaggio'));
    await settle(tester);

    expect(find.text('Viaggio ripristinato'), findsOneWidget);
    expect(find.byType(TripSettingsScreen), findsOneWidget);
    expect((await trip(tester))!.archivedAt, isNull);
    expect(find.text('Archivia viaggio'), findsOneWidget);
    await closeDatabase(tester, db.close);
  });

  testWidgets('Elimina: dialogo con i contenuti; Annulla non cancella', (
    tester,
  ) async {
    await open(tester, start: 'more/settings');
    await addItem(tester, DateTime.utc(2027, 4, 2));
    await addItem(tester, DateTime.utc(2027, 4, 3));
    await addExpense(tester, DateTime.utc(2027, 4, 2), receipt: 'r.jpg');
    await addExpense(tester, DateTime.utc(2027, 4, 3));
    await addExpense(tester, DateTime.utc(2027, 4, 4));
    await tester.runAsync(
      () => db
          .into(db.documents)
          .insert(
            DocumentsCompanion.insert(
              tripId: tripId,
              title: 'Biglietto',
              kind: DocumentKind.pdf,
              fileName: 'a.pdf',
            ),
          ),
    );

    await tester.tap(find.text('Elimina viaggio'));
    await settle(tester);

    expect(find.text('Eliminare il viaggio?'), findsOneWidget);
    expect(
      find.textContaining('2 voci, 3 spese e 1 documento'),
      findsOneWidget,
    );
    expect(find.textContaining('scontrini'), findsOneWidget);
    expect(find.textContaining('Non si può annullare'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Annulla'),
      ),
    );
    await settle(tester);
    expect(find.byType(TripSettingsScreen), findsOneWidget);
    expect((await trip(tester))!.deletedAt, isNull);
    await closeDatabase(tester, db.close);
  });

  testWidgets('Elimina: torna all\'elenco e toglie viaggio e file', (
    tester,
  ) async {
    await open(tester, start: 'more/settings');
    final file = File('${tmp.path}/documents/a.pdf');
    await tester.runAsync(() async {
      await file.create(recursive: true);
      await db
          .into(db.documents)
          .insert(
            DocumentsCompanion.insert(
              tripId: tripId,
              title: 'Biglietto',
              kind: DocumentKind.pdf,
              fileName: 'a.pdf',
            ),
          );
    });

    await tester.tap(find.text('Elimina viaggio'));
    await settle(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Elimina'),
      ),
    );
    await settle(tester);

    expect(find.byType(TripsListScreen), findsOneWidget);
    expect(find.text('Viaggio non trovato'), findsNothing);
    expect(find.text('Viaggio eliminato'), findsOneWidget);
    expect(find.text('Giappone 2027'), findsNothing);
    expect((await trip(tester))!.deletedAt, isNotNull);
    expect(await tester.runAsync(file.exists), isFalse);
    await closeDatabase(tester, db.close);
  });

  testWidgets('lo snackbar di Archivia sparisce da solo dopo 4 secondi', (
    tester,
  ) async {
    await open(tester, start: 'more/settings');
    await tester.tap(find.text('Archivia viaggio'));
    await settle(tester);
    expect(find.text('Viaggio archiviato'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Viaggio archiviato'), findsNothing);
    await closeDatabase(tester, db.close);
  });

  testWidgets('una sola voce fuori: "resta salvata", al singolare', (
    tester,
  ) async {
    await open(tester, start: 'more/settings');
    await addItem(tester, DateTime.utc(2027, 4, 2));
    await tester.tap(find.text('Modifica viaggio'));
    await settle(tester);

    await pickDates(tester, '5', '10');
    await tapSave(tester);

    expect(
      find.text('1 voce resta salvata ma fuori dalle date del viaggio.'),
      findsOneWidget,
    );
    await closeDatabase(tester, db.close);
  });

  testWidgets('Elimina con una sola voce: "Si cancella anche 1 voce."', (
    tester,
  ) async {
    await open(tester, start: 'more/settings');
    await addItem(tester, DateTime.utc(2027, 4, 2));
    await tester.tap(find.text('Elimina viaggio'));
    await settle(tester);

    expect(find.textContaining('Si cancella anche 1 voce.'), findsOneWidget);
    await closeDatabase(tester, db.close);
  });
}
