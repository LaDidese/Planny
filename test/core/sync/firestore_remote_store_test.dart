import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/sync/firestore_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';

// FirestoreRemoteStore parla con il plugin nativo: qui si provano solo le
// sue parti pure (conversioni, errori, piano delle scritture).

RemoteRow row(SyncCollection collection, String id, [String tripId = 't1']) =>
    RemoteRow(
      collection: collection,
      tripId: collection == SyncCollection.trips ? id : tripId,
      id: id,
      data: {'id': id, 'updatedAt': DateTime.utc(2027, 1, 1, 10, 0, 0, 1, 1)},
    );

FirebaseException firebase(String code) =>
    FirebaseException(plugin: 'cloud_firestore', code: code);

void main() {
  group('date e Timestamp', () {
    test('andata e ritorno senza perdere i microsecondi', () {
      final date = DateTime.utc(2027, 4, 1, 9, 30, 15, 123, 456);
      final out = toFirestoreData({'updatedAt': date});
      expect(out['updatedAt'], isA<Timestamp>());
      final back = fromFirestoreData(out)['updatedAt']! as DateTime;
      expect(back, date);
      expect(back.isUtc, isTrue);
      expect(back.microsecondsSinceEpoch, date.microsecondsSinceEpoch);
    });

    test('una data locale diventa lo stesso istante in UTC', () {
      final local = DateTime(2027, 4, 1, 9, 30, 0, 0, 7);
      final back =
          fromFirestoreData(toFirestoreData({'d': local}))['d']! as DateTime;
      expect(back.isUtc, isTrue);
      expect(back.microsecondsSinceEpoch, local.microsecondsSinceEpoch);
    });

    test('prima del 1970', () {
      final date = DateTime.utc(1969, 12, 31, 23, 59, 59, 999, 999);
      final back =
          fromFirestoreData(toFirestoreData({'d': date}))['d']! as DateTime;
      expect(back, date);
    });

    test('gli altri valori restano com\'erano, null compreso', () {
      final data = {
        'title': 'Tokyo',
        'amountMinor': 1200,
        'fxRateToBase': 0.0061,
        'done': true,
        'deletedAt': null,
      };
      expect(toFirestoreData(data), data);
      expect(fromFirestoreData(data), data);
      expect(toFirestoreData(data).containsKey('deletedAt'), isTrue);
    });

    test('anche dentro liste e mappe', () {
      final date = DateTime.utc(2027, 1, 1, 0, 0, 0, 0, 5);
      final out = toFirestoreData({
        'list': [date],
        'map': {'at': date},
      });
      final back = fromFirestoreData(out);
      expect((back['list']! as List).single, date);
      expect((back['map']! as Map)['at'], date);
    });
  });

  group('errori', () {
    test('permesso negato → RemoteRejected', () {
      expect(
        remoteErrorFor(firebase('permission-denied')),
        isA<RemoteRejected>(),
      );
      expect(
        remoteErrorFor(firebase('invalid-argument')),
        isA<RemoteRejected>(),
      );
    });

    test('rete → RemoteUnavailable', () {
      for (final code in [
        'unavailable',
        'deadline-exceeded',
        'unauthenticated',
        'resource-exhausted',
        'failed-precondition',
        'unknown',
      ]) {
        expect(
          remoteErrorFor(firebase(code)),
          isA<RemoteUnavailable>(),
          reason: code,
        );
      }
      expect(
        remoteErrorFor(TimeoutException('lento')),
        isA<RemoteUnavailable>(),
      );
      expect(
        remoteErrorFor(PlatformException(code: 'x')),
        isA<RemoteUnavailable>(),
      );
    });

    test('gli errori già tradotti restano', () {
      const rejected = RemoteRejected('r');
      const unavailable = RemoteUnavailable('u');
      expect(remoteErrorFor(rejected), same(rejected));
      expect(remoteErrorFor(unavailable), same(unavailable));
    });
  });

  group('piano delle scritture', () {
    test('percorsi dei documenti', () {
      final plan = planWrite([
        row(SyncCollection.trips, 't1'),
        row(SyncCollection.members, 'uid-a'),
        row(SyncCollection.stops, 's1'),
        row(SyncCollection.itineraryItems, 'i1'),
        row(SyncCollection.checklistCategories, 'c1'),
        row(SyncCollection.checklistItems, 'ci1'),
        row(SyncCollection.expenses, 'e1'),
        row(SyncCollection.documents, 'd1'),
      ]);
      expect(
        [for (final op in plan) op.path],
        [
          'trips/t1',
          'trips/t1/members/uid-a',
          'trips/t1/stops/s1',
          'trips/t1/itineraryItems/i1',
          'trips/t1/checklistCategories/c1',
          'trips/t1/checklistItems/ci1',
          'trips/t1/expenses/e1',
          'trips/t1/documents/d1',
        ],
      );
    });

    test('solo i membri si uniscono (inviteCode resta), il resto si '
        'sostituisce', () {
      final plan = planWrite([
        for (final collection in SyncCollection.values)
          row(collection, 'x-${collection.name}'),
      ]);
      for (final op in plan) {
        expect(op.merge, op.path.contains('/members/'), reason: op.path);
      }
    });

    test('le date partono come Timestamp', () {
      final plan = planWrite([row(SyncCollection.stops, 's1')]);
      final at = plan.single.data['updatedAt']! as Timestamp;
      expect(
        at.microsecondsSinceEpoch,
        DateTime.utc(2027, 1, 1, 10, 0, 0, 1, 1).microsecondsSinceEpoch,
      );
    });

    test('al massimo 500 righe', () {
      final rows = [
        for (var i = 0; i < kMaxRowsPerWrite; i++)
          row(SyncCollection.stops, 's$i'),
      ];
      expect(planWrite(rows), hasLength(500));
      expect(
        () => planWrite([...rows, row(SyncCollection.stops, 'troppo')]),
        throwsArgumentError,
      );
    });
  });

  group('codice attivo (private/invite)', () {
    test("l'invito e il codice attivo del viaggio nella stessa scrittura", () {
      final expiresAt = DateTime.utc(2027, 1, 8, 0, 0, 0, 0, 5);
      final plan = planCreateInvite(
        code: 'ABCD2345',
        tripId: 't1',
        createdBy: 'u1',
        expiresAt: expiresAt,
      );
      expect(
        [for (final op in plan) op.path],
        ['invites/ABCD2345', 'trips/t1/private/invite'],
      );
      expect(
        plan.first.data.keys,
        unorderedEquals(['tripId', 'createdBy', 'expiresAt']),
      );
      expect(plan.last.data.keys, unorderedEquals(['code', 'expiresAt']));
      expect(plan.last.data['code'], 'ABCD2345');
      expect(
        (plan.last.data['expiresAt']! as Timestamp).microsecondsSinceEpoch,
        expiresAt.microsecondsSinceEpoch,
      );
      expect(plan.every((op) => !op.merge), isTrue);
    });

    test('i vecchi inviti e il codice attivo si cancellano insieme', () {
      expect(planRetireInvites(tripId: 't1', codes: ['ABCD2345', 'EFGH2345']), [
        'invites/ABCD2345',
        'invites/EFGH2345',
        'trips/t1/private/invite',
      ]);
    });

    test('si legge; un documento non valido è respinto', () {
      final at = DateTime.utc(2027, 1, 8);
      final invite = activeInviteFromFirestore({
        'code': 'ABCD2345',
        'expiresAt': Timestamp.fromDate(at),
      });
      expect(invite.code, 'ABCD2345');
      expect(invite.expiresAt, at);
      expect(
        () => activeInviteFromFirestore({'code': 3}),
        throwsA(isA<RemoteRejected>()),
      );
    });
  });

  group('documenti letti', () {
    test('una riga con le date tornate DateTime', () {
      final at = DateTime.utc(2027, 1, 1, 0, 0, 0, 0, 9);
      final remote = rowFromFirestore(
        SyncCollection.stops,
        tripId: 't1',
        id: 's1',
        data: {'id': 's1', 'updatedAt': Timestamp.fromDate(at)},
      );
      expect(remote.collection, SyncCollection.stops);
      expect(remote.tripId, 't1');
      expect(remote.id, 's1');
      expect(remote.data['updatedAt'], at);
    });

    test('l\'ID del viaggio di un membro dal percorso', () {
      expect(tripIdOfMemberPath('trips/t1/members/uid-a'), 't1');
      expect(tripIdOfMemberPath('altro/x/members/uid-a'), isNull);
    });
  });
}
