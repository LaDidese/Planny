import 'package:drift/drift.dart'
    show OrderingTerm, Value, Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/checklist/data/checklist_tables.dart';
import 'package:tplanner/features/documents/data/documents_table.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/itinerary/data/itinerary_items_table.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

void main() {
  late AppDatabase db;
  late TripRepository repo;

  // Prima di ogni test: un database nuovo, in memoria (nessun file su disco).
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    repo = TripRepository(db);
  });

  tearDown(() => db.close());

  Future<String> createSample({String title = 'Giappone 2027'}) {
    return repo.createTrip(
      title: '  $title  ',
      destination: 'Tokyo',
      startDate: DateTime(2027, 4, 1, 15, 30),
      endDate: DateTime(2027, 4, 15),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'jpy',
    );
  }

  test('crea un viaggio e lo ritrova nell\'elenco', () async {
    final id = await createSample();

    final trips = await repo.watchTrips().first;
    expect(trips, hasLength(1));

    final trip = trips.single;
    expect(trip.id, id);
    expect(trip.title, 'Giappone 2027'); // spazi tolti
    expect(trip.baseCurrency, 'JPY'); // maiuscolo
    expect(trip.timeZone, 'Asia/Tokyo');
    expect(trip.deletedAt, isNull);
  });

  test('l\'ID è un UUID v4', () async {
    final id = await createSample();
    final uuidV4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(uuidV4.hasMatch(id), isTrue, reason: 'ID ricevuto: $id');
  });

  test('le date sono salvate e rilette come mezzanotte UTC', () async {
    await createSample();
    final trip = (await repo.watchTrips().first).single;

    expect(trip.startDate, DateTime.utc(2027, 4, 1));
    expect(trip.endDate, DateTime.utc(2027, 4, 15));
    expect(trip.startDate.isUtc, isTrue);
    expect(trip.createdAt.isUtc, isTrue);
    expect(trip.updatedAt.isUtc, isTrue);
  });

  Future<List<ChecklistCategory>> categoriesOf(String tripId) {
    return (db.select(db.checklistCategories)
          ..where((c) => c.tripId.equals(tripId))
          ..orderBy([(c) => OrderingTerm.asc(c.position)]))
        .get();
  }

  test('crea le due categorie fisse, in ordine', () async {
    final id = await createSample();

    final categories = await categoriesOf(id);
    expect(categories.map((c) => c.kind), [
      ChecklistCategoryKind.preparation,
      ChecklistCategoryKind.during,
    ]);
    expect(categories.map((c) => c.position), [0, 1]);
    expect(categories.map((c) => c.deletedAt), [null, null]);
  });

  test('rifiuta una data di fine prima dell\'inizio', () async {
    expect(
      () => repo.createTrip(
        title: 'Sbagliato',
        destination: '',
        startDate: DateTime(2027, 4, 10),
        endDate: DateTime(2027, 4, 1),
        timeZone: 'Europe/Rome',
        baseCurrency: 'EUR',
      ),
      throwsArgumentError,
    );
  });

  test('i viaggi sono ordinati per data di inizio', () async {
    await repo.createTrip(
      title: 'Dopo',
      destination: '',
      startDate: DateTime(2027, 8, 1),
      endDate: DateTime(2027, 8, 5),
      timeZone: 'Europe/Rome',
      baseCurrency: 'EUR',
    );
    await createSample(title: 'Prima');

    final titles = (await repo.watchTrips().first).map((t) => t.title);
    expect(titles, ['Prima', 'Dopo']);
  });

  test(
    'la cancellazione è morbida: sparisce dall\'elenco ma resta nel DB',
    () async {
      final id = await createSample();
      await repo.deleteTrip(id);

      expect(await repo.watchTrips().first, isEmpty);
      expect(await repo.watchTrip(id).first, isNull);

      final row = await (db.select(
        db.trips,
      )..where((t) => t.id.equals(id))).getSingle();
      expect(row.deletedAt, isNotNull);
    },
  );

  group('impostazioni del viaggio', () {
    // Viaggio dal 1 al 15 aprile 2027 (vedi createSample).
    Future<String> addExpense(
      String tripId, {
      DateTime? date,
      String? receipt,
    }) => ExpenseRepository(db).createExpense(
      tripId: tripId,
      amountMinor: 1000,
      currency: 'JPY',
      baseAmountMinor: 1000,
      fxRateToBase: 1,
      fxRateDate: DateTime.utc(2027, 4, 2),
      fxSource: FxSource.identity,
      category: ExpenseCategory.food,
      date: date ?? DateTime.utc(2027, 4, 2),
      receiptFileName: receipt,
    );

    Future<void> addItem(String tripId, DateTime date) => db
        .into(db.itineraryItems)
        .insert(
          ItineraryItemsCompanion.insert(
            tripId: tripId,
            date: date,
            kind: ItemKind.activity,
            title: 'Voce',
          ),
        );

    Future<void> addStop(String tripId, DateTime from, DateTime to) => db
        .into(db.stops)
        .insert(
          StopsCompanion.insert(
            tripId: tripId,
            name: 'Tappa',
            arrivalDate: from,
            departureDate: to,
          ),
        );

    Future<void> addDocument(String tripId, String fileName) => db
        .into(db.documents)
        .insert(
          DocumentsCompanion.insert(
            tripId: tripId,
            title: 'Biglietto',
            kind: DocumentKind.pdf,
            fileName: fileName,
          ),
        );

    Future<Trip> read(String id) =>
        (db.select(db.trips)..where((t) => t.id.equals(id))).getSingle();

    test('updateTrip cambia i campi e updatedAt', () async {
      final id = await createSample();
      final before = await read(id);

      await repo.updateTrip(
        id,
        title: ' Giappone e Corea ',
        destination: 'Tokyo, Seoul',
        startDate: DateTime(2027, 4, 2),
        endDate: DateTime(2027, 4, 20, 18),
        timeZone: 'Asia/Seoul',
        baseCurrency: 'eur',
      );

      final trip = await read(id);
      expect(trip.title, 'Giappone e Corea');
      expect(trip.destination, 'Tokyo, Seoul');
      expect(trip.startDate, DateTime.utc(2027, 4, 2));
      expect(trip.endDate, DateTime.utc(2027, 4, 20));
      expect(trip.timeZone, 'Asia/Seoul');
      expect(trip.baseCurrency, 'EUR');
      expect(
        trip.updatedAt.isAfter(before.updatedAt) ||
            trip.updatedAt == before.updatedAt,
        isTrue,
      );
      expect(trip.createdAt, before.createdAt);
    });

    test('updateTrip: fine prima dell\'inizio → ArgumentError', () async {
      final id = await createSample();
      expect(
        () => repo.updateTrip(
          id,
          title: 'X',
          destination: '',
          startDate: DateTime(2027, 4, 10),
          endDate: DateTime(2027, 4, 9),
          timeZone: 'Asia/Tokyo',
          baseCurrency: 'JPY',
        ),
        throwsArgumentError,
      );
    });

    test('con spese la valuta non cambia; senza sì', () async {
      final withExpense = await createSample();
      await addExpense(withExpense);
      final empty = await createSample(title: 'Vuoto');

      expect(await repo.hasExpenses(withExpense), isTrue);
      expect(await repo.hasExpenses(empty), isFalse);
      await expectLater(
        repo.updateTrip(
          withExpense,
          title: 'Giappone 2027',
          destination: 'Tokyo',
          startDate: DateTime(2027, 4, 1),
          endDate: DateTime(2027, 4, 15),
          timeZone: 'Asia/Tokyo',
          baseCurrency: 'EUR',
        ),
        throwsStateError,
      );
      expect((await read(withExpense)).baseCurrency, 'JPY');

      // Stessa valuta con le spese: va bene.
      await repo.updateTrip(
        withExpense,
        title: 'Nuovo titolo',
        destination: 'Tokyo',
        startDate: DateTime(2027, 4, 1),
        endDate: DateTime(2027, 4, 15),
        timeZone: 'Asia/Tokyo',
        baseCurrency: 'jpy',
      );
      expect((await read(withExpense)).title, 'Nuovo titolo');

      await repo.updateTrip(
        empty,
        title: 'Vuoto',
        destination: 'Tokyo',
        startDate: DateTime(2027, 4, 1),
        endDate: DateTime(2027, 4, 15),
        timeZone: 'Asia/Tokyo',
        baseCurrency: 'EUR',
      );
      expect((await read(empty)).baseCurrency, 'EUR');
    });

    test('setArchived mette e toglie la data di archivio', () async {
      final id = await createSample();
      await repo.setArchived(id, archived: true);
      expect((await read(id)).archivedAt, isNotNull);
      await repo.setArchived(id, archived: false);
      expect((await read(id)).archivedAt, isNull);
    });

    test(
      'countOutsideDates conta tappe, voci e spese fuori dalle date',
      () async {
        final id = await createSample();
        // Dentro il 5-10 aprile.
        await addItem(id, DateTime.utc(2027, 4, 5));
        await addExpense(id, date: DateTime.utc(2027, 4, 10));
        await addStop(id, DateTime.utc(2027, 4, 5), DateTime.utc(2027, 4, 8));
        // Fuori.
        await addItem(id, DateTime.utc(2027, 4, 2));
        await addExpense(id, date: DateTime.utc(2027, 4, 14));
        await addStop(id, DateTime.utc(2027, 4, 8), DateTime.utc(2027, 4, 12));
        // Fuori ma cancellata: non conta.
        final gone = await addExpense(id, date: DateTime.utc(2027, 4, 1));
        await ExpenseRepository(db).deleteExpense(gone);

        final out = await repo.countOutsideDates(
          id,
          DateTime(2027, 4, 5),
          DateTime(2027, 4, 10, 23),
        );
        expect(out.stops, 1);
        expect(out.items, 1);
        expect(out.expenses, 1);
        expect(out.total, 3);
      },
    );

    test('contents conta voci, spese, documenti e scontrini', () async {
      final id = await createSample();
      await addItem(id, DateTime.utc(2027, 4, 2));
      await addItem(id, DateTime.utc(2027, 4, 3));
      await addExpense(id, receipt: 'r.jpg');
      await addExpense(id);
      await addExpense(id);
      await addDocument(id, 'a.pdf');

      final c = await repo.contents(id);
      expect(c.items, 2);
      expect(c.expenses, 3);
      expect(c.documents, 1);
      expect(c.receipts, 1);
    });

    test('i rimborsi non contano come spese: date fuori e contenuti', () async {
      final id = await createSample();
      await addExpense(id, date: DateTime.utc(2027, 4, 14));
      await ExpenseRepository(db).createSettlement(
        tripId: id,
        fromId: 'um',
        fromName: 'Marco',
        toId: 'ud',
        toName: 'Davide',
        amountMinor: 1000,
        currency: 'JPY',
        date: DateTime(2027, 4, 14),
        addedBy: 'ud',
      );

      final out = await repo.countOutsideDates(
        id,
        DateTime(2027, 4, 5),
        DateTime(2027, 4, 10),
      );
      expect(out.expenses, 1);
      expect((await repo.contents(id)).expenses, 1);
    });

    test(
      'deleteTrip cancella viaggio e contenuti, restituisce i file',
      () async {
        final id = await createSample();
        await addItem(id, DateTime.utc(2027, 4, 2));
        await addStop(id, DateTime.utc(2027, 4, 1), DateTime.utc(2027, 4, 3));
        await addExpense(id, receipt: 'r.jpg');
        await addDocument(id, 'a.pdf');
        final other = await createSample(title: 'Altro viaggio');
        await addExpense(other, receipt: 'altro.jpg');

        final files = await repo.deleteTrip(id);

        expect(files.documents, ['a.pdf']);
        expect(files.receipts, ['r.jpg']);
        expect(await repo.watchTrip(id).first, isNull);
        Future<List<DateTime?>> deletedAt(String table) async => [
          for (final row
              in await db
                  .customSelect(
                    'SELECT deleted_at FROM $table WHERE trip_id = ?',
                    variables: [Variable.withString(id)],
                  )
                  .get())
            row.read<DateTime?>('deleted_at'),
        ];
        for (final table in [
          'stops',
          'itinerary_items',
          'checklist_categories',
          'expenses',
          'documents',
        ]) {
          final values = await deletedAt(table);
          expect(values, isNotEmpty, reason: table);
          expect(values, everyElement(isNotNull), reason: table);
        }
        // L'altro viaggio resta intatto.
        expect(await repo.watchTrip(other).first, isNotNull);
        expect(await repo.hasExpenses(other), isTrue);
      },
    );

    test('deleteTrip cancella i membri solo di quel viaggio', () async {
      final id = await createSample();
      final other = await createSample(title: 'Altro viaggio');
      for (final tripId in [id, other]) {
        await db
            .into(db.members)
            .insert(
              MembersCompanion.insert(
                id: const Value('uid1'),
                tripId: tripId,
                uid: 'uid1',
                displayName: 'Davide',
                role: MemberRole.organizer,
              ),
            );
      }

      await repo.deleteTrip(id);

      final rows = {
        for (final m in await db.select(db.members).get()) m.tripId: m,
      };
      expect(rows[id]!.deletedAt, isNotNull);
      expect(rows[other]!.deletedAt, isNull);
    });

    test('deleteTrip cancella anche le voci della checklist', () async {
      final id = await createSample();
      final category = await (db.select(
        db.checklistCategories,
      )..where((c) => c.tripId.equals(id))).get();
      await db
          .into(db.checklistItems)
          .insert(
            ChecklistItemsCompanion.insert(
              tripId: id,
              categoryId: category.first.id,
              title: 'Passaporto',
              position: const Value(0),
            ),
          );

      await repo.deleteTrip(id);

      final items = await db.select(db.checklistItems).get();
      expect(items.single.deletedAt, isNotNull);
    });
  });
}
