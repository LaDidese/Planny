import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/account_switch.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/sync_engine.dart';
import 'package:tplanner/core/utils/ids.dart';
import 'package:tplanner/features/checklist/data/checklist_repository.dart';
import 'package:tplanner/features/checklist/data/checklist_tables.dart';
import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/documents/data/documents_table.dart';
import 'package:tplanner/features/expenses/data/receipt_files.dart';
import 'package:tplanner/features/itinerary/data/itinerary_items_table.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/trips/data/trip_remover.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

const ua = 'uid-anna';
const ub = 'uid-bruno';

/// Un cloud che scrive la chiamata numero [loseAt] (da 1) ma poi non
/// risponde: come l'app chiusa dopo l'invio e prima della conferma.
class _LosingConfirmation extends FakeRemoteStore {
  _LosingConfirmation(this.loseAt);
  final int loseAt;
  int _calls = 0;

  @override
  Future<void> write(List<RemoteRow> rows) async {
    _calls++;
    await super.write(rows);
    if (_calls == loseAt) throw const RemoteUnavailable('conferma persa');
  }
}

/// Registra i viaggi tolti, poi li cancella come `TripRemover`.
class _RecordingRemover extends TripRemover {
  _RecordingRemover(AppDatabase db)
    : _repo = TripRepository(db),
      super(
        TripRepository(db),
        DocumentFileStore(() => throw UnimplementedError()),
        ReceiptFiles(DocumentFileStore(() => throw UnimplementedError())),
      );

  final TripRepository _repo;
  final removed = <String>[];

  @override
  Future<void> remove(String tripId) async {
    removed.add(tripId);
    await _repo.deleteTrip(tripId);
  }
}

/// Il cloud [inner] con l'elenco dei viaggi (`watchMyTripIds`) guidato dal
/// test e un aggancio prima di ogni scrittura.
class _Controlled implements RemoteStore {
  _Controlled(this.inner);

  final RemoteStore inner;
  final lists = StreamController<List<String>>.broadcast();
  Future<void> Function()? beforeWrite;

  @override
  Future<void> write(List<RemoteRow> rows) async {
    final hook = beforeWrite;
    beforeWrite = null;
    if (hook != null) await hook();
    return inner.write(rows);
  }

  @override
  Stream<List<RemoteRow>> watchTrip(String tripId) => inner.watchTrip(tripId);

  @override
  Stream<List<String>> watchMyTripIds(String uid) => lists.stream;

  @override
  Future<void> createInvite({
    required String code,
    required String tripId,
    required String createdBy,
    required DateTime expiresAt,
  }) => inner.createInvite(
    code: code,
    tripId: tripId,
    createdBy: createdBy,
    expiresAt: expiresAt,
  );

  @override
  Future<void> deleteInvite(String code) => inner.deleteInvite(code);

  @override
  Future<InviteInfo?> readInvite(String code) => inner.readInvite(code);

  @override
  Future<ActiveInvite?> readActiveInvite(String tripId) =>
      inner.readActiveInvite(tripId);

  @override
  Future<void> retireInvites({
    required String tripId,
    required List<String> codes,
  }) => inner.retireInvites(tripId: tripId, codes: codes);

  @override
  Future<void> deleteMember(String tripId, String uid) =>
      inner.deleteMember(tripId, uid);
}

