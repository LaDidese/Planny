import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/sync_engine.dart';
import 'package:tplanner/features/documents/data/documents_table.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/members/data/sharing_service.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

/// Un cloud in cui la creazione di un invito può mancare la rete (dopo che
/// il codice di prima è già stato cancellato).
class _FlakyCreate extends FakeRemoteStore {
  bool failCreate = false;

  @override
  Future<void> createInvite({
    required String code,
    required String tripId,
    required String createdBy,
    required DateTime expiresAt,
  }) async {
    if (failCreate) throw const RemoteUnavailable('senza rete');
    return super.createInvite(
      code: code,
      tripId: tripId,
      createdBy: createdBy,
      expiresAt: expiresAt,
    );
  }
}

const _anna = AppUser(uid: 'ua', email: 'anna@esempio.it', displayName: 'Anna');

void main() {
  late AppDatabase db;
  late _FlakyCreate cloud;
  late SyncEngine engine;
  late SharingService service;
  late String tripId;
  var now = DateTime.utc(2027, 1, 10, 12);

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    now = DateTime.utc(2027, 1, 10, 12);
    db = AppDatabase(NativeDatabase.memory());
    cloud = _FlakyCreate()..rowsNeedTripBefore = true;
    engine = SyncEngine(db, cloud, accountUid: _anna.uid);
    service = SharingService(
      db,
      remote: cloud,
      engine: engine,
      clock: () => now,
    );
    tripId = await TripRepository(db).createTrip(
      title: 'Giappone 2027',
      destination: 'Tokyo',
      startDate: DateTime(2027, 4, 1),
      endDate: DateTime(2027, 4, 15),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );
    await db
        .into(db.documents)
        .insert(
          DocumentsCompanion.insert(
            tripId: tripId,
            title: 'Passaporto',
            kind: DocumentKind.pdf,
            fileName: 'passaporto.pdf',
          ),
        );
  });

  tearDown(() async {
    await engine.stop();
    await db.close();
  });

  Future<List<RemoteRow>> cloudRows() => cloud.watchTrip(tripId).first;

  Future<Trip> trip() =>
      (db.select(db.trips)..where((t) => t.id.equals(tripId))).getSingle();

  Future<List<Member>> members() => db.select(db.members).get();

  Future<void> insertExpense(String note, {DateTime? pushedAt}) => db
      .into(db.expenses)
      .insert(
        ExpensesCompanion.insert(
          tripId: tripId,
          amountMinor: 100,
          currency: 'JPY',
          baseAmountMinor: 100,
          fxRateToBase: 1,
          fxRateDate: DateTime.utc(2027, 4, 1),
          fxSource: FxSource.identity,
          category: ExpenseCategory.food,
          date: DateTime.utc(2027, 4, 1),
          note: Value(note),
          pushedAt: Value(pushedAt),
        ),
      );

  test('share: documenti e spese di prima prendono l\'organizzatore', () async {
    await insertExpense('Cena');

    await service.share(tripId, _anna);

    expect((await db.select(db.documents).getSingle()).addedBy, 'ua');
    expect((await db.select(db.expenses).getSingle()).addedBy, 'ua');
  });

  test('share ripetuto: non tocca addedBy', () async {
    await service.share(tripId, _anna);
    // Come una riga arrivata nel cloud senza che `pushedAt` sia stato
    // segnato: cambiarne l'autore la farebbe rifiutare.
    await insertExpense('Taxi');

    await service.share(tripId, _anna);

    expect((await db.select(db.expenses).getSingle()).addedBy, isNull);
  });

  test('share: le righe già inviate restano senza autore', () async {
    await insertExpense('Pranzo', pushedAt: DateTime.utc(2027, 1, 1));
    await db
        .update(db.documents)
        .write(DocumentsCompanion(pushedAt: Value(DateTime.utc(2027, 1, 1))));

    await service.share(tripId, _anna);

    expect((await db.select(db.documents).getSingle()).addedBy, isNull);
    expect((await db.select(db.expenses).getSingle()).addedBy, isNull);
  });

  test(
    'share: viaggio, organizzatore e righe nel cloud; invito di 7 giorni',
    () async {
      await service.share(tripId, _anna);

      final local = await trip();
      expect(local.sharedAt, isNotNull);
      expect(local.accountUid, 'ua');
      final member = (await members()).single;
      expect(member.id, 'ua');
      expect(member.uid, 'ua');
      expect(member.tripId, tripId);
      expect(member.displayName, 'Anna');
      expect(member.role, MemberRole.organizer);

      final rows = await cloudRows();
      final collections = rows.map((r) => r.collection).toList();
      expect(collections, contains(SyncCollection.trips));
      expect(collections, contains(SyncCollection.members));
      expect(
        collections.where((c) => c == SyncCollection.checklistCategories),
        hasLength(2),
      );
      // Il documento personale non arriva mai al cloud.
      expect(collections, isNot(contains(SyncCollection.documents)));
      expect(
        cloud.writes.expand((w) => w).map((r) => r.collection),
        isNot(contains(SyncCollection.documents)),
      );

      final invite = await service.watchInvite(tripId).first;
      expect(invite!.code, hasLength(8));
      expect(invite.expiresAt, now.add(const Duration(days: 7)));
      final remote = await cloud.readInvite(invite.code);
      expect(remote!.tripId, tripId);
      expect(remote.createdBy, 'ua');
      expect(remote.expiresAt, invite.expiresAt);
    },
  );

  test('newInvite toglie il codice di prima', () async {
    await service.share(tripId, _anna);
    final old = (await service.watchInvite(tripId).first)!.code;

    now = now.add(const Duration(days: 1));
    final code = await service.newInvite(tripId, _anna);

    expect(code, isNot(old));
    expect(await cloud.readInvite(old), isNull);
    expect(await cloud.readInvite(code), isNotNull);
    final invite = (await service.watchInvite(tripId).first)!;
    expect(invite.code, code);
    expect(invite.expiresAt, now.add(const Duration(days: 7)));
  });

  test('senza rete: RemoteUnavailable, poi si riprova e va', () async {
    cloud.online = false;

    await expectLater(
      service.share(tripId, _anna),
      throwsA(isA<RemoteUnavailable>()),
    );
    expect(await service.watchInvite(tripId).first, isNull);
    // Lo stato locale resta: il sincronizzatore lo invierà.
    expect((await trip()).sharedAt, isNotNull);

    cloud.online = true;
    await service.share(tripId, _anna);

    expect(await members(), hasLength(1));
    final code = (await service.watchInvite(tripId).first)!.code;
    expect(await cloud.readInvite(code), isNotNull);
  });

  test('dopo una condivisione a metà basta newInvite', () async {
    cloud.online = false;
    await expectLater(
      service.share(tripId, _anna),
      throwsA(isA<RemoteUnavailable>()),
    );
    cloud.online = true;

    final code = await service.newInvite(tripId, _anna);

    expect(await cloud.readInvite(code), isNotNull);
    expect((await cloudRows()).map((r) => r.id), contains(tripId));
  });

  test('viaggio respinto dal cloud: RemoteRejected e nessun invito', () async {
    cloud.rejectIds = {tripId};

    await expectLater(
      service.share(tripId, _anna),
      throwsA(isA<RemoteRejected>()),
    );

    expect(await service.watchInvite(tripId).first, isNull);
  });

  test('viaggio respinto, poi di nuovo "Condividi": si riprova subito, '
      'nella stessa sessione', () async {
    cloud.rejectIds = {tripId};
    await expectLater(
      service.share(tripId, _anna),
      throwsA(isA<RemoteRejected>()),
    );

    cloud.rejectIds = {};
    await service.share(tripId, _anna);

    expect((await trip()).pushedAt, isNotNull);
    final code = (await service.watchInvite(tripId).first)!.code;
    expect(await cloud.readInvite(code), isNotNull);
    expect((await cloudRows()).map((r) => r.id), contains(tripId));
  });

  test('senza cloud non si cambia niente', () async {
    final offline = SharingService(db);

    await expectLater(
      offline.share(tripId, _anna),
      throwsA(isA<RemoteUnavailable>()),
    );

    expect((await trip()).sharedAt, isNull);
    expect(await members(), isEmpty);
  });

  test('account diverso da quello del viaggio: NeedsAccount', () async {
    await service.share(tripId, _anna);
    const bruno = AppUser(uid: 'ub', email: 'b@e.it', displayName: 'Bruno');
    final other = SyncEngine(db, cloud, accountUid: 'ub');
    addTearDown(other.stop);

    await expectLater(
      SharingService(db, remote: cloud, engine: other).share(tripId, bruno),
      throwsA(isA<NeedsAccount>()),
    );
  });

  group("il codice sugli altri telefoni dell'organizzatore", () {
    late AppDatabase db2;
    late SyncEngine engine2;
    late SharingService service2;

    setUp(() async {
      await service.share(tripId, _anna);
      // Il secondo telefono di Anna (per esempio l'iPad): il viaggio è
      // arrivato dal cloud, il codice no (`app_settings` è del telefono).
      db2 = AppDatabase(NativeDatabase.memory());
      final remote2 = cloud.asUser(_anna.uid);
      engine2 = SyncEngine(db2, remote2, accountUid: _anna.uid);
      service2 = SharingService(
        db2,
        remote: remote2,
        engine: engine2,
        clock: () => now,
      );
      await engine2.applyJoinedTrip(tripId, await cloudRows());
    });

    tearDown(() async {
      await engine2.stop();
      await db2.close();
    });

    test('aprendo Membri si legge il codice attivo dal cloud', () async {
      final code = (await service.watchInvite(tripId).first)!.code;
      expect(await service2.watchInvite(tripId).first, isNull);

      await service2.refreshInvite(tripId, _anna);

      final invite = (await service2.watchInvite(tripId).first)!;
      expect(invite.code, code);
      expect(invite.expiresAt, now.add(const Duration(days: 7)));
    });

    test(
      '"Nuovo codice" da un altro telefono cancella quello di prima',
      () async {
        final old = (await service.watchInvite(tripId).first)!.code;

        final code = await service2.newInvite(tripId, _anna);

        expect(await cloud.readInvite(old), isNull);
        expect(await cloud.readInvite(code), isNotNull);
        expect((await cloud.readActiveInvite(tripId))!.code, code);
        // Il primo telefono lo vede alla prossima apertura di Membri.
        await service.refreshInvite(tripId, _anna);
        expect((await service.watchInvite(tripId).first)!.code, code);
      },
    );

    test('codice nuovo non creato (senza rete): nessun telefono ricorda come '
        'valido quello cancellato', () async {
      final old = (await service.watchInvite(tripId).first)!.code;
      cloud.failCreate = true;

      await expectLater(
        service.newInvite(tripId, _anna),
        throwsA(isA<RemoteUnavailable>()),
      );
      expect(await cloud.readInvite(old), isNull);
      expect(await cloud.readActiveInvite(tripId), isNull);

      await service.refreshInvite(tripId, _anna);
      await service2.refreshInvite(tripId, _anna);
      expect(await service.watchInvite(tripId).first, isNull);
      expect(await service2.watchInvite(tripId).first, isNull);

      // Con la rete si riprova e va.
      cloud.failCreate = false;
      final code = await service.newInvite(tripId, _anna);
      await service2.refreshInvite(tripId, _anna);
      expect((await service2.watchInvite(tripId).first)!.code, code);
    });

    test('un partecipante non legge il codice', () async {
      await (db2.update(db2.members)..where((m) => m.id.equals('ua'))).write(
        const MembersCompanion(role: Value(MemberRole.participant)),
      );

      await service2.refreshInvite(tripId, _anna);

      expect(await service2.watchInvite(tripId).first, isNull);
    });
  });

  group('removeMember', () {
    RemoteRow bruno(DateTime at) => RemoteRow(
      collection: SyncCollection.members,
      tripId: tripId,
      id: 'ub',
      data: {
        'id': 'ub',
        'tripId': tripId,
        'uid': 'ub',
        'displayName': 'Bruno',
        'role': 'participant',
        'createdAt': at,
        'updatedAt': at,
        'deletedAt': null,
      },
    );

    late List<RemoteRow> before;

    setUp(() async {
      await service.share(tripId, _anna);
      await cloud.write([bruno(DateTime.now().toUtc())]);
      before = await cloudRows();
      await engine.applyRemote(before);
    });

    Future<bool> inCloud() async => (await cloudRows()).any(
      (r) => r.collection == SyncCollection.members && r.id == 'ub',
    );

    Future<List<String>> visible() async => [
      for (final m in await members())
        if (m.deletedAt == null) m.id,
    ];

    test('toglie il membro e non lo rimanda al cloud', () async {
      await service.removeMember(tripId, 'ub');

      expect(await visible(), ['ua']);
      expect(await inCloud(), isFalse);

      await engine.pushPending();
      expect(await inCloud(), isFalse);
      expect(await engine.pendingRows(), 0);
    });

    test('un elenco vecchio arrivato in ritardo non lo rimanda', () async {
      await service.removeMember(tripId, 'ub');

      await engine.applyRemote(before);
      await engine.pushPending();

      expect(await inCloud(), isFalse);
      expect(await visible(), ['ua']);
    });

    test('senza rete resta dov\'è', () async {
      cloud.online = false;

      await expectLater(
        service.removeMember(tripId, 'ub'),
        throwsA(isA<RemoteUnavailable>()),
      );

      expect(await visible(), unorderedEquals(['ua', 'ub']));
    });

    test('l\'organizzatore non si può togliere', () async {
      await expectLater(
        service.removeMember(tripId, 'ua'),
        throwsA(isA<StateError>()),
      );
      expect(await visible(), contains('ua'));
    });
  });
}
