// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/utils/ids.dart';
import 'package:tplanner/features/checklist/data/checklist_tables.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v5.dart' as v5;
import 'generated/schema_v6.dart' as v6;
import 'generated/schema_v7.dart' as v7;
import 'generated/schema_v8.dart' as v8;
import 'generated/schema_v9.dart' as v9;
import 'generated/schema_v10.dart' as v10;
import 'generated/schema_v11.dart' as v11;
import 'generated/schema_v12.dart' as v12;
import 'generated/schema_v13.dart' as v13;
import 'generated/schema_v14.dart' as v14;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          // Il database attuale sa migrare solo verso l'ultima versione:
          // le tabelle create passando da qui hanno già le colonne nuove.
          if (toVersion != versions.last) continue;
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  // Migrazione con dati: un viaggio salvato con la versione 1 deve
  // esserci ancora, identico, dopo il passaggio alla versione 2.
  // Le nuove tabelle partono vuote.
  test('da v1 a v14 i viaggi esistenti restano intatti', () async {
    const trip = (
      id: '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f',
      createdAt: '2026-12-01T10:00:00.000Z',
      updatedAt: '2026-12-01T10:00:00.000Z',
      title: 'Giappone 2027',
      destination: 'Tokyo',
      startDate: '2027-04-01T00:00:00.000Z',
      endDate: '2027-04-15T00:00:00.000Z',
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 14,
      createOld: v1.DatabaseAtV1.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.trips,
          v1.TripsData(
            id: trip.id,
            createdAt: trip.createdAt,
            updatedAt: trip.updatedAt,
            title: trip.title,
            destination: trip.destination,
            startDate: trip.startDate,
            endDate: trip.endDate,
            timeZone: trip.timeZone,
            baseCurrency: trip.baseCurrency,
          ),
        );
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.trips).get(), [
          v14.TripsData(
            id: trip.id,
            createdAt: trip.createdAt,
            updatedAt: trip.updatedAt,
            title: trip.title,
            destination: trip.destination,
            startDate: trip.startDate,
            endDate: trip.endDate,
            timeZone: trip.timeZone,
            baseCurrency: trip.baseCurrency,
          ),
        ]);
        expect(await newDb.select(newDb.stops).get(), isEmpty);
        expect(await newDb.select(newDb.itineraryItems).get(), isEmpty);
      },
    );
  });

  // Migrazione v11 -> v12: le categorie prendono l'ID deterministico, le
  // voci le seguono e le date non cambiano (i trigger nascono dopo).
  test('da v11 a v14 le categorie hanno l\'ID fisso, voci collegate', () async {
    const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
    const prepId = '2d8b8b2a-5e3c-4f40-9b5c-3c4d5e6f7081';
    const duringId = '3e9c9c3b-6f4d-4051-8c6d-4d5e6f708192';
    const oldId = '4fadad4c-7a5e-4162-9d7e-5e6f708192a3';
    const stamp = '2026-12-01T10:00:00.000Z';

    v11.ChecklistCategoriesData category(
      String id,
      String kind,
      int position, {
      String? deletedAt,
    }) => v11.ChecklistCategoriesData(
      id: id,
      createdAt: stamp,
      updatedAt: stamp,
      deletedAt: deletedAt,
      tripId: tripId,
      name: kind,
      kind: kind,
      position: position,
      sortMode: 'due',
    );

    v11.ChecklistItemsData item(
      String id,
      String categoryId, {
      String? deletedAt,
    }) => v11.ChecklistItemsData(
      id: id,
      createdAt: stamp,
      updatedAt: stamp,
      deletedAt: deletedAt,
      tripId: tripId,
      categoryId: categoryId,
      title: 'Voce $id',
      done: 0,
      position: 0,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 11,
      newVersion: 14,
      createOld: v11.DatabaseAtV11.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.checklistCategories,
          category(prepId, 'preparation', 0),
        );
        batch.insert(
          oldDb.checklistCategories,
          category(duringId, 'during', 1),
        );
        // Una vecchia categoria cancellata (dalla v7) tiene il suo ID.
        batch.insert(
          oldDb.checklistCategories,
          category(oldId, 'preparation', 0, deletedAt: stamp),
        );
        batch.insert(oldDb.checklistItems, item('a', prepId));
        batch.insert(oldDb.checklistItems, item('b', duringId));
        batch.insert(oldDb.checklistItems, item('c', prepId, deletedAt: stamp));
        batch.insert(
          oldDb.documents,
          v11.DocumentsData(
            id: 'doc',
            createdAt: stamp,
            updatedAt: stamp,
            tripId: tripId,
            title: 'Biglietto',
            kind: 'pdf',
            fileName: 'doc.pdf',
            checklistItemId: 'a',
          ),
        );
      },
      validateItems: (newDb) async {
        final preparation = fixedCategoryId(
          tripId,
          ChecklistCategoryKind.preparation,
        );
        final during = fixedCategoryId(tripId, ChecklistCategoryKind.during);

        final categories = await newDb.select(newDb.checklistCategories).get();
        expect(categories.map((c) => c.id).toSet(), {
          preparation,
          during,
          oldId,
        });
        expect(categories.map((c) => c.updatedAt).toSet(), {stamp});

        final items = {
          for (final i in await newDb.select(newDb.checklistItems).get())
            i.id: i,
        };
        expect(items['a']!.categoryId, preparation);
        expect(items['b']!.categoryId, during);
        // Anche la voce cancellata segue la sua categoria.
        expect(items['c']!.categoryId, preparation);
        expect(items.values.map((i) => i.updatedAt).toSet(), {stamp});

        final doc = (await newDb.select(newDb.documents).get()).single;
        expect(doc.checklistItemId, 'a');
        expect(doc.shared, 0);
        expect(doc.pushedAt, equals(null));
        expect(await newDb.select(newDb.members).get(), isEmpty);
      },
    );

    // I trigger ci sono anche dopo un aggiornamento, non solo da zero.
    final schema = await verifier.schemaAt(11);
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 14);
    final triggers = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'trigger'")
        .get();
    expect(triggers, hasLength(8));
    await db.close();
  });

  // Migrazione v12 -> v13: il trigger dei viaggi cambia. Archiviare (e le
  // altre colonne solo locali) non tocca più updatedAt; il titolo sì.
  test('da v12 a v14 archiviare un viaggio non cambia updatedAt', () async {
    const stamp = '2026-12-01T10:00:00.000Z';
    final schema = await verifier.schemaAt(12);
    final raw = schema.rawDatabase;
    raw.execute(
      'INSERT INTO trips (id, created_at, updated_at, title, destination, '
      'start_date, end_date, time_zone, base_currency) VALUES '
      "('t', '$stamp', '$stamp', 'Giappone', 'Tokyo', "
      "'2027-04-01T00:00:00.000Z', '2027-04-15T00:00:00.000Z', "
      "'Asia/Tokyo', 'JPY')",
    );
    String updatedAt() =>
        raw
                .select("SELECT updated_at FROM trips WHERE id = 't'")
                .single['updated_at']
            as String;
    // Con il trigger della v12 l'archivio contava come modifica.
    raw.execute("UPDATE trips SET archived_at = '$stamp' WHERE id = 't'");
    expect(updatedAt(), isNot(stamp));
    raw.execute("UPDATE trips SET updated_at = '$stamp' WHERE id = 't'");

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 14);
    Future<String> read() async =>
        (await db
                .customSelect("SELECT updated_at FROM trips WHERE id = 't'")
                .getSingle())
            .read<String>('updated_at');

    for (final column in [
      'archived_at',
      'shared_at',
      'remote_removed_at',
      'pushed_at',
    ]) {
      await db.customStatement(
        "UPDATE trips SET $column = '2026-12-02T10:00:00.000Z' "
        "WHERE id = 't'",
      );
    }
    await db.customStatement(
      "UPDATE trips SET account_uid = 'uid', cover_image = 'c.jpg' "
      "WHERE id = 't'",
    );
    expect(await read(), stamp);

    await db.customStatement(
      "UPDATE trips SET title = 'Giappone 2027' WHERE id = 't'",
    );
    expect(await read(), isNot(stamp));
    final triggers = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'trigger'")
        .get();
    expect(triggers, hasLength(8));
    await db.close();
  });

  // Migrazione v2 -> v7 (passa dalla 3): i viaggi esistenti (non
  // cancellati) ricevono subito le due categorie fisse, e nient'altro.
  test('da v2 a v14 i viaggi attivi ricevono le due categorie fisse', () async {
    const liveId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
    const deletedId = '1c7a7a1f-4d2b-4e3f-8a4b-2b3c4d5e6f70';

    v2.TripsData trip(String id, {String? deletedAt}) => v2.TripsData(
      id: id,
      createdAt: '2026-12-01T10:00:00.000Z',
      updatedAt: '2026-12-01T10:00:00.000Z',
      deletedAt: deletedAt,
      title: 'Giappone 2027',
      destination: 'Tokyo',
      startDate: '2027-04-01T00:00:00.000Z',
      endDate: '2027-04-15T00:00:00.000Z',
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 14,
      createOld: v2.DatabaseAtV2.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.trips, trip(liveId));
        batch.insert(
          oldDb.trips,
          trip(deletedId, deletedAt: '2026-12-05T10:00:00.000Z'),
        );
      },
      validateItems: (newDb) async {
        final categories = await (newDb.select(
          newDb.checklistCategories,
        )..orderBy([(c) => OrderingTerm.asc(c.position)])).get();
        expect(categories.map((c) => c.tripId), [liveId, liveId]);
        expect(categories.map((c) => c.kind), ['preparation', 'during']);
        expect(categories.map((c) => c.name), ['preparation', 'during']);
        expect(categories.map((c) => c.position), [0, 1]);
        expect(categories.map((c) => c.sortMode), ['due', 'due']);
        expect(categories.map((c) => c.deletedAt), [null, null]);
        expect(categories.map((c) => c.id).toSet(), hasLength(2));
        expect(await newDb.select(newDb.checklistItems).get(), isEmpty);
      },
    );
  });

  // Migrazione v6 -> v7: le categorie libere diventano le due fisse. Tutte
  // le voci non cancellate finiscono in "Preparazione viaggio" nell'ordine
  // di prima; le vecchie categorie restano, cancellate (morbido).
  test('da v6 a v14 le voci passano nella categoria di preparazione', () async {
    const tripA = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
    const tripB = '1c7a7a1f-4d2b-4e3f-8a4b-2b3c4d5e6f70';
    const prenotare = '2d8b8b2a-5e3c-4f40-9b5c-3c4d5e6f7081';
    const vestiti = '3e9c9c3b-6f4d-4051-8c6d-4d5e6f708192';
    const spesa = '4fadad4c-7a5e-4162-9d7e-5e6f708192a3';
    const stamp = '2026-12-01T10:00:00.000Z';

    v6.TripsData trip(String id) => v6.TripsData(
      id: id,
      createdAt: stamp,
      updatedAt: stamp,
      title: 'Viaggio $id',
      destination: 'Tokyo',
      startDate: '2027-04-01T00:00:00.000Z',
      endDate: '2027-04-15T00:00:00.000Z',
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );

    v6.ChecklistCategoriesData category(
      String id,
      String name,
      int pos, {
      String tripId = tripA,
      String sortMode = 'due',
    }) => v6.ChecklistCategoriesData(
      id: id,
      createdAt: stamp,
      updatedAt: stamp,
      tripId: tripId,
      name: name,
      position: pos,
      sortMode: sortMode,
    );

    v6.ChecklistItemsData item(
      String id,
      String categoryId,
      int position, {
      int done = 0,
      String? deletedAt,
    }) => v6.ChecklistItemsData(
      id: id,
      createdAt: stamp,
      updatedAt: stamp,
      deletedAt: deletedAt,
      tripId: tripA,
      categoryId: categoryId,
      title: 'Voce $id',
      done: done,
      completedAt: done == 1 ? stamp : null,
      position: position,
    );

    await verifier.testWithDataIntegrity(
      oldVersion: 6,
      newVersion: 14,
      createOld: v6.DatabaseAtV6.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.trips, trip(tripA));
        batch.insert(oldDb.trips, trip(tripB));
        // Inserite in ordine sparso: conta la posizione, non l'inserimento.
        batch.insert(
          oldDb.checklistCategories,
          category(vestiti, 'Vestiti', 1),
        );
        batch.insert(
          oldDb.checklistCategories,
          category(prenotare, 'Da prenotare', 0, sortMode: 'manual'),
        );
        // Il viaggio B ha solo una categoria ordinata per scadenza.
        batch.insert(
          oldDb.checklistCategories,
          category(spesa, 'Spesa', 0, tripId: tripB),
        );
        batch.insert(
          oldDb.checklistItems,
          item('y1', vestiti, 1, deletedAt: '2026-12-02T10:00:00.000Z'),
        );
        batch.insert(oldDb.checklistItems, item('y0', vestiti, 0, done: 1));
        batch.insert(oldDb.checklistItems, item('x1', prenotare, 1));
        batch.insert(oldDb.checklistItems, item('x0', prenotare, 0));
        batch.insert(
          oldDb.documents,
          v6.DocumentsData(
            id: 'doc',
            createdAt: stamp,
            updatedAt: stamp,
            tripId: tripA,
            title: 'Biglietto',
            kind: 'pdf',
            fileName: 'doc.pdf',
            checklistItemId: 'x1',
          ),
        );
      },
      validateItems: (newDb) async {
        Future<List<v14.ChecklistCategoriesData>> liveCategories(
          String tripId,
        ) =>
            (newDb.select(newDb.checklistCategories)
                  ..where((c) => c.tripId.equals(tripId) & c.deletedAt.isNull())
                  ..orderBy([(c) => OrderingTerm.asc(c.position)]))
                .get();

        final a = await liveCategories(tripA);
        expect(a.map((c) => c.kind), ['preparation', 'during']);
        expect(a.map((c) => c.name), ['preparation', 'during']);
        expect(a.map((c) => c.position), [0, 1]);
        // Una vecchia categoria era manuale: la preparazione resta manuale
        // (le voci hanno già l'ordine di prima in `position`).
        expect(a.map((c) => c.sortMode), ['manual', 'due']);
        expect(
          a.map((c) => c.id).toSet().intersection({prenotare, vestiti}),
          isEmpty,
        );
        final preparation = a.first.id;

        // Le vecchie categorie restano, cancellate.
        final old = await (newDb.select(
          newDb.checklistCategories,
        )..where((c) => c.id.isIn([prenotare, vestiti]))).get();
        expect(old, hasLength(2));
        expect(old.every((c) => c.deletedAt != null), isTrue);

        final items = {
          for (final i in await newDb.select(newDb.checklistItems).get())
            i.id: i,
        };
        // x0, x1, y0 in preparazione nell'ordine di prima, da 0.
        for (final (pos, id) in ['x0', 'x1', 'y0'].indexed) {
          expect(items[id]!.categoryId, preparation, reason: id);
          expect(items[id]!.position, pos, reason: id);
          expect(items[id]!.deletedAt, equals(null), reason: id);
          expect(items[id]!.updatedAt, isNot(stamp), reason: id);
        }
        expect(items['y0']!.done, 1);
        expect(items['y0']!.completedAt, stamp);
        // La voce cancellata resta dov'era.
        expect(items['y1']!.categoryId, vestiti);
        expect(items['y1']!.position, 1);
        expect(items['y1']!.deletedAt, '2026-12-02T10:00:00.000Z');
        expect(items['y1']!.updatedAt, stamp);

        final doc = (await newDb.select(newDb.documents).get()).single;
        expect(doc.checklistItemId, 'x1');

        final b = await liveCategories(tripB);
        expect(b.map((c) => c.kind), ['preparation', 'during']);
        expect(b.map((c) => c.position), [0, 1]);
        // Solo categorie per scadenza: la preparazione resta per scadenza.
        expect(b.map((c) => c.sortMode), ['due', 'due']);
      },
    );
  });

  // Se la conversione alla v7 si interrompe a metà (qui un trigger fa
  // fallire lo spostamento delle voci), il database deve restare alla v6
  // com'era, senza la colonna `kind`: al riavvio la migrazione riparte.
  test(
    'da v6 a v14 una migrazione interrotta non lascia nulla a metà',
    () async {
      const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
      const catId = '2d8b8b2a-5e3c-4f40-9b5c-3c4d5e6f7081';
      const stamp = '2026-12-01T10:00:00.000Z';

      final schema = await verifier.schemaAt(6);
      final raw = schema.rawDatabase;
      raw.execute(
        "INSERT INTO trips (id, created_at, updated_at, title, destination, "
        "start_date, end_date, time_zone, base_currency) VALUES ('$tripId', "
        "'$stamp', '$stamp', 'Giappone 2027', 'Tokyo', "
        "'2027-04-01T00:00:00.000Z', '2027-04-15T00:00:00.000Z', "
        "'Asia/Tokyo', 'JPY')",
      );
      raw.execute(
        "INSERT INTO checklist_categories (id, created_at, updated_at, "
        "trip_id, name, position, sort_mode) VALUES ('$catId', '$stamp', "
        "'$stamp', '$tripId', 'Documenti', 0, 'manual')",
      );
      raw.execute(
        "INSERT INTO checklist_items (id, created_at, updated_at, trip_id, "
        "category_id, title, done, position) VALUES ('passaporto', '$stamp', "
        "'$stamp', '$tripId', '$catId', 'Passaporto', 0, 0)",
      );
      raw.execute(
        'CREATE TRIGGER guasto BEFORE UPDATE ON checklist_items '
        "BEGIN SELECT RAISE(ABORT, 'guasto simulato'); END",
      );

      final failing = AppDatabase(schema.newConnection());
      await expectLater(
        failing.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await failing.close();

      int userVersion() =>
          raw.select('PRAGMA user_version').single.values.single as int;
      List<String> categoryColumns() => [
        for (final row in raw.select('PRAGMA table_info(checklist_categories)'))
          row['name'] as String,
      ];
      expect(userVersion(), 6);
      expect(categoryColumns(), isNot(contains('kind')));
      expect(
        raw.select('SELECT id FROM checklist_categories').map((r) => r['id']),
        [catId],
      );

      // Riparato il guasto, la migrazione riparte da capo e va a buon fine.
      raw.execute('DROP TRIGGER guasto');
      final db = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, 14);
      final item = (await db.select(db.checklistItems).get()).single;
      final preparation = (await (db.select(
        db.checklistCategories,
      )..where((c) => c.deletedAt.isNull())).get()).first;
      expect(item.categoryId, preparation.id);
      await db.close();
      expect(userVersion(), 14);
    },
  );

  // Migrazione v3 -> v7 (passa dalla 4): le voci ricevono 0, 1, 2...
  // nell'ordine di creazione (v4), poi passano in "Preparazione viaggio"
  // in quell'ordine, categoria per categoria (v7).
  test(
    'da v3 a v14 le voci restano in ordine di creazione, in preparazione',
    () async {
      const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
      const catA = '2d8b8b2a-5e3c-4f40-9b5c-3c4d5e6f7081';
      const catB = '3e9c9c3b-6f4d-4051-8c6d-4d5e6f708192';

      v3.ChecklistItemsData item(String id, String category, String created) =>
          v3.ChecklistItemsData(
            id: id,
            createdAt: created,
            updatedAt: created,
            tripId: tripId,
            categoryId: category,
            title: 'voce $id',
            done: 0,
          );

      v3.ChecklistCategoriesData category(String id, int position) =>
          v3.ChecklistCategoriesData(
            id: id,
            createdAt: '2026-12-01T10:00:00.000Z',
            updatedAt: '2026-12-01T10:00:00.000Z',
            tripId: tripId,
            name: 'Cat $id',
            position: position,
          );

      await verifier.testWithDataIntegrity(
        oldVersion: 3,
        newVersion: 14,
        createOld: v3.DatabaseAtV3.new,
        createNew: v14.DatabaseAtV14.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch.insert(
            oldDb.trips,
            v3.TripsData(
              id: tripId,
              createdAt: '2026-12-01T10:00:00.000Z',
              updatedAt: '2026-12-01T10:00:00.000Z',
              title: 'Giappone 2027',
              destination: 'Tokyo',
              startDate: '2027-04-01T00:00:00.000Z',
              endDate: '2027-04-15T00:00:00.000Z',
              timeZone: 'Asia/Tokyo',
              baseCurrency: 'JPY',
            ),
          );
          batch.insert(oldDb.checklistCategories, category(catA, 0));
          batch.insert(oldDb.checklistCategories, category(catB, 1));
          // Inserite in ordine B, A, C ma con createdAt crescente.
          batch.insert(
            oldDb.checklistItems,
            item('b', catA, '2026-12-01T10:00:01.000Z'),
          );
          batch.insert(
            oldDb.checklistItems,
            item('a', catA, '2026-12-01T10:00:02.000Z'),
          );
          batch.insert(
            oldDb.checklistItems,
            item('c', catA, '2026-12-01T10:00:03.000Z'),
          );
          batch.insert(
            oldDb.checklistItems,
            item('z', catB, '2026-12-01T10:00:09.000Z'),
          );
        },
        validateItems: (newDb) async {
          final categories = await (newDb.select(
            newDb.checklistCategories,
          )..orderBy([(c) => OrderingTerm.asc(c.position)])).get();
          final live = categories.where((c) => c.deletedAt == null).toList();
          expect(live.map((c) => c.kind), ['preparation', 'during']);
          final old = categories.where((c) => c.deletedAt != null);
          expect(old.map((c) => c.id).toSet(), {catA, catB});
          final items = await (newDb.select(
            newDb.checklistItems,
          )..orderBy([(i) => OrderingTerm.asc(i.position)])).get();
          expect(items.map((i) => i.id), ['b', 'a', 'c', 'z']);
          expect(items.map((i) => i.position), [0, 1, 2, 3]);
          expect(items.map((i) => i.categoryId).toSet(), {live.first.id});
          expect(items.map((i) => i.title), [
            'voce b',
            'voce a',
            'voce c',
            'voce z',
          ]);
        },
      );
    },
  );

  // Migrazione v4 -> v7 (passa dalla 5 e dalla 6): arriva la tabella dei
  // documenti, vuota e già con il collegamento alla checklist; viaggi e
  // voci dell'itinerario restano identici; la voce della checklist resta
  // uguale ma passa nella categoria fissa di preparazione (v7).
  test('da v4 a v14 i dati esistenti restano intatti', () async {
    const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
    const catId = '2d8b8b2a-5e3c-4f40-9b5c-3c4d5e6f7081';
    const stamp = '2026-12-01T10:00:00.000Z';

    await verifier.testWithDataIntegrity(
      oldVersion: 4,
      newVersion: 14,
      createOld: v4.DatabaseAtV4.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.trips,
          v4.TripsData(
            id: tripId,
            createdAt: stamp,
            updatedAt: stamp,
            title: 'Giappone 2027',
            destination: 'Tokyo',
            startDate: '2027-04-01T00:00:00.000Z',
            endDate: '2027-04-15T00:00:00.000Z',
            timeZone: 'Asia/Tokyo',
            baseCurrency: 'JPY',
          ),
        );
        batch.insert(
          oldDb.itineraryItems,
          v4.ItineraryItemsData(
            id: 'voce',
            createdAt: stamp,
            updatedAt: stamp,
            tripId: tripId,
            date: '2027-04-02T00:00:00.000Z',
            startMinutes: 492,
            kind: 'transport',
            title: 'Shinkansen',
            place: 'Tokyo',
            notes: '',
          ),
        );
        batch.insert(
          oldDb.checklistCategories,
          v4.ChecklistCategoriesData(
            id: catId,
            createdAt: stamp,
            updatedAt: stamp,
            tripId: tripId,
            name: 'Documenti',
            position: 0,
            sortMode: 'manual',
          ),
        );
        batch.insert(
          oldDb.checklistItems,
          v4.ChecklistItemsData(
            id: 'passaporto',
            createdAt: stamp,
            updatedAt: stamp,
            tripId: tripId,
            categoryId: catId,
            title: 'Passaporto',
            done: 1,
            position: 3,
          ),
        );
      },
      validateItems: (newDb) async {
        final trip = (await newDb.select(newDb.trips).get()).single;
        expect(trip.id, tripId);
        expect(trip.title, 'Giappone 2027');
        expect(trip.endDate, '2027-04-15T00:00:00.000Z');
        final item = (await newDb.select(newDb.itineraryItems).get()).single;
        expect(item.id, 'voce');
        expect(item.startMinutes, 492);
        expect(item.kind, 'transport');
        expect(item.title, 'Shinkansen');
        final old = (await (newDb.select(
          newDb.checklistCategories,
        )..where((c) => c.id.equals(catId))).get()).single;
        expect(old.name, 'Documenti');
        expect(old.deletedAt, isNot(equals(null)));
        final preparation =
            (await (newDb.select(newDb.checklistCategories)..where(
                      (c) =>
                          c.kind.equals('preparation') & c.deletedAt.isNull(),
                    ))
                    .get())
                .single;
        final check = (await newDb.select(newDb.checklistItems).get()).single;
        expect(check.id, 'passaporto');
        expect(check.title, 'Passaporto');
        expect(check.done, 1);
        expect(check.categoryId, preparation.id);
        expect(check.position, 0);
        expect(await newDb.select(newDb.documents).get(), isEmpty);
      },
    );
  });

  // Migrazione v5 -> v7 (passa dalla 6): i documenti esistenti restano
  // identici e la nuova colonna del collegamento alla checklist è null.
  test(
    'da v5 a v14 i documenti restano intatti, checklistItemId null',
    () async {
      const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
      const stamp = '2026-12-01T10:00:00.000Z';

      await verifier.testWithDataIntegrity(
        oldVersion: 5,
        newVersion: 14,
        createOld: v5.DatabaseAtV5.new,
        createNew: v14.DatabaseAtV14.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch.insert(
            oldDb.trips,
            v5.TripsData(
              id: tripId,
              createdAt: stamp,
              updatedAt: stamp,
              title: 'Giappone 2027',
              destination: 'Tokyo',
              startDate: '2027-04-01T00:00:00.000Z',
              endDate: '2027-04-15T00:00:00.000Z',
              timeZone: 'Asia/Tokyo',
              baseCurrency: 'JPY',
            ),
          );
          batch.insert(
            oldDb.documents,
            v5.DocumentsData(
              id: 'doc',
              createdAt: stamp,
              updatedAt: stamp,
              tripId: tripId,
              title: 'Biglietto',
              kind: 'pdf',
              fileName: 'doc.pdf',
              itemId: 'voce',
            ),
          );
        },
        validateItems: (newDb) async {
          final trip = (await newDb.select(newDb.trips).get()).single;
          expect(trip.title, 'Giappone 2027');
          final doc = (await newDb.select(newDb.documents).get()).single;
          expect(doc.id, 'doc');
          expect(doc.title, 'Biglietto');
          expect(doc.fileName, 'doc.pdf');
          expect(doc.itemId, 'voce');
          expect(doc.checklistItemId, equals(null));
        },
      );
    },
  );

  // Migrazione v7 -> v9 (passa dalla 8): arrivano le tabelle delle spese e
  // dei cambi (già con il segno del cambio provvisorio),
  // vuote; il viaggio esistente resta identico.
  test('da v7 a v14 il viaggio resta, spese e cambi partono vuoti', () async {
    const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
    const stamp = '2026-12-01T10:00:00.000Z';

    await verifier.testWithDataIntegrity(
      oldVersion: 7,
      newVersion: 14,
      createOld: v7.DatabaseAtV7.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.trips,
          v7.TripsData(
            id: tripId,
            createdAt: stamp,
            updatedAt: stamp,
            title: 'Giappone 2027',
            destination: 'Tokyo',
            startDate: '2027-04-01T00:00:00.000Z',
            endDate: '2027-04-15T00:00:00.000Z',
            timeZone: 'Asia/Tokyo',
            baseCurrency: 'EUR',
          ),
        );
      },
      validateItems: (newDb) async {
        final trip = (await newDb.select(newDb.trips).get()).single;
        expect(trip.id, tripId);
        expect(trip.title, 'Giappone 2027');
        expect(trip.baseCurrency, 'EUR');
        expect(await newDb.select(newDb.expenses).get(), isEmpty);
        expect(await newDb.select(newDb.fxRates).get(), isEmpty);
      },
    );
  });

  // Migrazione v8 -> v9: le spese ricevono il segno del cambio provvisorio,
  // spento per quelle che c'erano già.
  test('da v8 a v14 le spese restano, con il cambio non provvisorio', () async {
    const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
    const expenseId = '6c1e2f3a-4b5d-4e6f-8a9b-0c1d2e3f4a5b';
    const stamp = '2026-12-01T10:00:00.000Z';

    await verifier.testWithDataIntegrity(
      oldVersion: 8,
      newVersion: 14,
      createOld: v8.DatabaseAtV8.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.trips,
          v8.TripsData(
            id: tripId,
            createdAt: stamp,
            updatedAt: stamp,
            title: 'Giappone 2027',
            destination: 'Tokyo',
            startDate: '2027-04-01T00:00:00.000Z',
            endDate: '2027-04-15T00:00:00.000Z',
            timeZone: 'Asia/Tokyo',
            baseCurrency: 'EUR',
          ),
        );
        batch.insert(
          oldDb.expenses,
          v8.ExpensesData(
            id: expenseId,
            createdAt: stamp,
            updatedAt: stamp,
            tripId: tripId,
            amountMinor: 1200,
            currency: 'JPY',
            baseAmountMinor: 732,
            fxRateToBase: 0.0061,
            fxRateDate: '2027-04-02T00:00:00.000Z',
            fxSource: 'ecb',
            category: 'food',
            date: '2027-04-02T00:00:00.000Z',
          ),
        );
      },
      validateItems: (newDb) async {
        final expense = (await newDb.select(newDb.expenses).get()).single;
        expect(expense.id, expenseId);
        expect(expense.amountMinor, 1200);
        expect(expense.baseAmountMinor, 732);
        expect(expense.fxProvisional, 0, reason: 'false in SQLite');
      },
    );
  });

  test('da v9 a v14 i viaggi restano, non archiviati', () async {
    const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
    const stamp = '2026-12-01T10:00:00.000Z';

    await verifier.testWithDataIntegrity(
      oldVersion: 9,
      newVersion: 14,
      createOld: v9.DatabaseAtV9.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.trips,
          v9.TripsData(
            id: tripId,
            createdAt: stamp,
            updatedAt: stamp,
            title: 'Giappone 2027',
            destination: 'Tokyo',
            startDate: '2027-04-01T00:00:00.000Z',
            endDate: '2027-04-15T00:00:00.000Z',
            timeZone: 'Asia/Tokyo',
            baseCurrency: 'EUR',
          ),
        );
      },
      validateItems: (newDb) async {
        final trip = (await newDb.select(newDb.trips).get()).single;
        expect(trip.id, tripId);
        expect(trip.title, 'Giappone 2027');
        expect(trip.archivedAt, null);
      },
    );
  });

  test('da v10 a v14 i viaggi restano, impostazioni vuote', () async {
    const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
    const stamp = '2026-12-01T10:00:00.000Z';

    await verifier.testWithDataIntegrity(
      oldVersion: 10,
      newVersion: 14,
      createOld: v10.DatabaseAtV10.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.trips,
          v10.TripsData(
            id: tripId,
            createdAt: stamp,
            updatedAt: stamp,
            title: 'Giappone 2027',
            destination: 'Tokyo',
            startDate: '2027-04-01T00:00:00.000Z',
            endDate: '2027-04-15T00:00:00.000Z',
            timeZone: 'Asia/Tokyo',
            baseCurrency: 'EUR',
          ),
        );
      },
      validateItems: (newDb) async {
        final trip = (await newDb.select(newDb.trips).get()).single;
        expect(trip.title, 'Giappone 2027');
        expect(await newDb.select(newDb.appSettings).get(), isEmpty);
      },
    );
  });

  // Migrazione v13 -> v14: le spese ricevono `kind` e `split`.
  test('da v13 a v14 le spese restano intatte e diventano kind = expense, '
      'split = null', () async {
    const tripId = '0b6f6f0e-3c1a-4d2e-9f3a-1a2b3c4d5e6f';
    const expenseId = '6c1e2f3a-4b5d-4e6f-8a9b-0c1d2e3f4a5b';
    const stamp = '2026-12-01T10:00:00.000Z';
    const day = '2027-04-02T00:00:00.000Z';

    await verifier.testWithDataIntegrity(
      oldVersion: 13,
      newVersion: 14,
      createOld: v13.DatabaseAtV13.new,
      createNew: v14.DatabaseAtV14.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.expenses,
          v13.ExpensesData(
            id: expenseId,
            createdAt: stamp,
            updatedAt: stamp,
            pushedAt: stamp,
            tripId: tripId,
            amountMinor: 1200,
            currency: 'JPY',
            baseAmountMinor: 732,
            fxRateToBase: 0.0061,
            fxRateDate: day,
            fxSource: 'ecb',
            fxProvisional: 0,
            category: 'food',
            date: day,
            payerId: 'uid-a',
            addedBy: 'uid-a',
          ),
        );
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.expenses).get(), [
          v14.ExpensesData(
            id: expenseId,
            createdAt: stamp,
            // La migrazione non è una modifica da inviare.
            updatedAt: stamp,
            pushedAt: stamp,
            tripId: tripId,
            amountMinor: 1200,
            currency: 'JPY',
            baseAmountMinor: 732,
            fxRateToBase: 0.0061,
            fxRateDate: day,
            fxSource: 'ecb',
            fxProvisional: 0,
            category: 'food',
            date: day,
            payerId: 'uid-a',
            addedBy: 'uid-a',
            kind: 'expense',
          ),
        ]);
      },
    );
  });
}