void main() {
  late AppDatabase a;
  late AppDatabase b;
  late FakeRemoteStore cloud;
  late SyncEngine ea;
  late SyncEngine eb;
  // Orari espliciti, dopo quelli di creazione delle righe.
  final base = DateTime.now().toUtc().add(const Duration(hours: 1));
  DateTime at(int minutes) => base.add(Duration(minutes: minutes));

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    a = AppDatabase(NativeDatabase.memory());
    b = AppDatabase(NativeDatabase.memory());
    cloud = FakeRemoteStore();
    ea = SyncEngine(a, cloud, accountUid: ua);
    eb = SyncEngine(b, cloud, accountUid: ub);
  });

  tearDown(() async {
    await ea.stop();
    await eb.stop();
    await a.close();
    await b.close();
  });

  // ---------------------------------------------------------------- aiuti

  Future<void> addMember(
    AppDatabase db,
    String tripId,
    String uid,
    MemberRole role,
  ) => db
      .into(db.members)
      .insert(
        MembersCompanion.insert(
          id: Value(uid),
          tripId: tripId,
          uid: uid,
          displayName: uid,
          role: role,
        ),
      );

  /// Un viaggio sul telefono di Anna, condiviso con il suo account, con lei
  /// come organizzatrice (come farà `SharingService.share`).
  Future<String> sharedTripOnA() async {
    final id = await TripRepository(a).createTrip(
      title: 'Giappone',
      destination: 'Tokyo',
      startDate: DateTime(2027, 4, 1),
      endDate: DateTime(2027, 4, 15),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );
    await (a.update(a.trips)..where((t) => t.id.equals(id))).write(
      TripsCompanion(
        sharedAt: Value(DateTime.now().toUtc()),
        accountUid: const Value(ua),
      ),
    );
    await addMember(a, id, ua, MemberRole.organizer);
    return id;
  }

  Future<void> pull(SyncEngine engine, String tripId) async =>
      engine.applyRemote(await cloud.watchTrip(tripId).first);

  /// Bruno entra (come farà `JoinService`): scrive il suo membro nel cloud
  /// e scarica il viaggio.
  Future<void> joinB(String tripId) async {
    final now = DateTime.now().toUtc();
    await cloud.write([
      RemoteRow(
        collection: SyncCollection.members,
        tripId: tripId,
        id: ub,
        data: {
          'id': ub,
          'tripId': tripId,
          'uid': ub,
          'displayName': 'Bruno',
          'role': 'participant',
          'createdAt': now,
          'updatedAt': now,
          'deletedAt': null,
        },
      ),
    ]);
    await pull(eb, tripId);
  }

  /// Anna condivide, invia, Bruno entra: il punto di partenza dei test.
  Future<String> sharedWithBoth() async {
    final id = await sharedTripOnA();
    await ea.pushPending();
    await joinB(id);
    await pull(ea, id);
    cloud.writes.clear();
    return id;
  }

  Future<String> addItem(AppDatabase db, String tripId, String title) => db
      .into(db.itineraryItems)
      .insertReturning(
        ItineraryItemsCompanion.insert(
          tripId: tripId,
          date: DateTime.utc(2027, 4, 2),
          kind: ItemKind.activity,
          title: title,
        ),
      )
      .then((row) => row.id);

  Future<ItineraryItem?> item(AppDatabase db, String id) => (db.select(
    db.itineraryItems,
  )..where((i) => i.id.equals(id))).getSingleOrNull();

  Future<void> setItem(
    AppDatabase db,
    String id, {
    String? title,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) => (db.update(db.itineraryItems)..where((i) => i.id.equals(id))).write(
    ItineraryItemsCompanion(
      title: title == null ? const Value.absent() : Value(title),
      updatedAt: updatedAt == null ? const Value.absent() : Value(updatedAt),
      deletedAt: deletedAt == null ? const Value.absent() : Value(deletedAt),
    ),
  );

  Future<String> addDocument(
    AppDatabase db,
    String tripId, {
    required bool shared,
  }) => db
      .into(db.documents)
      .insertReturning(
        DocumentsCompanion.insert(
          tripId: tripId,
          title: 'Passaporto',
          kind: DocumentKind.pdf,
          fileName: 'passaporto.pdf',
          shared: Value(shared),
          addedBy: const Value(ua),
        ),
      )
      .then((row) => row.id);

  Future<void> setShared(AppDatabase db, String id, bool shared) =>
      (db.update(db.documents)..where((d) => d.id.equals(id))).write(
        DocumentsCompanion(shared: Value(shared)),
      );

  Future<Document?> document(AppDatabase db, String id) => (db.select(
    db.documents,
  )..where((d) => d.id.equals(id))).getSingleOrNull();

  Future<Trip?> trip(AppDatabase db, String id) =>
      (db.select(db.trips)..where((t) => t.id.equals(id))).getSingleOrNull();

  Iterable<RemoteRow> written() => cloud.writes.expand((w) => w);
  Iterable<String> writtenIds() => written().map((r) => r.id);

  // ---------------------------------------------------------------- invio e ricezione

  test('una modifica sul telefono A arriva a B', () async {
    final tripId = await sharedWithBoth();
    final id = await addItem(a, tripId, 'Tempio');

    final result = await ea.pushPending();
    await pull(eb, tripId);

    expect(result.sent, 1);
    expect(result.offline, isFalse);
    expect((await item(b, id))!.title, 'Tempio');
  });

  test('modifiche incrociate su righe diverse arrivano tutte', () async {
    final tripId = await sharedWithBoth();
    final fromA = await addItem(a, tripId, 'Da Anna');
    final fromB = await addItem(b, tripId, 'Da Bruno');

    await ea.pushPending();
    await eb.pushPending();
    await pull(ea, tripId);
    await pull(eb, tripId);

    for (final db in [a, b]) {
      expect((await item(db, fromA))!.title, 'Da Anna');
      expect((await item(db, fromB))!.title, 'Da Bruno');
    }
  });

  test(
    'stessa riga cambiata su A e B: vince la più recente su tutti e due',
    () async {
      final tripId = await sharedWithBoth();
      final id = await addItem(a, tripId, 'Tempio');
      await ea.pushPending();
      await pull(eb, tripId);

      await setItem(a, id, title: 'Di Anna', updatedAt: at(1));
      await setItem(b, id, title: 'Di Bruno', updatedAt: at(2));
      await ea.pushPending();
      await eb.pushPending();
      await pull(ea, tripId);
      await pull(eb, tripId);

      for (final db in [a, b]) {
        final row = (await item(db, id))!;
        expect(row.title, 'Di Bruno');
        expect(row.updatedAt, at(2));
      }
    },
  );

  test(
    'la più recente vince anche se la più vecchia arriva al cloud dopo',
    () async {
      final tripId = await sharedWithBoth();
      final id = await addItem(a, tripId, 'Tempio');
      await ea.pushPending();
      await pull(eb, tripId);

      await setItem(a, id, title: 'Di Anna', updatedAt: at(1));
      await setItem(b, id, title: 'Di Bruno', updatedAt: at(2));
      // Bruno (più recente) invia per primo, Anna lo sovrascrive nel cloud.
      await eb.pushPending();
      await ea.pushPending();
      // Bruno vede nel cloud una versione più vecchia della sua: la rimanda.
      await pull(eb, tripId);
      await eb.pushPending();
      await pull(ea, tripId);

      expect(cloud.writes.last.single.data['title'], 'Di Bruno');
      for (final db in [a, b]) {
        expect((await item(db, id))!.title, 'Di Bruno');
      }
    },
  );

  test('a parità di updatedAt resta la riga del telefono', () async {
    final tripId = await sharedWithBoth();
    final id = await addItem(a, tripId, 'Tempio');
    await setItem(a, id, title: 'Di Anna', updatedAt: at(1));
    await ea.pushPending();
    final pushed = cloud.writes.last.single;

    // Arriva una riga con lo stesso updatedAt ma un altro titolo.
    await ea.applyRemote([
      RemoteRow(
        collection: pushed.collection,
        tripId: pushed.tripId,
        id: pushed.id,
        data: {...pushed.data, 'title': 'Di Bruno'},
      ),
    ]);

    final row = (await item(a, id))!;
    expect(row.title, 'Di Anna');
    expect(row.updatedAt, at(1));
    expect(row.pushedAt, at(1), reason: 'non va rimandata');
  });

  test('una cancellazione morbida arriva', () async {
    final tripId = await sharedWithBoth();
    final id = await addItem(a, tripId, 'Tempio');
    await ea.pushPending();
    await pull(eb, tripId);

    await setItem(a, id, deletedAt: at(1), updatedAt: at(1));
    await ea.pushPending();
    await pull(eb, tripId);

    expect((await item(b, id))!.deletedAt, at(1));
  });

  test('una riga arrivata non si rimanda indietro', () async {
    final tripId = await sharedWithBoth();
    final id = await addItem(a, tripId, 'Tempio');
    await ea.pushPending();
    await pull(eb, tripId);
    cloud.writes.clear();

    final row = (await item(b, id))!;
    expect(row.pushedAt, row.updatedAt, reason: 'scritta con pushedAt');
    final result = await eb.pushPending();

    expect(result.sent, 0);
    expect(cloud.writes, isEmpty);
    // Nemmeno il viaggio e i membri arrivati con l'ingresso.
    expect((await trip(b, tripId))!.pushedAt, isNotNull);
  });

  // ---------------------------------------------------------------- gruppi

  test('prima condivisione: prima viaggio e organizzatore da soli, poi le '
      'righe, nessun rifiuto', () async {
    // Come le regole: le righe vedono il cloud prima della scrittura.
    cloud.rowsNeedTripBefore = true;
    final tripId = await sharedTripOnA(); // viaggio, 2 categorie, membro
    await addItem(a, tripId, 'Tempio');

    final result = await ea.pushPending();

    expect(result.rejected, 0);
    expect(result.sent, 5);
    expect(cloud.writes, hasLength(2));
    expect(
      {for (final r in cloud.writes.first) '${r.collection.name}/${r.id}'},
      {'trips/$tripId', 'members/$ua'},
    );
    expect(
      cloud.writes[1].map((r) => r.collection),
      everyElement(isNot(anyOf(SyncCollection.trips, SyncCollection.members))),
    );
    expect(cloud.writes[1], hasLength(3));
    expect(await ea.pendingRows(), 0);

    // Dopo, una modifica al viaggio e una riga vanno insieme.
    cloud.writes.clear();
    await (a.update(a.trips)..where((t) => t.id.equals(tripId))).write(
      const TripsCompanion(title: Value('Giappone 2027')),
    );
    await addItem(a, tripId, 'Castello');
    await ea.pushPending();
    expect(cloud.writes.map((w) => w.length), [2]);
  });

  test('1200 righe: viaggio e organizzatore da soli, poi 3 scritture, tutte '
      'arrivate', () async {
    final tripId = await sharedTripOnA(); // viaggio, 2 categorie, membro
    await a.batch((batch) {
      batch.insertAll(a.itineraryItems, [
        for (var i = 0; i < 1196; i++)
          ItineraryItemsCompanion.insert(
            tripId: tripId,
            date: DateTime.utc(2027, 4, 2),
            kind: ItemKind.activity,
            title: 'Voce $i',
          ),
      ]);
    });

    final result = await ea.pushPending();

    expect(result.sent, 1200);
    expect(cloud.writes.map((w) => w.length), [2, 500, 500, 198]);
    expect(await cloud.watchTrip(tripId).first, hasLength(1200));
    expect(
      {for (final r in cloud.writes.first) '${r.collection.name}/${r.id}'},
      {'trips/$tripId', 'members/$ua'},
    );
  });

  test('app chiusa a metà invio: tutto arriva, nessuna riga due volte con '
      'dati diversi, pushedAt solo dopo la conferma', () async {
    // Scritture: viaggio e membro, 500 confermate, 500 senza conferma.
    final losing = _LosingConfirmation(3);
    final engine = SyncEngine(a, losing, accountUid: ua);
    final tripId = await sharedTripOnA();
    await a.batch((batch) {
      batch.insertAll(a.itineraryItems, [
        for (var i = 0; i < 1196; i++)
          ItineraryItemsCompanion.insert(
            tripId: tripId,
            date: DateTime.utc(2027, 4, 2),
            kind: ItemKind.activity,
            title: 'Voce $i',
          ),
      ]);
    });

    final first = await engine.pushPending();
    expect(first.offline, isTrue);
    expect(first.sent, 502);
    // La terza scrittura è nel cloud ma senza conferma: pushedAt resta.
    final lost = losing.writes[2];
    for (final row in lost.where(
      (r) => r.collection == SyncCollection.itineraryItems,
    )) {
      expect((await item(a, row.id))!.pushedAt, isNull);
    }
    await engine.stop();

    // L'app riparte.
    final again = SyncEngine(a, losing, accountUid: ua);
    final second = await again.pushPending();
    await again.stop();

    expect(second.offline, isFalse);
    expect(second.sent, 698);
    expect(await losing.watchTrip(tripId).first, hasLength(1200));
    final versions = <String, Map<String, Object?>>{};
    for (final row in losing.writes.expand((w) => w)) {
      final key = '${row.collection.name}/${row.id}';
      final before = versions[key];
      if (before != null) expect(row.data, before, reason: key);
      versions[key] = row.data;
    }
    expect(await engine.pendingRows(), 0);
  });

  // ---------------------------------------------------------------- rete e rifiuti

  test(
    'senza rete: offline, pushedAt invariato; poi con la rete si invia',
    () async {
      final tripId = await sharedWithBoth();
      final id = await addItem(a, tripId, 'Tempio');
      cloud.online = false;

      final offline = await ea.pushPending();
      expect(offline.offline, isTrue);
      expect(offline.sent, 0);
      expect((await item(a, id))!.pushedAt, isNull);
      expect((await ea.status.first).state, SyncState.offline);
      expect((await ea.status.first).pendingRows, 1);

      cloud.online = true;
      final online = await ea.pushPending();
      expect(online.offline, isFalse);
      expect(online.sent, 1);
      expect((await item(a, id))!.pushedAt, (await item(a, id))!.updatedAt);
      expect((await ea.status.first).state, SyncState.idle);
    },
  );

  test('riga respinta: le altre arrivano, quella no, nessun riprovo finché '
      'non cambia, stato in errore', () async {
    final tripId = await sharedWithBoth();
    final bad = await addItem(a, tripId, 'Respinta');
    final good1 = await addItem(a, tripId, 'Buona 1');
    final good2 = await addItem(a, tripId, 'Buona 2');
    cloud.rejectIds = {bad};

    final result = await ea.pushPending();
    expect(result.sent, 2);
    expect(result.rejected, 1);
    final remoteIds = (await cloud.watchTrip(tripId).first).map((r) => r.id);
    expect(remoteIds, containsAll([good1, good2]));
    expect(remoteIds, isNot(contains(bad)));
    final status = await ea.status.first;
    expect(status.state, SyncState.error);
    expect(status.errorMessage, isNotNull);
    expect(status.pendingRows, 1);

    // Al giro dopo non si riprova.
    cloud.writes.clear();
    final again = await ea.pushPending();
    expect(again.rejected, 0);
    expect(cloud.writes, isEmpty);
    expect((await ea.status.first).state, SyncState.error);

    // Cambiata di nuovo (es. orologio sistemato): riparte.
    cloud.rejectIds = {};
    await setItem(a, bad, title: 'Corretta', updatedAt: at(1));
    final fixed = await ea.pushPending();
    expect(fixed.sent, 1);
    expect((await ea.status.first).state, SyncState.idle);
  });

  test('viaggio e proprio membro respinti: le altre righe del viaggio non '
      'partono e non si segnano respinte, si riprovano dopo', () async {
    final tripId = await sharedTripOnA();
    final id = await addItem(a, tripId, 'Tempio');
    cloud.rowsNeedTripBefore = true; // come le regole vere
    cloud.rejectIds = {tripId};

    final first = await ea.pushPending();
    expect(first.sent, 0);
    expect(first.rejected, 2, reason: 'solo viaggio e proprio membro');
    expect(writtenIds(), isNot(contains(id)));

    // Le righe del viaggio respinto non hanno provato a partire: appena
    // viaggio e membro passano (qui cambiano tutti e due), partono anche
    // loro, nella stessa sessione.
    cloud.rejectIds = {};
    await (a.update(a.trips)..where((t) => t.id.equals(tripId))).write(
      TripsCompanion(title: const Value('Giappone 2027')),
    );
    await (a.update(a.members)..where((m) => m.id.equals(ua))).write(
      MembersCompanion(displayName: const Value('Anna')),
    );
    final second = await ea.pushPending();
    expect(second.rejected, 0);
    expect(
      (await cloud.watchTrip(tripId).first).map((r) => r.id),
      contains(id),
    );
    expect(await ea.pendingRows(), 0);
  });

  // ---------------------------------------------------------------- documenti

  test(
    'un documento personale non arriva mai, nemmeno se esisteva prima '
    'della condivisione o passa a comune e torna personale offline',
    () async {
      final tripId = await TripRepository(a).createTrip(
        title: 'Giappone',
        destination: 'Tokyo',
        startDate: DateTime(2027, 4, 1),
        endDate: DateTime(2027, 4, 15),
        timeZone: 'Asia/Tokyo',
        baseCurrency: 'JPY',
      );
      final before = await addDocument(a, tripId, shared: false);
      await (a.update(a.trips)..where((t) => t.id.equals(tripId))).write(
        TripsCompanion(
          sharedAt: Value(DateTime.now().toUtc()),
          accountUid: const Value(ua),
        ),
      );
      await addMember(a, tripId, ua, MemberRole.organizer);
      await ea.pushPending();

      cloud.online = false;
      final flipped = await addDocument(a, tripId, shared: false);
      await setShared(a, flipped, true);
      await setShared(a, flipped, false);
      cloud.online = true;
      await ea.pushPending();

      expect(writtenIds(), isNot(contains(before)));
      expect(
        written().where((r) => r.id == flipped && r.data['shared'] != false),
        isEmpty,
        reason: 'mai partito come comune',
      );
      expect(
        (await cloud.watchTrip(tripId).first).map((r) => r.id),
        isNot(anyOf(contains(before), contains(flipped))),
      );
      expect(await ea.pendingRows(), 0);
    },
  );

  test('documento comune che torna personale: lapide con le sole chiavi '
      'ammesse, gli altri lo tolgono', () async {
    final tripId = await sharedWithBoth();
    final id = await addDocument(a, tripId, shared: true);
    await ea.pushPending();
    await pull(eb, tripId);
    expect((await document(b, id))!.deletedAt, isNull);
    cloud.writes.clear();

    await setShared(a, id, false);
    await ea.pushPending();

    final local = (await document(a, id))!;
    final tombstone = cloud.writes.single.single;
    expect(tombstone.data.keys.toSet(), {
      'id',
      'tripId',
      'shared',
      'deletedAt',
      'updatedAt',
      'createdAt',
      'addedBy',
    });
    expect(tombstone.data['shared'], isFalse);
    expect(tombstone.data['deletedAt'], local.updatedAt);
    expect(tombstone.data['updatedAt'], local.updatedAt);
    expect(tombstone.data['createdAt'], local.createdAt);
    expect(tombstone.data['addedBy'], ua);
    // Sul telefono di Anna resta.
    expect(local.deletedAt, isNull);
    expect(local.title, 'Passaporto');

    await pull(eb, tripId);
    final other = (await document(b, id))!;
    expect(other.deletedAt, local.updatedAt);
    expect(other.shared, isFalse);
    expect(other.title, 'Passaporto', reason: 'la lapide non svuota i campi');
  });

  test('documento proprio tornato personale: una modifica più recente di un '
      'altro non lo rende di nuovo comune, riparte la lapide', () async {
    final tripId = await sharedWithBoth();
    final id = await addDocument(a, tripId, shared: true);
    await ea.pushPending();
    await pull(eb, tripId);

    // Anna lo rende personale (senza inviare); Bruno, dopo, ne cambia il
    // titolo e invia.
    await setShared(a, id, false);
    await (b.update(b.documents)..where((d) => d.id.equals(id))).write(
      DocumentsCompanion(title: const Value('Visto'), updatedAt: Value(at(5))),
    );
    await eb.pushPending();
    cloud.writes.clear();

    await pull(ea, tripId);

    final local = (await document(a, id))!;
    expect(local.shared, isFalse);
    expect(local.title, 'Passaporto');
    expect(local.deletedAt, isNull);
    expect(local.updatedAt.isAfter(at(5)), isTrue);

    await ea.pushPending();
    final tombstone = cloud.writes.single.single;
    expect(tombstone.id, id);
    expect(tombstone.data['shared'], isFalse);
    expect((tombstone.data['updatedAt']! as DateTime).isAfter(at(5)), isTrue);

    await pull(eb, tripId);
    final other = (await document(b, id))!;
    expect(other.shared, isFalse);
    expect(other.deletedAt, isNotNull);
  });

  test('stesso account su due telefoni: personale e poi di nuovo comune sul '
      'primo, resta comune e vivo su tutti e due', () async {
    final tripId = await sharedWithBoth();
    // Il secondo telefono di Anna (per esempio l'iPad).
    final c = AppDatabase(NativeDatabase.memory());
    final ec = SyncEngine(c, cloud, accountUid: ua);
    addTearDown(() async {
      await ec.stop();
      await c.close();
    });
    await ec.applyJoinedTrip(tripId, await cloud.watchTrip(tripId).first);

    final id = await addDocument(a, tripId, shared: true);
    await ea.pushPending();
    await pull(ec, tripId);
    // Personale sul primo: la lapide arriva al secondo.
    await setShared(a, id, false);
    await ea.pushPending();
    await pull(ec, tripId);
    expect((await document(c, id))!.deletedAt, isNotNull);
    // Di nuovo comune sul primo.
    await setShared(a, id, true);
    await ea.pushPending();

    await pull(ec, tripId);
    await ec.pushPending();
    await pull(ea, tripId);
    await ea.pushPending();
    await pull(ec, tripId);

    for (final db in [a, c]) {
      final doc = (await document(db, id))!;
      expect(doc.shared, isTrue);
      expect(doc.deletedAt, isNull);
    }
  });

  test('la lapide di un documento che il telefono non ha si ignora', () async {
    final tripId = await sharedWithBoth();
    final id = newId();
    final now = at(1);
    await eb.applyRemote([
      RemoteRow(
        collection: SyncCollection.documents,
        tripId: tripId,
        id: id,
        data: {
          'id': id,
          'tripId': tripId,
          'shared': false,
          'deletedAt': now,
          'updatedAt': now,
          'createdAt': now,
          'addedBy': ua,
        },
      ),
    ]);

    expect(await document(b, id), isNull);
  });

  test('una riga non leggibile si salta, le altre si scrivono', () async {
    final tripId = await sharedWithBoth();
    final id = await addItem(a, tripId, 'Tempio');
    await ea.pushPending();
    final rows = await cloud.watchTrip(tripId).first;
    final good = rows.firstWhere((r) => r.id == id);
    final bad = RemoteRow(
      collection: SyncCollection.itineraryItems,
      tripId: tripId,
      id: newId(),
      data: {...good.data, 'kind': 'teletrasporto'},
    );

    await eb.applyRemote([bad, ...rows]);

    expect((await item(b, id))!.title, 'Tempio');
    expect(await item(b, bad.id), isNull);
    expect(eb.unreadableRows, 1);
  });

  test('una modifica arrivata che il database non accetta si salta, le altre '
      'dello stesso viaggio si scrivono', () async {
    final tripId = await sharedWithBoth();
    final badId = await addItem(a, tripId, 'Tempio');
    final goodId = await addItem(a, tripId, 'Castello');
    await ea.pushPending();
    await pull(eb, tripId);
    final rows = await cloud.watchTrip(tripId).first;
    RemoteRow changed(String id, String title) {
      final row = rows.firstWhere((r) => r.id == id);
      return RemoteRow(
        collection: row.collection,
        tripId: row.tripId,
        id: row.id,
        data: {...row.data, 'title': title, 'updatedAt': at(5)},
      );
    }

    // Titolo oltre i 200 caratteri: Drift lo rifiuta (InvalidDataException).
    await eb.applyRemote([
      changed(badId, 'x' * 201),
      changed(goodId, 'Castello di Himeji'),
    ]);

    expect((await item(b, goodId))!.title, 'Castello di Himeji');
    expect((await item(b, badId))!.title, 'Tempio');
    expect(eb.unreadableRows, 1);
  });

  // ---------------------------------------------------------------- viaggi tolti

  test('viaggio con remoteRemovedAt: nessuna riga inviata', () async {
    final tripId = await sharedWithBoth();
    await addItem(a, tripId, 'Tempio');
    await (a.update(a.trips)..where((t) => t.id.equals(tripId))).write(
      TripsCompanion(remoteRemovedAt: Value(DateTime.now().toUtc())),
    );

    final result = await ea.pushPending();

    expect(result.sent, 0);
    expect(cloud.writes, isEmpty);
    expect(await ea.pendingRows(), 0);
  });

  test(
    'viaggio di un altro account o non condiviso: nessuna riga inviata',
    () async {
      final tripId = await sharedTripOnA();
      final other = SyncEngine(a, cloud, accountUid: 'uid-altro');
      final result = await other.pushPending();
      await other.stop();

      expect(result.sent, 0);
      expect(cloud.writes, isEmpty);

      await TripRepository(a).createTrip(
        title: 'Solo mio',
        destination: 'Roma',
        startDate: DateTime(2027, 5, 1),
        endDate: DateTime(2027, 5, 2),
        timeZone: 'Europe/Rome',
        baseCurrency: 'EUR',
      );
      await ea.pushPending();
      expect(written().map((r) => r.tripId).toSet(), {tripId});
    },
  );

  test("l'organizzatore elimina: parte solo la riga del viaggio e gli altri "
      'lo tolgono', () async {
    final tripId = await sharedWithBoth();
    await addItem(a, tripId, 'Tempio');
    final remover = _RecordingRemover(b);
    final engineB = SyncEngine(b, cloud, accountUid: ub, remover: remover);
    await addItem(b, tripId, 'Non inviata di Bruno');

    await TripRepository(a).deleteTrip(tripId);
    final result = await ea.pushPending();

    expect(result.sent, 1);
    final row = cloud.writes.single.single;
    expect(row.collection, SyncCollection.trips);
    expect(row.data['deletedAt'], isNotNull);
    cloud.writes.clear();
    expect(await ea.pushPending(), isA<PushResult>());
    expect(cloud.writes, isEmpty, reason: 'eliminato: non riparte');
    // L'eco del viaggio eliminato non tocca il telefono di Anna.
    await pull(ea, tripId);
    expect((await trip(a, tripId))!.remoteRemovedAt, isNull);

    await pull(engineB, tripId);
    expect(remover.removed, [tripId]);
    final onB = (await trip(b, tripId))!;
    expect(onB.remoteRemovedAt, isNotNull);
    expect(onB.deletedAt, isNotNull);
    expect(await engineB.pushPending(), isA<PushResult>());
    expect(cloud.writes, isEmpty, reason: 'nessuna riga rimandata');
    await engineB.stop();
  });

  test('tolto dal viaggio con modifiche non inviate: niente torna al cloud, '
      'il viaggio sparisce', () async {
    final tripId = await sharedWithBoth();
    cloud.online = false;
    final pending = await addItem(b, tripId, 'Non inviata');
    await eb.pushPending();
    cloud.online = true;

    await cloud.deleteMember(tripId, ub); // l'organizzatore toglie Bruno
    cloud.writes.clear();
    await pull(eb, tripId);
    final result = await eb.pushPending();

    expect(result.sent, 0);
    expect(cloud.writes, isEmpty);
    expect(writtenIds(), isNot(contains(pending)));
    final onB = (await trip(b, tripId))!;
    expect(onB.remoteRemovedAt, isNotNull);
    expect(onB.deletedAt, isNotNull);
    expect(await TripRepository(b).watchTrip(tripId).first, isNull);
  });

  group('tolto con le letture negate (come le regole del cloud)', () {
    setUp(() => cloud.denyNonMembers = true);

    Future<Trip> removedOn(AppDatabase db, String tripId) => db
        .select(db.trips)
        .watch()
        .map((trips) => trips.where((t) => t.id == tripId).single)
        .firstWhere((t) => t.deletedAt != null);

    test('membro tolto: il viaggio sparisce e nessuna riga parte', () async {
      final tripId = await sharedWithBoth();
      final pending = await addItem(b, tripId, 'Non inviata');
      await cloud.deleteMember(tripId, ub); // l'organizzatore toglie Bruno
      cloud.writes.clear();
      final engine = SyncEngine(
        b,
        cloud.asUser(ub),
        accountUid: ub,
        debounce: Duration.zero,
      );

      engine.start();
      final removed = await removedOn(b, tripId);
      await pumpEventQueue(times: 200);
      await engine.stop();

      expect(removed.remoteRemovedAt, isNotNull);
      expect(cloud.writes, isEmpty);
      expect(writtenIds(), isNot(contains(pending)));
      expect(await TripRepository(b).watchTrip(tripId).first, isNull);
    });

    test('una lettura negata da sola non toglie il viaggio', () async {
      final tripId = await sharedWithBoth();
      // watchTrip negato (chi legge non è membro), ma il viaggio è ancora
      // tra quelli dell'account.
      final engine = SyncEngine(
        b,
        cloud.asUser('uid-estraneo'),
        accountUid: ub,
        debounce: Duration.zero,
      );

      engine.start();
      await pumpEventQueue(times: 200);
      await engine.stop();

      final onB = (await trip(b, tripId))!;
      expect(onB.deletedAt, isNull);
      expect(onB.remoteRemovedAt, isNull);
    });

    test('un viaggio che si sta condividendo non si toglie', () async {
      final tripId = await sharedTripOnA(); // membro non ancora confermato
      cloud.online = false;
      final engine = SyncEngine(
        a,
        cloud.asUser(ua),
        accountUid: ua,
        debounce: Duration.zero,
      );

      engine.start(); // watchMyTripIds(ua) dà un elenco vuoto
      await pumpEventQueue(times: 200);
      await engine.stop();

      final onA = (await trip(a, tripId))!;
      expect(onA.deletedAt, isNull);
      expect(onA.remoteRemovedAt, isNull);
    });

    test('un elenco senza membri non toglie il viaggio', () async {
      final tripId = await sharedWithBoth();
      final rows = await cloud.watchTrip(tripId).first;

      await eb.applyRemote([
        for (final r in rows)
          if (r.collection != SyncCollection.members) r,
      ]);

      final onB = (await trip(b, tripId))!;
      expect(onB.deletedAt, isNull);
      expect(onB.remoteRemovedAt, isNull);
      // Né toglie gli altri membri (Task 8).
      final anna = await (b.select(
        b.members,
      )..where((m) => m.tripId.equals(tripId) & m.id.equals(ua))).getSingle();
      expect(anna.deletedAt, isNull);
    });

    test('un elenco vecchio arrivato durante la prima condivisione non '
        'toglie il viaggio', () async {
      final tripId = await sharedTripOnA(); // membro non ancora confermato
      final store = _Controlled(cloud.asUser(ua));
      // L'elenco (vuoto: il viaggio non c'è ancora) arriva mentre l'invio
      // tiene la coda, prima della scrittura; si elabora dopo la conferma.
      store.beforeWrite = () async {
        store.lists.add([]);
        await pumpEventQueue();
      };
      final engine = SyncEngine(
        a,
        store,
        accountUid: ua,
        debounce: Duration.zero,
      );

      engine.start(); // watchTrip negato: il viaggio non esiste ancora
      await cloud.watchTrip(tripId).firstWhere((rows) => rows.isNotEmpty);
      await pumpEventQueue(times: 200);
      await engine.stop();

      final onA = (await trip(a, tripId))!;
      expect(onA.remoteRemovedAt, isNull);
      expect(onA.deletedAt, isNull);
    });

    group('servono le due conferme', () {
      late _Controlled store;
      late SyncEngine engine;
      late String tripId;

      setUp(() async {
        tripId = await sharedWithBoth();
        store = _Controlled(cloud.asUser(ub));
        engine = SyncEngine(b, store, accountUid: ub, debounce: Duration.zero);
      });

      tearDown(() => engine.stop());

      Future<void> settle() async {
        await pumpEventQueue(times: 200);
        await engine.stop();
      }

      test("solo l'elenco: non si toglie", () async {
        engine.start();
        store.lists.add([]);
        await settle();

        expect((await trip(b, tripId))!.deletedAt, isNull);
      });

      test('solo la lettura negata: non si toglie', () async {
        await cloud.deleteMember(tripId, ub);
        engine.start();
        store.lists.add([tripId]);
        await settle();

        final onB = (await trip(b, tripId))!;
        expect(onB.deletedAt, isNull);
        expect(onB.remoteRemovedAt, isNull);
      });

      test('lettura negata, poi di nuovo permessa: un elenco senza il '
          'viaggio non lo toglie', () async {
        await cloud.deleteMember(tripId, ub);
        engine.start();
        await pumpEventQueue(times: 50); // arriva il rifiuto
        await joinB(tripId); // di nuovo membro: la lettura riparte
        store.lists.add([tripId]); // il cambio dei viaggi riapre l'ascolto
        await (b.update(b.trips)..where((t) => t.id.equals(tripId))).write(
          TripsCompanion(title: const Value('Giappone 2027')),
        );
        await pumpEventQueue(times: 200);
        store.lists.add([]); // elenco vecchio o incompleto
        await settle();

        final onB = (await trip(b, tripId))!;
        expect(onB.deletedAt, isNull);
        expect(onB.remoteRemovedAt, isNull);
      });

      test('elenco e lettura negata: si toglie', () async {
        await cloud.deleteMember(tripId, ub);
        engine.start();
        await pumpEventQueue(times: 50); // arriva il rifiuto
        store.lists.add([]);
        final removed = await removedOn(b, tripId);
        await engine.stop();

        expect(removed.remoteRemovedAt, isNotNull);
      });
    });

    test("ascolto negato alla prima condivisione: dopo l'invio "
        "l'organizzatore riceve le modifiche degli altri", () async {
      final tripId = await sharedTripOnA();
      final engine = SyncEngine(
        a,
        cloud.asUser(ua),
        accountUid: ua,
        debounce: Duration.zero,
      );
      engine.start();
      await cloud.watchTrip(tripId).firstWhere((rows) => rows.isNotEmpty);

      await joinB(tripId);
      final id = await addItem(b, tripId, 'Di Bruno');
      await eb.pushPending();

      await a
          .select(a.itineraryItems)
          .watch()
          .firstWhere((rows) => rows.any((r) => r.id == id))
          .timeout(const Duration(seconds: 5));
      await engine.stop();
    });

    test('un viaggio nuovo con un elenco senza membri non si scrive', () async {
      final tripId = await sharedTripOnA();
      await ea.pushPending();
      final rows = await cloud.watchTrip(tripId).first;

      await eb.applyRemote([
        for (final r in rows)
          if (r.collection != SyncCollection.members) r,
      ]);

      expect(await trip(b, tripId), isNull);
      expect(await b.select(b.checklistCategories).get(), isEmpty);
    });

    test("all'avvio si finisce una rimozione rimasta a metà", () async {
      final tripId = await sharedWithBoth();
      final remover = _RecordingRemover(b);
      // App chiusa dopo il segno e prima della cancellazione.
      await (b.update(b.trips)..where((t) => t.id.equals(tripId))).write(
        TripsCompanion(remoteRemovedAt: Value(DateTime.now().toUtc())),
      );
      final engine = SyncEngine(
        b,
        cloud.asUser(ub),
        accountUid: ub,
        remover: remover,
        debounce: Duration.zero,
      );

      engine.start();
      await removedOn(b, tripId);
      await engine.stop();

      expect(remover.removed, [tripId]);
    });
  });

  // ---------------------------------------------------------------- categorie fisse

  test('categorie fisse create da sole su A e B: una sola coppia', () async {
    final tripId = await sharedTripOnA(); // con le categorie di Anna
    await ea.pushPending();
    // Bruno ha ricevuto solo viaggio e membri, poi crea le categorie offline.
    await cloud.write([
      RemoteRow(
        collection: SyncCollection.members,
        tripId: tripId,
        id: ub,
        data: {
          'id': ub,
          'tripId': tripId,
          'uid': ub,
          'displayName': 'Bruno',
          'role': 'participant',
          'createdAt': at(0),
          'updatedAt': at(0),
          'deletedAt': null,
        },
      ),
    ]);
    final rows = await cloud.watchTrip(tripId).first;
    await eb.applyRemote([
      for (final r in rows)
        if (r.collection != SyncCollection.checklistCategories) r,
    ]);
    await ChecklistRepository(b).ensureFixedCategories(tripId);

    // Il cloud (come le regole) non lascia cambiare createdAt: le categorie
    // di Bruno devono avere lo stesso di quelle di Anna.
    final pushed = await eb.pushPending();
    expect(pushed.rejected, 0);
    await pull(ea, tripId);
    await pull(eb, tripId);

    final remote = (await cloud.watchTrip(tripId).first).where(
      (r) => r.collection == SyncCollection.checklistCategories,
    );
    expect(remote, hasLength(2));
    for (final db in [a, b]) {
      final categories = await (db.select(
        db.checklistCategories,
      )..where((c) => c.tripId.equals(tripId))).get();
      expect(categories, hasLength(2));
      expect(categories.map((c) => c.id).toSet(), {
        fixedCategoryId(tripId, ChecklistCategoryKind.preparation),
        fixedCategoryId(tripId, ChecklistCategoryKind.during),
      });
    }
    final onA = await a.select(a.checklistCategories).get();
    final onB = await b.select(b.checklistCategories).get();
    expect(
      {for (final c in onA) c.id: c.updatedAt},
      {for (final c in onB) c.id: c.updatedAt},
    );
    expect(
      {for (final c in onA) c.id: c.createdAt},
      {for (final c in onB) c.id: c.createdAt},
    );
  });

  test('archiviare un viaggio condiviso non cambia updatedAt e non invia '
      'nulla; modificare il titolo sì', () async {
    final tripId = await sharedWithBoth();
    final before = (await trip(a, tripId))!.updatedAt;

    await TripRepository(a).setArchived(tripId, archived: true);
    await TripRepository(a).setArchived(tripId, archived: false);
    await TripRepository(a).setArchived(tripId, archived: true);

    expect((await trip(a, tripId))!.archivedAt, isNotNull);
    expect((await trip(a, tripId))!.updatedAt, before);
    expect(await ea.pendingRows(), 0);
    expect((await ea.pushPending()).sent, 0);
    expect(cloud.writes, isEmpty);

    // Il titolo cambia senza updatedAt esplicito: ci pensa il trigger.
    await (a.update(a.trips)..where((t) => t.id.equals(tripId))).write(
      const TripsCompanion(title: Value('Giappone 2027')),
    );
    expect((await trip(a, tripId))!.updatedAt.isAfter(before), isTrue);
    expect((await ea.pushPending()).sent, 1);
    final row = cloud.writes.single.single;
    expect(row.collection, SyncCollection.trips);
    expect(row.data['title'], 'Giappone 2027');
    expect(row.data.containsKey('archivedAt'), isFalse);
  });

  // ---------------------------------------------------------------- orari

  test('pending con i microsecondi: inviata una volta, di nuovo se cambia '
      'nello stesso millisecondo', () async {
    final tripId = await sharedWithBoth();
    final id = await addItem(a, tripId, 'Tempio');
    final micro = DateTime.utc(2027, 1, 1, 10, 0, 0, 123, 456);
    await setItem(a, id, title: 'Con µs', updatedAt: micro);

    expect((await ea.pushPending()).sent, 1);
    expect((await item(a, id))!.pushedAt, micro);
    expect((await ea.pushPending()).sent, 0, reason: 'già inviata');

    // Il trigger scrive i millisecondi: stessa ms, ma valore "minore".
    await a.customStatement(
      "UPDATE itinerary_items SET title = 'Dopo', "
      "updated_at = '2027-01-01T10:00:00.123Z' WHERE id = ?",
      [id],
    );
    expect((await item(a, id))!.updatedAt.isBefore(micro), isTrue);
    expect(await ea.pendingRows(), 1);
    expect((await ea.pushPending()).sent, 1);
    expect(cloud.writes.last.single.data['title'], 'Dopo');
  });

  // ------------------------------------------- viaggi che mancano sul telefono

  group('viaggi dell\'account che mancano sul telefono', () {
    late AppDatabase c;
    setUp(() {
      cloud.denyNonMembers = true;
      c = AppDatabase(NativeDatabase.memory());
    });
    tearDown(() => c.close());

    SyncEngine engineOn(AppDatabase db, String uid) => SyncEngine(
      db,
      cloud.asUser(uid),
      accountUid: uid,
      debounce: Duration.zero,
    );

    test("telefono nuovo dell'organizzatore: il viaggio si scarica come "
        "entrando con un codice, e niente riparte", () async {
      final tripId = await sharedWithBoth();
      final itemId = await addItem(a, tripId, 'Tempio');
      await ea.pushPending();
      cloud.writes.clear();

      final engine = engineOn(c, ua)..start();
      await c
          .select(c.itineraryItems)
          .watch()
          .firstWhere((rows) => rows.any((r) => r.id == itemId));
      await pumpEventQueue(times: 200);
      await engine.stop();

      final restored = (await trip(c, tripId))!;
      expect(restored.accountUid, ua);
      expect(restored.sharedAt, isNotNull);
      expect(restored.deletedAt, isNull);
      final members = await c.select(c.members).get();
      expect(members.map((m) => m.id), unorderedEquals([ua, ub]));
      expect(await engine.pendingRows(), 0);
      expect(cloud.writes, isEmpty);
    });

    test('cambio di account A → X → A: il viaggio di A torna', () async {
      final tripId = await sharedWithBoth();
      final itemId = await addItem(a, tripId, 'Tempio');
      await ea.pushPending();
      // Sul telefono accede un altro account: il viaggio di Anna sparisce.
      await AccountSwitch(a).removeTripsOfOtherAccounts('uid-x');
      expect((await trip(a, tripId))!.remoteRemovedAt, isNotNull);
      cloud.writes.clear();

      // Anna rientra: il cloud la conferma membro, il viaggio si riscarica.
      final engine = engineOn(a, ua)..start();
      await a
          .select(a.trips)
          .watch()
          .firstWhere(
            (trips) => trips.any(
              (t) =>
                  t.id == tripId &&
                  t.deletedAt == null &&
                  t.remoteRemovedAt == null,
            ),
          );
      await pumpEventQueue(times: 200);
      await engine.stop();

      final restored = (await trip(a, tripId))!;
      expect(restored.accountUid, ua);
      expect((await item(a, itemId))!.deletedAt, isNull);
      expect(await engine.pendingRows(), 0);
      expect(cloud.writes, isEmpty);
    });

    test('eliminato offline e poi nascosto da un cambio di account: dopo '
        'A → X → A resta eliminato', () async {
      final tripId = await sharedWithBoth();
      cloud.online = false; // l'eliminazione non parte
      await TripRepository(a).deleteTrip(tripId);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await AccountSwitch(a).removeTripsOfOtherAccounts('uid-x');
      cloud.online = true;

      final engine = engineOn(a, ua)..start();
      await pumpEventQueue(times: 200);
      await engine.stop();

      final onA = (await trip(a, tripId))!;
      expect(onA.deletedAt, isNotNull);
      expect(onA.remoteRemovedAt, isNotNull);
    });

    test('un viaggio da cui si è stati tolti (lettura negata) non torna, '
        'anche se un elenco vecchio lo mostra', () async {
      final tripId = await sharedWithBoth();
      await cloud.deleteMember(tripId, ub); // l'organizzatore toglie Bruno
      await (b.update(b.trips)..where((t) => t.id.equals(tripId))).write(
        TripsCompanion(remoteRemovedAt: Value(at(1))),
      );
      await TripRepository(b).deleteTrip(tripId);
      final store = _Controlled(cloud.asUser(ub));

      final engine = SyncEngine(
        b,
        store,
        accountUid: ub,
        debounce: Duration.zero,
      )..start();
      store.lists.add([tripId]);
      await pumpEventQueue(times: 200);
      await engine.stop();

      final onB = (await trip(b, tripId))!;
      expect(onB.deletedAt, isNotNull);
      expect(onB.remoteRemovedAt, isNotNull);
      expect(
        await (b.select(b.members)..where((m) => m.deletedAt.isNull())).get(),
        isEmpty,
      );
    });

    test('un viaggio lasciato in questa sessione non torna, anche con una '
        'lettura arrivata prima della cancellazione', () async {
      final tripId = await sharedWithBoth();
      final store = _Controlled(cloud.asUser(ub));
      final engine = SyncEngine(
        b,
        store,
        accountUid: ub,
        debounce: Duration.zero,
      )..start();
      await pumpEventQueue(times: 200);

      // Bruno esce: il telefono lo toglie, il cloud lo elenca ancora (ma
      // il suo membro è già cancellato solo dopo la lettura).
      engine.beginLeave(tripId);
      await engine.forgetTrip(tripId);
      store.lists.add([tripId]);
      await pumpEventQueue(times: 200);
      await engine.stop();

      final onB = (await trip(b, tripId))!;
      expect(onB.deletedAt, isNotNull);
      expect(onB.remoteRemovedAt, isNotNull);
    });

    test('un viaggio eliminato su questo telefono non torna', () async {
      final tripId = await sharedWithBoth();
      cloud.online = false; // l'eliminazione non è ancora partita
      await TripRepository(a).deleteTrip(tripId);

      final engine = engineOn(a, ua)..start();
      await pumpEventQueue(times: 200);
      await engine.stop();

      expect((await trip(a, tripId))!.deletedAt, isNotNull);
      expect(
        await (a.select(
          a.itineraryItems,
        )..where((i) => i.deletedAt.isNull())).get(),
        isEmpty,
      );
    });

    test('il viaggio di un altro account sul telefono non si tocca', () async {
      final tripId = await sharedWithBoth();
      // Anna accede sul telefono di Bruno, che ha già il viaggio.
      final engine = engineOn(b, ua)..start();
      await pumpEventQueue(times: 200);
      await engine.stop();

      expect((await trip(b, tripId))!.accountUid, ub);
    });

    test('i viaggi di un altro account non si scaricano', () async {
      final tripId = await sharedWithBoth();
      // Un telefono nuovo con l'account di uno estraneo al viaggio.
      final engine = engineOn(c, 'uid-estraneo')..start();
      await pumpEventQueue(times: 200);
      await engine.stop();

      expect(await trip(c, tripId), isNull);
    });
  });

  // ---------------------------------------------------------------- start e stop

  test('start invia le modifiche locali e scrive quelle del cloud; stop '
      'ferma tutto', () async {
    final tripId = await sharedWithBoth();
    final engineA = SyncEngine(
      a,
      cloud,
      accountUid: ua,
      debounce: Duration.zero,
    );
    final engineB = SyncEngine(
      b,
      cloud,
      accountUid: ub,
      debounce: Duration.zero,
    );
    engineA.start();
    engineB.start();

    final id = await addItem(a, tripId, 'Automatica');
    await cloud
        .watchTrip(tripId)
        .firstWhere((rows) => rows.any((r) => r.id == id));
    await b
        .select(b.itineraryItems)
        .watch()
        .firstWhere((rows) => rows.any((r) => r.id == id));

    await engineA.stop();
    await engineB.stop();
    cloud.writes.clear();
    await addItem(a, tripId, 'Dopo lo stop');
    await pumpEventQueue(times: 200);
    expect(cloud.writes, isEmpty);
  });
}
