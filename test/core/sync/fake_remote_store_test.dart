import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';

RemoteRow row(
  String id, {
  SyncCollection collection = SyncCollection.stops,
  String tripId = 't1',
  Map<String, Object?> data = const {},
}) => RemoteRow(
  collection: collection,
  tripId: tripId,
  id: id,
  data: {'id': id, ...data},
);

RemoteRow member(String tripId, String uid) => row(
  uid,
  collection: SyncCollection.members,
  tripId: tripId,
  data: {'uid': uid},
);

void main() {
  late FakeRemoteStore store;

  setUp(() => store = FakeRemoteStore());

  Future<List<String>> ids(String tripId) async => [
    for (final r in await store.watchTrip(tripId).first) r.id,
  ];

  test('i percorsi seguono lo schema di Firestore', () {
    expect(SyncCollection.trips.path('t1'), 'trips');
    expect(SyncCollection.members.path('t1'), 'trips/t1/members');
    expect(SyncCollection.checklistItems.path('t1'), 'trips/t1/checklistItems');
  });

  test('watchTrip emette le righe scritte, solo di quel viaggio', () async {
    final seen = <List<String>>[];
    final sub = store
        .watchTrip('t1')
        .listen((rows) => seen.add([for (final r in rows) r.id]));

    await store.write([row('a'), row('x', tripId: 't2')]);
    await store.write([row('b')]);
    await pumpEventQueue();
    await sub.cancel();

    expect(seen.first, isEmpty);
    expect(seen.last, ['a', 'b']);
    expect(await ids('t2'), ['x']);
  });

  test('la stessa riga si sostituisce, non si raddoppia', () async {
    await store.write([
      row('a', data: {'name': 'uno', 'notes': 'n'}),
    ]);
    await store.write([
      row('a', data: {'name': 'due'}),
    ]);

    final rows = await store.watchTrip('t1').first;
    expect(rows.single.data, {'id': 'a', 'name': 'due'});
  });

  test('un membro si unisce ai campi di prima (inviteCode resta)', () async {
    await store.write([
      row(
        'u1',
        collection: SyncCollection.members,
        data: {'displayName': 'Anna', 'inviteCode': 'ABCDEFGH'},
      ),
    ]);
    await store.write([
      row(
        'u1',
        collection: SyncCollection.members,
        data: {'displayName': 'A.'},
      ),
    ]);

    final rows = await store.watchTrip('t1').first;
    expect(rows.single.data, {
      'id': 'u1',
      'displayName': 'A.',
      'inviteCode': 'ABCDEFGH',
    });
  });

  test('stesso id in raccolte diverse: due righe', () async {
    await store.write([
      row('a'),
      row('a', collection: SyncCollection.expenses),
    ]);

    expect(await ids('t1'), ['a', 'a']);
  });

  test('senza rete non si scrive niente', () async {
    store.online = false;

    await expectLater(
      store.write([row('a')]),
      throwsA(isA<RemoteUnavailable>()),
    );

    expect(await ids('t1'), isEmpty);
    expect(store.writes, hasLength(1));
  });

  test('una riga rifiutata blocca tutta la chiamata', () async {
    store.rejectIds.add('b');

    await expectLater(
      store.write([row('a'), row('b')]),
      throwsA(isA<RemoteRejected>()),
    );

    expect(await ids('t1'), isEmpty);
  });

  test('come le regole: un aggiornamento che cambia createdAt, addedBy o '
      'tripId è respinto, il resto si può cambiare', () async {
    final created = DateTime.utc(2027, 1, 1);
    final original = {
      'tripId': 't1',
      'createdAt': created,
      'addedBy': 'ua',
      'name': 'Kyoto',
    };
    await store.write([row('a', data: original)]);

    for (final change in <Map<String, Object?>>[
      {'createdAt': DateTime.utc(2027, 1, 2)},
      {'addedBy': 'ub'},
      {'addedBy': null},
      {'tripId': 't2'},
    ]) {
      await expectLater(
        store.write([
          row('a', data: {...original, ...change}),
        ]),
        throwsA(isA<RemoteRejected>()),
        reason: '$change',
      );
    }
    // Lo stesso istante anche in un altro fuso: non è un cambiamento.
    await store.write([
      row(
        'a',
        data: {...original, 'createdAt': created.toLocal(), 'name': 'Nara'},
      ),
    ]);
    final stored = (await store.watchTrip('t1').first).single;
    expect(stored.data['name'], 'Nara');
    expect(stored.data['addedBy'], 'ua');
  });

  test('come le regole: una spesa con kind e split non si riscrive senza, '
      'una vecchia sì', () async {
    RemoteRow expense(String id, Map<String, Object?> data) => row(
      id,
      collection: SyncCollection.expenses,
      data: {'tripId': 't1', 'amountMinor': 100, ...data},
    );
    await store.write([
      expense('nuova', {'kind': 'expense', 'split': null}),
      expense('vecchia', {}),
    ]);

    for (final data in <Map<String, Object?>>[
      {},
      {'kind': 'expense'},
      {'split': null},
    ]) {
      await expectLater(
        store.write([expense('nuova', data)]),
        throwsA(isA<RemoteRejected>()),
        reason: '$data',
      );
    }
    await store.write([
      expense('nuova', {'kind': 'settlement', 'split': '{}'}),
      expense('vecchia', {'amountMinor': 200}),
    ]);
  });

  test('come le regole: il viaggio non cambia createdAt', () async {
    final trip = {'createdAt': DateTime.utc(2027, 1, 1), 'title': 'Giappone'};
    await store.write([
      row('t1', collection: SyncCollection.trips, data: trip),
    ]);
    await expectLater(
      store.write([
        row(
          't1',
          collection: SyncCollection.trips,
          data: {...trip, 'createdAt': DateTime.utc(2027, 2, 1)},
        ),
      ]),
      throwsA(isA<RemoteRejected>()),
    );
    await store.write([
      row(
        't1',
        collection: SyncCollection.trips,
        data: {...trip, 'title': 'Corea'},
      ),
    ]);
  });

  test('al massimo 500 righe per chiamata', () async {
    await store.write([for (var i = 0; i < 500; i++) row('$i')]);
    expect(await ids('t1'), hasLength(500));

    await expectLater(
      store.write([for (var i = 0; i < 501; i++) row('n$i')]),
      throwsArgumentError,
    );
    expect(await ids('t1'), hasLength(500));
  });

  test('writes conserva la storia delle chiamate', () async {
    final rows = [row('a')];
    await store.write(rows);
    rows.add(row('b'));
    await store.write([row('c')]);

    expect(
      [
        for (final call in store.writes) [for (final r in call) r.id],
      ],
      [
        ['a'],
        ['c'],
      ],
    );
  });

  test('watchMyTripIds segue le righe members dell’utente', () async {
    final seen = <List<String>>[];
    final sub = store.watchMyTripIds('u1').listen(seen.add);

    await store.write([member('t1', 'u1'), member('t2', 'u2')]);
    await store.write([member('t2', 'u1')]);
    await store.deleteMember('t1', 'u1');
    await pumpEventQueue();
    await sub.cancel();

    expect(seen.first, isEmpty);
    expect(seen, contains(equals(['t1', 't2'])));
    expect(seen.last, ['t2']);
  });

  test('inviti: si creano, si leggono e si cancellano', () async {
    final expiresAt = DateTime.utc(2027, 1, 8);
    await store.createInvite(
      code: 'ABCD2345',
      tripId: 't1',
      createdBy: 'u1',
      expiresAt: expiresAt,
    );

    final invite = await store.readInvite('ABCD2345');
    expect(invite!.tripId, 't1');
    expect(invite.createdBy, 'u1');
    expect(invite.expiresAt, expiresAt);

    await store.deleteInvite('ABCD2345');
    expect(await store.readInvite('ABCD2345'), isNull);
  });

  test("il codice attivo del viaggio si scrive con l'invito e lo legge "
      "solo l'organizzatore", () async {
    await store.write([
      row(
        'o',
        collection: SyncCollection.members,
        data: {'uid': 'o', 'role': 'organizer'},
      ),
      row(
        'p',
        collection: SyncCollection.members,
        data: {'uid': 'p', 'role': 'participant'},
      ),
    ]);
    expect(await store.readActiveInvite('t1'), isNull);
    final expiresAt = DateTime.utc(2027, 1, 8);
    await store
        .asUser('o')
        .createInvite(
          code: 'ABCD2345',
          tripId: 't1',
          createdBy: 'o',
          expiresAt: expiresAt,
        );

    final active = await store.asUser('o').readActiveInvite('t1');
    expect(active!.code, 'ABCD2345');
    expect(active.expiresAt, expiresAt);
    await expectLater(
      store.asUser('p').readActiveInvite('t1'),
      throwsA(isA<RemoteRejected>()),
    );
    await expectLater(
      store
          .asUser('p')
          .createInvite(
            code: 'ZZZZ2345',
            tripId: 't1',
            createdBy: 'p',
            expiresAt: expiresAt,
          ),
      throwsA(isA<RemoteRejected>()),
    );
    expect((await store.readActiveInvite('t1'))!.code, 'ABCD2345');
    expect(await store.readInvite('ZZZZ2345'), isNull);
  });

  test("retireInvites: via gli inviti e il codice attivo, solo "
      "l'organizzatore", () async {
    await store.write([
      row(
        'o',
        collection: SyncCollection.members,
        data: {'uid': 'o', 'role': 'organizer'},
      ),
      row(
        'p',
        collection: SyncCollection.members,
        data: {'uid': 'p', 'role': 'participant'},
      ),
    ]);
    await store.createInvite(
      code: 'ABCD2345',
      tripId: 't1',
      createdBy: 'o',
      expiresAt: DateTime.utc(2027, 1, 8),
    );

    await expectLater(
      store.asUser('p').retireInvites(tripId: 't1', codes: ['ABCD2345']),
      throwsA(isA<RemoteRejected>()),
    );
    // Come le regole: un codice che non c'è fa respingere tutto.
    await expectLater(
      store.retireInvites(tripId: 't1', codes: ['ABCD2345', 'NOPE2345']),
      throwsA(isA<RemoteRejected>()),
    );
    expect(await store.readInvite('ABCD2345'), isNotNull);

    await store.asUser('o').retireInvites(tripId: 't1', codes: ['ABCD2345']);
    expect(await store.readInvite('ABCD2345'), isNull);
    expect(await store.readActiveInvite('t1'), isNull);
  });

  test('senza rete anche inviti e membri falliscono', () async {
    store.online = false;
    final unavailable = throwsA(isA<RemoteUnavailable>());

    await expectLater(
      store.createInvite(
        code: 'ABCD2345',
        tripId: 't1',
        createdBy: 'u1',
        expiresAt: DateTime.utc(2027),
      ),
      unavailable,
    );
    await expectLater(store.readInvite('ABCD2345'), unavailable);
    await expectLater(store.deleteInvite('ABCD2345'), unavailable);
    await expectLater(store.readActiveInvite('t1'), unavailable);
    await expectLater(
      store.retireInvites(tripId: 't1', codes: const []),
      unavailable,
    );
    await expectLater(store.deleteMember('t1', 'u1'), unavailable);
  });

  group('denyNonMembers', () {
    setUp(() => store.denyNonMembers = true);

    test('watchTrip di chi non è membro dà un errore e si chiude', () async {
      await store.write([member('t1', 'u1'), row('a')]);

      await expectLater(
        store.asUser('u2').watchTrip('t1'),
        emitsInOrder([emitsError(isA<RemoteRejected>()), emitsDone]),
      );
      expect(await store.asUser('u1').watchTrip('t1').first, hasLength(2));
    });

    test('il membro tolto riceve un errore; watchMyTripIds lo segue', () async {
      await store.write([member('t1', 'u1'), member('t2', 'u1')]);
      final trip = store.asUser('u1').watchTrip('t1');
      final events = <Object>[];
      final closed = Completer<void>();
      trip.listen(events.add, onError: events.add, onDone: closed.complete);
      await pumpEventQueue();
      final mine = <List<String>>[];
      final sub = store.watchMyTripIds('u1').listen(mine.add);
      await pumpEventQueue();

      await store.deleteMember('t1', 'u1');
      await closed.future;
      await pumpEventQueue();
      await sub.cancel();

      expect(events.first, isA<List<RemoteRow>>());
      expect(events.last, isA<RemoteRejected>());
      expect(mine.first, ['t1', 't2']);
      expect(mine.last, ['t2']);
    });

    test('senza denyNonMembers tutti leggono', () async {
      store.denyNonMembers = false;
      await store.write([member('t1', 'u1')]);
      expect(await store.asUser('u2').watchTrip('t1').first, hasLength(1));
    });
  });
}
