import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/removed_trip_notices.dart';
import 'package:tplanner/core/sync/sync_engine.dart';
import 'package:tplanner/features/itinerary/data/itinerary_items_table.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/members/data/sharing_service.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

const _anna = AppUser(uid: 'ua', email: 'anna@esempio.it', displayName: 'Anna');
const _bruno = AppUser(
  uid: 'ub',
  email: 'bruno@esempio.it',
  displayName: 'Bruno',
);
const _carla = AppUser(
  uid: 'uc',
  email: 'carla@esempio.it',
  displayName: 'Carla',
);

/// Il cloud visto da un utente, ma `deleteMember` risponde solo dopo che
/// l'elenco dei viaggi e il rifiuto della lettura sono già arrivati e il
/// sincronizzatore li ha elaborati: come Firestore, che toglie subito il
/// viaggio dall'elenco (scrittura locale) e nega l'ascolto prima che la
/// cancellazione sia confermata.
class _SlowDelete implements RemoteStore {
  _SlowDelete(this._cloud, String uid) : _view = _cloud.asUser(uid);

  final FakeRemoteStore _cloud;
  final RemoteStore _view;

  @override
  Future<void> deleteMember(String tripId, String uid) async {
    await _cloud.deleteMember(tripId, uid);
    await pumpEventQueue(times: 200);
  }

  @override
  Future<void> write(List<RemoteRow> rows) => _view.write(rows);

  @override
  Stream<List<RemoteRow>> watchTrip(String tripId) => _view.watchTrip(tripId);

  @override
  Stream<List<String>> watchMyTripIds(String uid) => _view.watchMyTripIds(uid);

  @override
  Future<void> createInvite({
    required String code,
    required String tripId,
    required String createdBy,
    required DateTime expiresAt,
  }) => _view.createInvite(
    code: code,
    tripId: tripId,
    createdBy: createdBy,
    expiresAt: expiresAt,
  );

  @override
  Future<void> deleteInvite(String code) => _view.deleteInvite(code);

  @override
  Future<InviteInfo?> readInvite(String code) => _view.readInvite(code);

  @override
  Future<ActiveInvite?> readActiveInvite(String tripId) =>
      _view.readActiveInvite(tripId);

  @override
  Future<void> retireInvites({
    required String tripId,
    required List<String> codes,
  }) => _view.retireInvites(tripId: tripId, codes: codes);
}

