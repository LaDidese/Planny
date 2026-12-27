import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/utils/clock.dart';
import 'package:tplanner/features/checklist/data/checklist_repository.dart';
import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/documents/data/document_providers.dart';
import 'package:tplanner/features/documents/data/document_repository.dart';
import 'package:tplanner/features/documents/data/document_source_picker.dart';
import 'package:tplanner/features/documents/data/documents_table.dart';
import 'package:tplanner/features/documents/data/screen_brightness_controller.dart';
import 'package:tplanner/features/documents/ui/document_form_screen.dart';
import 'package:tplanner/features/documents/ui/document_viewer_screen.dart';
import 'package:tplanner/features/itinerary/data/itinerary_items_table.dart';
import 'package:tplanner/features/itinerary/data/itinerary_repository.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

import '../../helpers/fixed_categories.dart';
import '../../helpers/settle.dart';
import '../../helpers/shared_trip.dart';
import 'documents_test_helpers.dart';

const _marco = 'File sul telefono di Marco';
const _other = 'File sul telefono di un altro membro';
const _switch = 'Visibile a tutti';

class _NoBrightness implements ScreenBrightnessController {
  @override
  Future<void> setMax() async {}

  @override
  Future<void> reset() async {}
}

/// Repository che, dopo ogni scrittura, fotografa il documento: ogni
/// fotografia è uno stato che un `pushPending` arrivato in quel momento
/// manderebbe al cloud.
class _RecordingRepository extends DocumentRepository {
  _RecordingRepository(this._db, DocumentFileStore files) : super(_db, files);

  final AppDatabase _db;
  final states = <Document>[];

  Future<void> _record(String id) async => states.add(
    await (_db.select(
      _db.documents,
    )..where((d) => d.id.equals(id))).getSingle(),
  );

  @override
  Future<void> updateDocument(
    String id, {
    required String title,
    required String? itemId,
    bool? shared,
  }) async {
    await super.updateDocument(
      id,
      title: title,
      itemId: itemId,
      shared: shared,
    );
    await _record(id);
  }

  @override
  Future<void> setShared(String id, bool shared) async {
    await super.setShared(id, shared);
    await _record(id);
  }

  @override
  Future<void> linkToChecklistItem(String id, String? checklistItemId) async {
    await super.linkToChecklistItem(id, checklistItemId);
    await _record(id);
  }
}

