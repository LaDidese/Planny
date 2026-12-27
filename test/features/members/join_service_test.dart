import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/sync_engine.dart';
import 'package:tplanner/features/itinerary/data/itinerary_items_table.dart';
import 'package:tplanner/features/itinerary/data/itinerary_repository.dart';
import 'package:tplanner/features/members/data/join_service.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/members/data/sharing_service.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

const _anna = AppUser(uid: 'ua', email: 'anna@e.it', displayName: 'Anna');
const _bruno = AppUser(uid: 'ub', email: 'bruno@e.it', displayName: 'Bruno');

/// Cloud che non consegna mai il viaggio (rete caduta a metà): il resto
/// passa al cloud finto.
class _FailingDownload extends FakeRemoteStore {
  bool failDownload = false;
  bool silentDownload = false;

  @override
  Stream<List<RemoteRow>> watchTrip(String tripId) {
    if (silentDownload) return Stream.multi((_) {});
    if (failDownload) {
      return Stream.error(const RemoteUnavailable('caduta la rete'));
    }
    return super.watchTrip(tripId);
  }
}

void main() {
  late _FailingDownload cloud;
  late AppDatabase annaDb;
  late AppDatabase db;
  late SyncEngine annaEngine;
  late SyncEngine engine;
  late SharingService annaSharing;
  late JoinService service;
  late String tripId;
  late String code;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    cloud = _FailingDownload();
    annaDb = AppDatabase(NativeDatabase.memory());
    db = AppDatabase(NativeDatabase.memory());
    annaEngine = SyncEngine(annaDb, cloud, accountUid: 'ua');
    engine = SyncEngine(db, cloud, accountUid: 'ub');
    annaSharing = SharingService(annaDb, remote: cloud, engine: annaEngine);
    service = JoinService(db, remote: cloud, engine: engine);
    tripId = await TripRepository(annaDb).createTrip(
      title: 'Giappone 2027',
      destination: 'Tokyo',
      startDate: DateTime(2027, 4, 1),
      endDate: DateTime(2027, 4, 15),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );
    await ItineraryRepository(annaDb).createItem(
      tripId: tripId,
      date: DateTime(2027, 4, 2),
      kind: ItemKind.activity,
      title: 'Tempio',
    );
    await annaSharing.share(tripId, _anna);
    code = (await annaSharing.watchInvite(tripId).first)!.code;
    cloud.writes.clear();
  });

  tearDown(() async {
    await engine.stop();
    await annaEngine.stop();
    await db.close();
    await annaDb.close();
  });

  Future<List<RemoteRow>> cloudRows() => cloud.watchTrip(tripId).first;

  Future<Trip?> localTrip() => (db.select(
    db.trips,
  )..where((t) => t.id.equals(tripId))).getSingleOrNull();

  Future<List<String>> items() async => [
    for (final item in await db.select(db.itineraryItems).get())
      if (item.deletedAt == null) item.title,
  ];

  /// Anna toglie Bruno e il telefono di Bruno se ne accorge.
  Future<void> removeBruno() async {
    await cloud.deleteMember(tripId, 'ub');
    await engine.applyRemote(await cloudRows());
    expect((await localTrip())!.remoteRemovedAt, isNotNull);
    expect(await items(), isEmpty);
  }

  test('entra: scrive il membro con il codice e scarica il viaggio', () async {
    expect(await service.join(code, _bruno), tripId);

    final written = cloud.writes.single.single;
    expect(written.collection, SyncCollection.members);
    expect(written.id, 'ub');
    expect(written.data['inviteCode'], code);
    expect(written.data['role'], 'participant');
    expect(written.data['displayName'], 'Bruno');
    expect(written.data['uid'], 'ub');

    final trip = (await localTrip())!;
    expect(trip.title, 'Giappone 2027');
    expect(trip.sharedAt, isNotNull);
    expect(trip.accountUid, 'ub');
    expect(await items(), ['Tempio']);
    final members = await db.select(db.members).get();
    expect(
      {for (final m in members) m.uid: m.role},
      {'ua': MemberRole.organizer, 'ub': MemberRole.participant},
    );
    // Niente da rimandare: tutto è arrivato dal cloud.
    expect(await engine.pendingRows(), 0);
  });

  test('il codice si scrive anche minuscolo, con spazi e trattini', () async {
    final typed =
        ' ${code.substring(0, 4).toLowerCase()} - ${code.substring(4)} ';
    expect(await service.join(typed, _bruno), tripId);
  });

  test('codice di forma sbagliata: rifiutato senza usare la rete', () async {
    cloud.online = false;
    for (final wrong in ['', 'ABC', 'ABCDEFG0', 'ABCDEFGHJ', 'OOOOOOOO']) {
      await expectLater(
        service.join(wrong, _bruno),
        throwsA(isA<InviteInvalid>()),
        reason: wrong,
      );
    }
  });

  test('codice inesistente', () async {
    await expectLater(
      service.join('ZZZZZZZZ', _bruno),
      throwsA(isA<InviteInvalid>()),
    );
    expect(cloud.writes, isEmpty);
  });

  test('codice scaduto, anche al secondo esatto', () async {
    final expiresAt = (await cloud.readInvite(code))!.expiresAt;
    for (final now in [expiresAt, expiresAt.add(const Duration(days: 1))]) {
      final late = JoinService(
        db,
        remote: cloud,
        engine: engine,
        clock: () => now,
      );
      await expectLater(late.join(code, _bruno), throwsA(isA<InviteInvalid>()));
    }
    expect(cloud.writes, isEmpty);
    expect(await localTrip(), isNull);
  });

  test('già membro: non scrive niente', () async {
    await service.join(code, _bruno);
    cloud.writes.clear();

    await expectLater(
      service.join(code, _bruno),
      throwsA(isA<AlreadyMember>()),
    );
    expect(cloud.writes, isEmpty);
  });

  test('senza rete', () async {
    cloud.online = false;
    await expectLater(
      service.join(code, _bruno),
      throwsA(isA<RemoteUnavailable>()),
    );
    expect(await localTrip(), isNull);
  });

  test(
    'senza cloud: serve la rete; account cambiato: serve l\'account',
    () async {
      await expectLater(
        JoinService(db).join(code, _bruno),
        throwsA(isA<RemoteUnavailable>()),
      );
      await expectLater(
        service.join(code, _anna),
        throwsA(isA<NeedsAccount>()),
      );
    },
  );

  test('download fallito: riprovando con lo stesso codice entra', () async {
    cloud.failDownload = true;
    await expectLater(
      service.join(code, _bruno),
      throwsA(isA<RemoteUnavailable>()),
    );
    expect(await localTrip(), isNull);

    cloud.failDownload = false;
    // Con le regole vere la seconda scrittura del proprio membro è
    // respinta (createdAt cambia): si scarica lo stesso, perché si è già
    // membri nel cloud.
    cloud.rejectIds = {'ub'};
    expect(await service.join(code, _bruno), tripId);
    expect(await items(), ['Tempio']);
  });

  test('download che non arriva mai: serve la rete', () async {
    cloud.silentDownload = true;
    final quick = JoinService(
      db,
      remote: cloud,
      engine: engine,
      timeout: const Duration(milliseconds: 20),
    );
    await expectLater(
      quick.join(code, _bruno),
      throwsA(isA<RemoteUnavailable>()),
    );
  });

  test('scrittura respinta e non membro: codice non valido', () async {
    cloud
      ..rejectIds = {'ub'}
      ..denyNonMembers = true;
    final asBruno = JoinService(db, remote: cloud.asUser('ub'), engine: engine);
    await expectLater(
      asBruno.join(code, _bruno),
      throwsA(isA<InviteInvalid>()),
    );
    expect(await localTrip(), isNull);
  });

  test('viaggio eliminato dall\'organizzatore: codice non valido', () async {
    await TripRepository(annaDb).deleteTrip(tripId);
    await annaEngine.pushPending();

    await expectLater(
      service.join(code, _bruno),
      throwsA(isA<InviteInvalid>()),
    );
    expect(await localTrip(), isNull);
  });

  test('tolto, poi rientra: il viaggio torna con le sue righe', () async {
    await service.join(code, _bruno);
    await removeBruno();

    expect(await service.join(code, _bruno), tripId);

    final trip = (await localTrip())!;
    expect(trip.remoteRemovedAt, isNull);
    expect(trip.deletedAt, isNull);
    expect(trip.accountUid, 'ub');
    expect(await items(), ['Tempio']);
    expect(await engine.pendingRows(), 0);
    // Niente di quello cancellato qui deve cancellare qualcosa nel cloud.
    cloud.writes.clear();
    await engine.pushPending();
    expect(cloud.writes, isEmpty);
  });

  test('rientra mentre il sincronizzatore è acceso: non sparisce', () async {
    cloud.denyNonMembers = true;
    final live = SyncEngine(
      db,
      cloud.asUser('ub'),
      accountUid: 'ub',
      debounce: const Duration(milliseconds: 10),
    )..start();
    addTearDown(live.stop);
    final joining = JoinService(db, remote: cloud.asUser('ub'), engine: live);
    Future<void> pause() =>
        Future<void>.delayed(const Duration(milliseconds: 100));

    await joining.join(code, _bruno);
    await pause();
    await cloud.deleteMember(tripId, 'ub');
    await pause();
    expect((await localTrip())!.remoteRemovedAt, isNotNull);

    await joining.join(code, _bruno);
    await pause();

    expect((await localTrip())!.remoteRemovedAt, isNull);
    expect((await localTrip())!.deletedAt, isNull);
    expect(await items(), ['Tempio']);
  });

  test('viaggio di un altro account sul telefono: rifiutato', () async {
    final carla = SyncEngine(annaDb, cloud, accountUid: 'uc');
    addTearDown(carla.stop);
    final before = await annaDb.select(annaDb.trips).getSingle();
    final membersBefore = await annaDb.select(annaDb.members).get();

    await expectLater(
      JoinService(annaDb, remote: cloud, engine: carla).join(
        code,
        const AppUser(uid: 'uc', email: 'c@e.it', displayName: 'Carla'),
      ),
      throwsA(isA<TripOfOtherAccount>()),
    );

    expect(cloud.writes, isEmpty);
    expect(await annaDb.select(annaDb.trips).getSingle(), before);
    expect(await annaDb.select(annaDb.members).get(), membersBefore);
  });

  test('tolto con un account, rientra con un altro: si riscarica', () async {
    await service.join(code, _bruno);
    await removeBruno();
    final carla = SyncEngine(db, cloud, accountUid: 'uc');
    addTearDown(carla.stop);

    await JoinService(db, remote: cloud, engine: carla).join(
      code,
      const AppUser(uid: 'uc', email: 'c@e.it', displayName: 'Carla'),
    );

    final trip = (await localTrip())!;
    expect(trip.accountUid, 'uc');
    expect(trip.remoteRemovedAt, isNull);
    expect(trip.deletedAt, isNull);
    expect(await items(), ['Tempio']);
  });
}