/// Uscire dal viaggio, essere tolti, eliminazione da parte
/// dell'organizzatore: tre telefoni (Anna organizzatrice, Bruno e Carla).
void main() {
  late FakeRemoteStore cloud;
  late AppDatabase a;
  late AppDatabase b;
  late AppDatabase c;
  late SyncEngine ea;
  late SyncEngine eb;
  late SyncEngine ec;
  late String tripId;

  Future<void> pull(SyncEngine engine) async =>
      engine.applyRemote(await cloud.watchTrip(tripId).first);

  RemoteRow memberRow(AppUser user) {
    final now = DateTime.now().toUtc();
    return RemoteRow(
      collection: SyncCollection.members,
      tripId: tripId,
      id: user.uid,
      data: {
        'id': user.uid,
        'tripId': tripId,
        'uid': user.uid,
        'displayName': user.displayName,
        'role': 'participant',
        'createdAt': now,
        'updatedAt': now,
        'deletedAt': null,
      },
    );
  }

  Future<Trip?> trip(AppDatabase db) => (db.select(
    db.trips,
  )..where((t) => t.id.equals(tripId))).getSingleOrNull();

  Future<Member?> member(AppDatabase db, String uid) =>
      (db.select(db.members)
            ..where((m) => m.tripId.equals(tripId) & m.id.equals(uid)))
          .getSingleOrNull();

  Future<String> addItem(AppDatabase db, String title) => db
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

  Iterable<String> writtenIds() =>
      cloud.writes.expand((w) => w).map((r) => r.id);

  SharingService serviceOf(AppDatabase db, SyncEngine engine) =>
      SharingService(db, remote: cloud, engine: engine);

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    cloud = FakeRemoteStore();
    a = AppDatabase(NativeDatabase.memory());
    b = AppDatabase(NativeDatabase.memory());
    c = AppDatabase(NativeDatabase.memory());
    ea = SyncEngine(a, cloud, accountUid: _anna.uid);
    eb = SyncEngine(b, cloud, accountUid: _bruno.uid);
    ec = SyncEngine(c, cloud, accountUid: _carla.uid);

    // Anna condivide il viaggio, Bruno e Carla entrano.
    tripId = await TripRepository(a).createTrip(
      title: 'Giappone 2027',
      destination: 'Tokyo',
      startDate: DateTime(2027, 4, 1),
      endDate: DateTime(2027, 4, 15),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );
    await (a.update(a.trips)..where((t) => t.id.equals(tripId))).write(
      TripsCompanion(
        sharedAt: Value(DateTime.now().toUtc()),
        accountUid: Value(_anna.uid),
      ),
    );
    await a
        .into(a.members)
        .insert(
          MembersCompanion.insert(
            id: Value(_anna.uid),
            tripId: tripId,
            uid: _anna.uid,
            displayName: 'Anna',
            role: MemberRole.organizer,
          ),
        );
    await ea.pushPending();
    for (final (user, engine) in [(_bruno, eb), (_carla, ec)]) {
      await cloud.write([memberRow(user)]);
      await engine.applyJoinedTrip(tripId, await cloud.watchTrip(tripId).first);
    }
    await pull(ea);
    await pull(eb);
    cloud.writes.clear();
  });

  tearDown(() async {
    for (final engine in [ea, eb, ec]) {
      await engine.stop();
    }
    for (final db in [a, b, c]) {
      await db.close();
    }
  });

  group('uscire', () {
    test('toglie il viaggio dal telefono e non invia righe', () async {
      // Una modifica non ancora inviata quando Bruno esce.
      final pending = await addItem(b, 'Non inviata');

      await serviceOf(b, eb).leave(tripId, _bruno);

      expect(
        (await cloud.watchTrip(tripId).first).where(
          (r) => r.collection == SyncCollection.members && r.id == _bruno.uid,
        ),
        isEmpty,
        reason: 'il suo membro è tolto dal cloud',
      );
      final onB = (await trip(b))!;
      expect(onB.remoteRemovedAt, isNotNull);
      expect(onB.deletedAt, isNotNull);
      expect(await TripRepository(b).watchTrip(tripId).first, isNull);

      expect(await eb.pushPending(), isA<PushResult>());
      expect(cloud.writes, isEmpty, reason: 'nessuna riga dopo l\'uscita');
      expect(writtenIds(), isNot(contains(pending)));
      // Chi esce da sé non riceve "Non fai più parte di…".
      expect(await watchRemovedTripNotices(b).first, isEmpty);
    });

    test('elenco e rifiuto della lettura prima della risposta di '
        'deleteMember: nessun avviso per chi esce da sé', () async {
      cloud.denyNonMembers = true;
      final remote = _SlowDelete(cloud, _bruno.uid);
      final engine = SyncEngine(
        b,
        remote,
        accountUid: _bruno.uid,
        debounce: Duration.zero,
      )..start();
      await pumpEventQueue(times: 50);

      await SharingService(
        b,
        remote: remote,
        engine: engine,
      ).leave(tripId, _bruno);
      await pumpEventQueue(times: 50);
      await engine.stop();

      expect((await trip(b))!.deletedAt, isNotNull);
      expect(await watchRemovedTripNotices(b).first, isEmpty);
    });

    test('uscita fallita (senza rete): un rifiuto che arriva dopo dà di '
        'nuovo l\'avviso', () async {
      cloud.online = false;
      await expectLater(
        serviceOf(b, eb).leave(tripId, _bruno),
        throwsA(isA<RemoteUnavailable>()),
      );
      cloud.online = true;
      // Poi l'organizzatore lo toglie davvero.
      await serviceOf(a, ea).removeMember(tripId, _bruno.uid);

      await pull(eb);

      expect(await watchRemovedTripNotices(b).first, hasLength(1));
    });

    test('senza rete: errore e niente cambia sul telefono', () async {
      cloud.online = false;

      await expectLater(
        serviceOf(b, eb).leave(tripId, _bruno),
        throwsA(isA<RemoteUnavailable>()),
      );

      final onB = (await trip(b))!;
      expect(onB.remoteRemovedAt, isNull);
      expect(onB.deletedAt, isNull);
    });

    test("l'organizzatore non esce", () async {
      await expectLater(
        serviceOf(a, ea).leave(tripId, _anna),
        throwsA(isA<StateError>()),
      );
      expect((await trip(a))!.deletedAt, isNull);
      expect(
        (await cloud.watchTrip(tripId).first).where(
          (r) => r.collection == SyncCollection.members && r.id == _anna.uid,
        ),
        hasLength(1),
      );
    });

    test('con un altro account: niente cambia', () async {
      // Il sincronizzatore è di Bruno, chi esce è Carla (account cambiato
      // nel frattempo): come per gli inviti, "cloud non disponibile".
      await expectLater(
        serviceOf(b, eb).leave(tripId, _carla),
        throwsA(isA<RemoteUnavailable>()),
      );
      // Sincronizzatore di Carla, viaggio dell'account di Bruno.
      final ecOnB = SyncEngine(b, cloud, accountUid: _carla.uid);
      await expectLater(
        serviceOf(b, ecOnB).leave(tripId, _carla),
        throwsA(isA<NeedsAccount>()),
      );
      await ecOnB.stop();
      expect((await trip(b))!.deletedAt, isNull);
    });

    test('già tolto nel cloud (uscita negata): sparisce lo stesso', () async {
      await cloud.deleteMember(tripId, _bruno.uid);
      // Le regole negano di cancellare un proprio membro che non c'è più.
      cloud.rejectIds = {_bruno.uid};

      await serviceOf(b, eb).leave(tripId, _bruno);

      expect((await trip(b))!.deletedAt, isNotNull);
    });
  });

  group('tolto dall\'organizzatore', () {
    test('il viaggio sparisce e il messaggio c\'è una volta', () async {
      await serviceOf(a, ea).removeMember(tripId, _bruno.uid);

      await pull(eb);

      final onB = (await trip(b))!;
      expect(onB.remoteRemovedAt, isNotNull);
      expect(onB.deletedAt, isNotNull);
      final notices = await watchRemovedTripNotices(b).first;
      expect(notices.map((n) => (n.tripId, n.title)), [
        (tripId, 'Giappone 2027'),
      ]);

      // Mostrato: non torna più (sopravvive alla cancellazione del viaggio
      // perché sta in app_settings, non nel viaggio).
      await clearRemovedTripNotice(b, tripId);
      expect(await watchRemovedTripNotices(b).first, isEmpty);
      await pull(eb);
      expect(await watchRemovedTripNotices(b).first, isEmpty);
    });

    test('rientrando con un codice prima di aprire l\'elenco, l\'avviso '
        'sparisce', () async {
      await serviceOf(a, ea).removeMember(tripId, _bruno.uid);
      await pull(eb);
      expect(await watchRemovedTripNotices(b).first, hasLength(1));

      await cloud.write([memberRow(_bruno)]);
      await eb.applyJoinedTrip(tripId, await cloud.watchTrip(tripId).first);

      expect(await watchRemovedTripNotices(b).first, isEmpty);
      expect((await trip(b))!.deletedAt, isNull);
    });

    test('sugli altri telefoni la sua riga in members sparisce', () async {
      await serviceOf(a, ea).removeMember(tripId, _bruno.uid);
      cloud.writes.clear();

      await pull(ec);

      final onC = (await member(c, _bruno.uid))!;
      expect(onC.deletedAt, isNotNull);
      expect(onC.pushedAt, onC.updatedAt, reason: 'non si rimanda');
      expect((await member(c, _anna.uid))!.deletedAt, isNull);
      expect((await member(c, _carla.uid))!.deletedAt, isNull);
      await ec.pushPending();
      expect(cloud.writes, isEmpty);
    });

    test('anche chi esce da sé sparisce dagli altri telefoni', () async {
      await serviceOf(b, eb).leave(tripId, _bruno);

      await pull(ea);
      await pull(ec);

      expect((await member(a, _bruno.uid))!.deletedAt, isNotNull);
      expect((await member(c, _bruno.uid))!.deletedAt, isNotNull);
    });

    test(
      "l'organizzatore toglie chi è già uscito: la riga sparisce anche qui",
      () async {
        // Bruno è uscito, ma il telefono di Anna non l'ha ancora saputo.
        await cloud.deleteMember(tripId, _bruno.uid);

        await serviceOf(a, ea).removeMember(tripId, _bruno.uid);

        expect((await member(a, _bruno.uid))!.deletedAt, isNotNull);
      },
    );
  });

  test("eliminato dall'organizzatore: tolto per gli altri, con il "
      'messaggio', () async {
    await TripRepository(a).deleteTrip(tripId);
    await ea.pushPending();

    await pull(eb);
    await pull(ec);

    for (final db in [b, c]) {
      final local = (await trip(db))!;
      expect(local.remoteRemovedAt, isNotNull);
      expect(local.deletedAt, isNotNull);
      expect((await watchRemovedTripNotices(db).first).map((n) => n.title), [
        'Giappone 2027',
      ]);
    }
    // Sul telefono dell'organizzatore nessun messaggio.
    await pull(ea);
    expect(await watchRemovedTripNotices(a).first, isEmpty);
  });
}