void main() {
  late AppDatabase db;
  late Directory tmp;
  late DocumentRepository docs;
  late FakeDocumentSourcePicker picker;
  late String tripId;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tplanner_shared_docs_');
    Directory('${tmp.path}/app').createSync();
    picker = FakeDocumentSourcePicker();
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Future<T> run<T>(WidgetTester tester, Future<T> Function() action) async =>
      (await tester.runAsync(action)) as T;

  /// Viaggio dal 13 al 15 maggio 2027; di base "oggi" è il 10 maggio.
  Future<void> open(
    WidgetTester tester, {
    bool shared = true,
    DateTime? today,
    bool recordWrites = false,
  }) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    final store = DocumentFileStore(() async => Directory('${tmp.path}/app'));
    docs = recordWrites
        ? _RecordingRepository(db, store)
        : DocumentRepository(db, store);
    tripId = await run(
      tester,
      () => TripRepository(db).createTrip(
        title: 'Toscana',
        destination: 'Italia',
        startDate: DateTime(2027, 5, 13),
        endDate: DateTime(2027, 5, 15),
        timeZone: 'Europe/Rome',
        baseCurrency: 'EUR',
      ),
    );
    if (shared) await tester.runAsync(() => shareTrip(db, tripId));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(
            () => today ?? DateTime(2027, 5, 10, 9),
          ),
          documentFileStoreProvider.overrideWithValue(store),
          documentRepositoryProvider.overrideWithValue(docs),
          documentSourcePickerProvider.overrideWithValue(picker),
          screenBrightnessControllerProvider.overrideWithValue(_NoBrightness()),
          documentPdfViewProvider.overrideWithValue(
            (file, onError) => const Text('Vista PDF'),
          ),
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

  /// Un documento arrivato da un altro membro: la riga senza il file.
  Future<String> arrived(
    WidgetTester tester, {
    String title = 'Biglietti',
    String? addedBy = 'um',
    String? itemId,
    String? checklistItemId,
    bool shared = true,
  }) => run(tester, () async {
    final row = await db
        .into(db.documents)
        .insertReturning(
          DocumentsCompanion.insert(
            tripId: tripId,
            title: title,
            kind: DocumentKind.pdf,
            fileName: '$title-altrove.pdf',
            shared: Value(shared),
            addedBy: Value(addedBy),
            itemId: Value(itemId),
            checklistItemId: Value(checklistItemId),
          ),
        );
    return row.id;
  });

  Future<String> mine(
    WidgetTester tester, {
    String title = 'Mio',
    bool shared = false,
    String? addedBy,
    String? itemId,
  }) {
    final path = writeSource(tmp, 'doc.pdf');
    return run(
      tester,
      () => docs.createDocument(
        tripId: tripId,
        sourcePath: path,
        title: title,
        shared: shared,
        addedBy: addedBy,
        itemId: itemId,
      ),
    );
  }

  Future<Document> saved(WidgetTester tester, String title) => run(
    tester,
    () => (db.select(
      db.documents,
    )..where((d) => d.title.equals(title))).getSingle(),
  );

  Future<String> addItem(WidgetTester tester) => run(
    tester,
    () => ItineraryRepository(db).createItem(
      tripId: tripId,
      date: DateTime(2027, 5, 13),
      startMinutes: 600,
      kind: ItemKind.transport,
      title: 'Treno',
    ),
  );

  Future<String> addTodo(WidgetTester tester, {DateTime? due}) async {
    final category = await run(tester, () => fixedCategoryId(db, tripId));
    return run(
      tester,
      () => ChecklistRepository(db).createItem(
        tripId: tripId,
        categoryId: category,
        title: 'Passaporto',
        dueDate: due,
      ),
    );
  }

  Future<void> newDocumentForm(WidgetTester tester) async {
    picker.file = writeSource(tmp, 'Volo.pdf');
    await go(tester, 'more/documents');
    await tester.tap(find.text('Aggiungi documento'));
    await settleIo(tester);
    await tester.tap(find.text('Da File'));
    await settleIo(tester);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TextButton, 'Salva'));
    await settleIo(tester);
  }

  /// Il modulo del documento, senza il visualizzatore sotto.
  void expectForm() {
    expect(find.byType(DocumentFormScreen), findsOneWidget);
    expect(
      find.byType(DocumentViewerScreen, skipOffstage: false),
      findsNothing,
    );
  }

  group('repository', () {
    test('createDocument e setShared', () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DocumentRepository(
        db,
        DocumentFileStore(() async => Directory('${tmp.path}/app')),
      );
      final plain = await repo.createDocument(
        tripId: 't',
        sourcePath: writeSource(tmp, 'a.pdf'),
        title: 'A',
      );
      var row = (await repo.watchDocument(plain).first)!;
      expect(row.shared, isFalse);
      expect(row.addedBy, isNull);

      await (db.update(db.documents)..where((d) => d.id.equals(plain))).write(
        DocumentsCompanion(updatedAt: Value(DateTime.utc(2020))),
      );
      await repo.setShared(plain, true);
      row = (await repo.watchDocument(plain).first)!;
      expect(row.shared, isTrue);
      expect(row.addedBy, isNull);
      expect(row.updatedAt.year, greaterThan(2020));

      final common = await repo.createDocument(
        tripId: 't',
        sourcePath: writeSource(tmp, 'b.pdf'),
        title: 'B',
        shared: true,
        addedBy: 'ua',
      );
      row = (await repo.watchDocument(common).first)!;
      expect(row.shared, isTrue);
      expect(row.addedBy, 'ua');
    });
  });

  group('interruttore "Visibile a tutti"', () {
    testWidgets('viaggio non condiviso: non c\'è, addedBy resta vuoto', (
      tester,
    ) async {
      await open(tester, shared: false);
      await newDocumentForm(tester);
      expect(find.text(_switch), findsNothing);
      await save(tester);
      final doc = await saved(tester, 'Volo');
      expect(doc.shared, isFalse);
      expect(doc.addedBy, isNull);
      await closeDatabase(tester, db.close);
    });

    testWidgets('viaggio condiviso: spento di default', (tester) async {
      await open(tester);
      await newDocumentForm(tester);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
      expect(
        find.text(
          'Gli altri membri vedranno titolo e dettagli; il file resta sul '
          'tuo telefono',
        ),
        findsOneWidget,
      );
      await save(tester);
      final doc = await saved(tester, 'Volo');
      expect(doc.shared, isFalse);
      expect(doc.addedBy, 'ua');
      await closeDatabase(tester, db.close);
    });

    testWidgets('acceso: il documento è comune', (tester) async {
      await open(tester);
      await newDocumentForm(tester);
      await tester.tap(find.text(_switch));
      await tester.pump();
      await save(tester);
      expect((await saved(tester, 'Volo')).shared, isTrue);
      await closeDatabase(tester, db.close);
    });

    testWidgets('in modifica cambia shared e non tocca addedBy', (
      tester,
    ) async {
      await open(tester);
      final id = await mine(tester);
      await go(tester, 'more/documents/$id/edit');
      await tester.tap(find.text(_switch));
      await tester.pump();
      await save(tester);
      final doc = await saved(tester, 'Mio');
      expect(doc.shared, isTrue);
      expect(doc.addedBy, isNull);
      await closeDatabase(tester, db.close);
    });
  });

  testWidgets('da comune a personale con un titolo nuovo: il titolo nuovo '
      'non è mai in una riga comune', (tester) async {
    await open(tester, recordWrites: true);
    final id = await mine(tester, title: 'Biglietti', shared: true);
    await go(tester, 'more/documents/$id/edit');
    await tester.enterText(find.byType(TextFormField), 'Segreto');
    await tester.tap(find.text(_switch));
    await tester.pump();
    await save(tester);

    final states = (docs as _RecordingRepository).states;
    expect(states, isNotEmpty);
    expect(
      states.where((d) => d.shared && d.title == 'Segreto'),
      isEmpty,
      reason: 'un invio in quel momento manderebbe il titolo come comune',
    );
    final doc = await saved(tester, 'Segreto');
    expect(doc.shared, isFalse);
    await closeDatabase(tester, db.close);
  });

  group('file sul telefono di un altro', () {
    testWidgets('elenco: scritta con il nome, il tocco apre il modulo', (
      tester,
    ) async {
      await open(tester);
      await arrived(tester);
      await go(tester, 'more/documents');
      expect(find.text(_marco), findsOneWidget);
      await tester.tap(find.text('Biglietti'));
      await settleIo(tester);
      expectForm();
      await closeDatabase(tester, db.close);
    });

    testWidgets('quello di un altro si rinomina, senza interruttore né '
        '"Sostituisci file"', (tester) async {
      await open(tester);
      await arrived(tester);
      await go(tester, 'more/documents');
      await tester.tap(find.text('Biglietti'));
      await settleIo(tester);
      expectForm();
      expect(find.text(_switch), findsNothing);
      expect(find.text('Sostituisci file'), findsNothing);
      expect(find.text('Elimina'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Volo Marco');
      await save(tester);
      final doc = await saved(tester, 'Volo Marco');
      expect(doc.shared, isTrue);
      expect(doc.addedBy, 'um');
      expect(find.text(_marco), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('senza autore e senza file: niente interruttore', (
      tester,
    ) async {
      await open(tester);
      await arrived(tester, addedBy: null);
      await go(tester, 'more/documents');
      await tester.tap(find.text('Biglietti'));
      await settleIo(tester);
      expectForm();
      expect(find.text(_switch), findsNothing);
      await closeDatabase(tester, db.close);
    });

    testWidgets('quello di un altro si elimina', (tester) async {
      await open(tester);
      await arrived(tester);
      await go(tester, 'more/documents');
      await tester.tap(find.text('Biglietti'));
      await settleIo(tester);
      await tester.ensureVisible(find.text('Elimina'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Elimina'));
      await settleIo(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextButton, 'Elimina'),
        ),
      );
      await settleIo(tester);
      expect((await saved(tester, 'Biglietti')).deletedAt, isNotNull);
      expect(find.byType(DocumentFormScreen), findsNothing);
      expect(find.text('Biglietti'), findsNothing);
      await closeDatabase(tester, db.close);
    });

    testWidgets('personale, senza autore e senza file: si ripara come sempre', (
      tester,
    ) async {
      await open(tester);
      final id = await arrived(tester, addedBy: null, shared: false);
      await go(tester, 'more/documents');
      expect(find.textContaining('File sul telefono'), findsNothing);
      await tester.tap(find.text('Biglietti'));
      await settleIo(tester);
      expect(find.byType(DocumentViewerScreen), findsOneWidget);
      expect(find.text('Impossibile aprire il file'), findsOneWidget);
      expect(find.text('Sostituisci file'), findsOneWidget);
      expect(find.text('Elimina'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      await go(tester, 'more/documents/$id/edit');
      expect(find.text('Sostituisci file'), findsOneWidget);
      expect(find.text(_switch), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('autore sconosciuto, vuoto o tolto: scritta generica', (
      tester,
    ) async {
      await open(tester);
      await arrived(tester, title: 'Senza autore', addedBy: null);
      await arrived(tester, title: 'Sconosciuto', addedBy: 'ux');
      await arrived(tester, title: 'Tolto');
      await tester.runAsync(
        () => (db.update(db.members)..where((m) => m.id.equals('um'))).write(
          MembersCompanion(deletedAt: Value(DateTime.utc(2027))),
        ),
      );
      await go(tester, 'more/documents');
      expect(find.text(_other), findsNWidgets(3));
      await closeDatabase(tester, db.close);
    });

    testWidgets('con il file sul telefono si apre come sempre', (tester) async {
      await open(tester);
      await mine(tester, shared: true, addedBy: 'um');
      await go(tester, 'more/documents');
      expect(find.textContaining('File sul telefono'), findsNothing);
      await tester.tap(find.text('Mio'));
      await settleIo(tester);
      expect(find.text('Vista PDF'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('mio con il file perso: "Impossibile aprire il file"', (
      tester,
    ) async {
      await open(tester);
      await arrived(tester, addedBy: 'ua');
      await go(tester, 'more/documents');
      expect(find.textContaining('File sul telefono'), findsNothing);
      await tester.tap(find.text('Biglietti'));
      await settleIo(tester);
      expect(find.text('Impossibile aprire il file'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('viaggio non condiviso: come prima', (tester) async {
      await open(tester, shared: false);
      await arrived(tester);
      await go(tester, 'more/documents');
      expect(find.textContaining('File sul telefono'), findsNothing);
      await closeDatabase(tester, db.close);
    });

    testWidgets('visualizzatore raggiunto lo stesso: scritta, niente azioni', (
      tester,
    ) async {
      await open(tester);
      final id = await arrived(tester);
      await go(tester, 'more/documents/$id');
      expect(find.text(_marco), findsOneWidget);
      expect(find.text('Sostituisci file'), findsNothing);
      expect(find.text('Elimina'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      await closeDatabase(tester, db.close);
    });

    Future<void> expectSheetThenForm(WidgetTester tester, Finder button) async {
      await tester.tap(button);
      await settleIo(tester);
      expect(find.text(_marco), findsOneWidget);
      await tester.tap(find.text(_marco));
      await settleIo(tester);
      expectForm();
    }

    testWidgets('biglietto in Itinerario: foglio con la scritta', (
      tester,
    ) async {
      await open(tester);
      await arrived(tester, itemId: await addItem(tester));
      await go(tester, 'itinerary/days/2027-05-13');
      await expectSheetThenForm(
        tester,
        find.byIcon(Icons.confirmation_number_outlined),
      );
      await closeDatabase(tester, db.close);
    });

    testWidgets('graffetta in Checklist: foglio con la scritta', (
      tester,
    ) async {
      await open(tester);
      await arrived(tester, checklistItemId: await addTodo(tester));
      await go(tester, 'checklist');
      await expectSheetThenForm(tester, find.byIcon(Icons.attach_file));
      await closeDatabase(tester, db.close);
    });

    testWidgets('Oggi: biglietto della voce di adesso', (tester) async {
      await open(tester, today: DateTime(2027, 5, 13, 10, 5));
      await arrived(tester, itemId: await addItem(tester));
      await go(tester, 'today');
      await expectSheetThenForm(tester, find.text('Apri il biglietto'));
      await closeDatabase(tester, db.close);
    });

    testWidgets('più biglietti: nel foglio si apre solo quello che c\'è', (
      tester,
    ) async {
      await open(tester);
      final item = await addItem(tester);
      await arrived(tester, itemId: item);
      await mine(tester, itemId: item);
      await go(tester, 'itinerary/days/2027-05-13');
      await tester.tap(find.byIcon(Icons.confirmation_number_outlined));
      await settleIo(tester);
      expect(find.text(_marco), findsOneWidget);
      await tester.tap(find.text('Mio'));
      await settleIo(tester);
      expect(find.text('Vista PDF'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('modulo della voce: scritta, il tocco apre il modulo', (
      tester,
    ) async {
      await open(tester);
      final item = await addItem(tester);
      await arrived(tester, itemId: item);
      await go(tester, 'itinerary/items/$item');
      expect(find.text(_marco), findsOneWidget);
      await tester.ensureVisible(find.text('Biglietti'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Biglietti'));
      await settleIo(tester);
      expectForm();
      await closeDatabase(tester, db.close);
    });
  });
}
