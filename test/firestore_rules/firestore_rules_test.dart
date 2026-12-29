// Test delle regole di Firestore (`firestore.rules`) sull'emulatore.
//
// Si lanciano con `tool/test_rules.sh`; senza `FIRESTORE_EMULATOR_HOST`
// (cioè con un normale `flutter test`) si saltano.
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/sync/firestore_remote_store.dart'
    show kReachabilityProbePath;

import 'rules_client.dart';

const allowed = 200;
const denied = 403;

// Persone.
const organizer = 'uid-organizer';
const participant = 'uid-participant';
const other = 'uid-other-participant';
const stranger = 'uid-stranger';
const joiner = 'uid-joiner';

// Viaggi.
const trip = 'trip-1';
const otherTrip = 'trip-2';
const deletedTrip = 'trip-deleted';

// Codici di invito.
const validCode = 'ABCDEFGH';
const expiredCode = 'EXPIRED2';
const otherTripCode = 'OTHER234';
const deletedTripCode = 'DELETED3';

final now = DateTime.now().toUtc();
final created = now.subtract(const Duration(days: 3));

Map<String, Object?> tripData(String id, {DateTime? deletedAt}) => {
  'id': id,
  'title': 'Giappone 2027',
  'destination': 'Giappone',
  'timeZone': 'Asia/Tokyo',
  'baseCurrency': 'EUR',
  'createdAt': created,
  'updatedAt': now,
  'deletedAt': deletedAt,
};

Map<String, Object?> memberData(
  String tripId,
  String uid,
  String role, {
  String? inviteCode,
}) => {
  'id': uid,
  'tripId': tripId,
  'uid': uid,
  'displayName': 'Nome $uid',
  'role': role,
  'createdAt': now,
  'updatedAt': now,
  'deletedAt': null,
  'inviteCode': ?inviteCode,
};

Map<String, Object?> stopData(String tripId, String id) => {
  'id': id,
  'tripId': tripId,
  'name': 'Kyoto',
  'createdAt': created,
  'updatedAt': now,
  'deletedAt': null,
};

Map<String, Object?> expenseData(String tripId, String id, String? addedBy) => {
  'id': id,
  'tripId': tripId,
  'amountMinor': 1200,
  'currency': 'JPY',
  'addedBy': addedBy,
  'createdAt': now,
  'updatedAt': now,
  'deletedAt': null,
};

Map<String, Object?> documentData(
  String tripId,
  String id, {
  Object? shared = true,
  DateTime? deletedAt,
  String addedBy = participant,
}) => {
  'id': id,
  'tripId': tripId,
  'title': 'Biglietto',
  'kind': 'pdf',
  'shared': ?shared,
  'addedBy': addedBy,
  'createdAt': now,
  'updatedAt': now,
  'deletedAt': deletedAt,
};

Map<String, Object?> inviteData(String tripId, DateTime expiresAt) => {
  'tripId': tripId,
  'createdBy': organizer,
  'expiresAt': expiresAt,
};

/// Il codice attivo del viaggio, solo per l'organizzatore.
const privateInvite = 'trips/$trip/private/invite';

String member(String tripId, String uid) => 'trips/$tripId/members/$uid';
String stop(String tripId, String id) => 'trips/$tripId/stops/$id';

void main() {
  final host = emulatorHost;
  final skip = host == null
      ? 'FIRESTORE_EMULATOR_HOST non impostato: lancia tool/test_rules.sh'
      : null;

  group('Regole di Firestore', skip: skip, () {
    late RulesClient admin;
    final clients = <RulesClient>[];
    RulesClient as(String? uid) {
      final client = RulesClient(uid);
      clients.add(client);
      return client;
    }

    setUp(() async {
      admin = as(null);
      await admin.reset();
      await admin.seed('trips/$trip', tripData(trip));
      await admin.seed(
        member(trip, organizer),
        memberData(trip, organizer, 'organizer'),
      );
      await admin.seed(
        member(trip, participant),
        memberData(trip, participant, 'participant', inviteCode: validCode),
      );
      await admin.seed(
        member(trip, other),
        memberData(trip, other, 'participant', inviteCode: validCode),
      );
      await admin.seed(stop(trip, 'stop-1'), stopData(trip, 'stop-1'));
      await admin.seed(
        'trips/$trip/expenses/expense-1',
        expenseData(trip, 'expense-1', participant),
      );
      await admin.seed(
        'trips/$trip/documents/doc-1',
        documentData(trip, 'doc-1'),
      );

      await admin.seed('trips/$otherTrip', tripData(otherTrip));
      await admin.seed(
        member(otherTrip, stranger),
        memberData(otherTrip, stranger, 'organizer'),
      );

      await admin.seed(
        'trips/$deletedTrip',
        tripData(deletedTrip, deletedAt: now),
      );
      await admin.seed(
        member(deletedTrip, organizer),
        memberData(deletedTrip, organizer, 'organizer'),
      );
      await admin.seed(
        member(deletedTrip, participant),
        memberData(deletedTrip, participant, 'participant'),
      );
      await admin.seed(
        stop(deletedTrip, 'stop-d'),
        stopData(deletedTrip, 'stop-d'),
      );

      final week = now.add(const Duration(days: 7));
      await admin.seed('invites/$validCode', inviteData(trip, week));
      await admin.seed(
        'invites/$expiredCode',
        inviteData(trip, now.subtract(const Duration(minutes: 1))),
      );
      await admin.seed(privateInvite, {'code': validCode, 'expiresAt': week});
      await admin.seed('invites/$otherTripCode', inviteData(otherTrip, week));
      await admin.seed(
        'invites/$deletedTripCode',
        inviteData(deletedTrip, week),
      );
    });

    tearDown(() {
      for (final client in clients) {
        client.close();
      }
      clients.clear();
    });

    group('lettura solo per i membri', () {
      test('il membro legge il viaggio, il non membro no', () async {
        expect(await as(participant).get('trips/$trip'), allowed);
        expect(await as(stranger).get('trips/$trip'), denied);
        expect(await as(null).get('trips/$trip'), denied);
      });

      test('il membro legge una sottoraccolta, il non membro no', () async {
        expect(await as(participant).get(stop(trip, 'stop-1')), allowed);
        expect(await as(participant).list('trips/$trip/stops'), allowed);
        expect(await as(participant).list('trips/$trip/members'), allowed);
        expect(await as(stranger).get(stop(trip, 'stop-1')), denied);
        expect(await as(stranger).list('trips/$trip/stops'), denied);
        expect(await as(stranger).list('trips/$trip/members'), denied);
      });

      test('il membro tolto non legge più', () async {
        expect(await as(organizer).delete(member(trip, other)), allowed);
        expect(await as(other).get('trips/$trip'), denied);
        expect(await as(other).get(stop(trip, 'stop-1')), denied);
      });

      test('i propri viaggi si trovano con la query su members', () async {
        expect(await as(participant).queryMembersByUid(participant), allowed);
        expect(await as(participant).queryMembersByUid(organizer), denied);
      });
    });

    group('righe del viaggio', () {
      test('il membro scrive una tappa, il non membro no', () async {
        final path = stop(trip, 'stop-2');
        expect(
          await as(participant).set(path, stopData(trip, 'stop-2')),
          allowed,
        );
        expect(
          await as(
            participant,
          ).update(stop(trip, 'stop-1'), {'name': 'Osaka', 'updatedAt': now}),
          allowed,
        );
        expect(
          await as(stranger)
              .set(stop(trip, 'stop-3'), stopData(trip, 'stop-3')),
          denied,
        );
        expect(
          await as(stranger).update(stop(trip, 'stop-1'), {'name': 'Nara'}),
          denied,
        );
      });

      test(
        'id e tripId della riga devono essere quelli del percorso',
        () async {
          expect(
            await as(participant)
                .set(stop(trip, 'stop-2'), stopData(otherTrip, 'stop-2')),
            denied,
          );
          expect(
            await as(participant)
                .set(stop(trip, 'stop-2'), stopData(trip, 'x')),
            denied,
          );
        },
      );

      test('tripId, createdAt, id e addedBy non cambiano', () async {
        final client = as(participant);
        expect(
          await client.update(stop(trip, 'stop-1'), {'tripId': otherTrip}),
          denied,
        );
        expect(
          await client.update(stop(trip, 'stop-1'), {'createdAt': now}),
          denied,
        );
        expect(
          await client.update(stop(trip, 'stop-1'), {'id': 'stop-9'}),
          denied,
        );
        expect(
          await client.update('trips/$trip/expenses/expense-1', {
            'addedBy': other,
          }),
          denied,
        );
        expect(
          await client.update('trips/$trip/expenses/expense-1', {
            'amountMinor': 1500,
            'updatedAt': now,
          }),
          allowed,
        );
      });

      test('alla creazione addedBy è chi scrive', () async {
        final client = as(participant);
        expect(
          await client.set(
            'trips/$trip/expenses/expense-2',
            expenseData(trip, 'expense-2', other),
          ),
          denied,
        );
        expect(
          await client.set(
            'trips/$trip/expenses/expense-2',
            expenseData(trip, 'expense-2', participant),
          ),
          allowed,
        );
      });

      test('updatedAt al massimo un giorno avanti', () async {
        final client = as(participant);
        final data = stopData(trip, 'stop-2');
        expect(
          await client.set(stop(trip, 'stop-2'), {
            ...data,
            'updatedAt': now.add(const Duration(days: 2)),
          }),
          denied,
        );
        expect(
          await client.set(stop(trip, 'stop-2'), {
            ...data,
            'updatedAt': now.add(const Duration(hours: 12)),
          }),
          allowed,
        );
        expect(
          await client.update('trips/$trip', {
            'updatedAt': now.add(const Duration(days: 2)),
          }),
          denied,
        );
        expect(
          await client.update(member(trip, participant), {
            'updatedAt': now.add(const Duration(days: 2)),
          }),
          denied,
        );
      });

      test('le righe non si cancellano davvero (solo deletedAt)', () async {
        expect(await as(organizer).delete(stop(trip, 'stop-1')), denied);
        expect(
          await as(
            participant,
          ).update(stop(trip, 'stop-1'), {'deletedAt': now, 'updatedAt': now}),
          allowed,
        );
      });

      test('raccolte non previste negate', () async {
        expect(
          await as(organizer)
              .set('trips/$trip/fxRates/r1', stopData(trip, 'r1')),
          denied,
        );
        expect(await as(organizer).set('altro/x', {'a': 1}), denied);
      });
    });

    group('spese di gruppo', () {
      const path = 'trips/$trip/expenses/expense-2';
      final data = expenseData(trip, 'expense-2', participant);

      test('kind ammesso: expense e settlement sì, altro no', () async {
        final client = as(participant);
        for (final bad in ['regalo', null, 1]) {
          expect(await client.set(path, {...data, 'kind': bad}), denied);
        }
        expect(await client.set(path, {...data, 'kind': 'expense'}), allowed);
        expect(
          await client.update(path, {'kind': 'settlement', 'updatedAt': now}),
          allowed,
        );
        expect(
          await client.update(path, {'kind': 'regalo', 'updatedAt': now}),
          denied,
        );
      });

      test('split: stringa sì, numero no, oltre 10000 caratteri no', () async {
        final client = as(participant);
        expect(await client.set(path, {...data, 'split': 7}), denied);
        expect(await client.set(path, {...data, 'split': 'x' * 10001}), denied);
        expect(
          await client.set(path, {...data, 'split': 'x' * 10000}),
          allowed,
        );
        expect(
          await client.update(path, {'split': null, 'updatedAt': now}),
          allowed,
        );
        expect(
          await client.update(path, {'split': 7, 'updatedAt': now}),
          denied,
        );
        expect(
          await client.update(path, {'split': 'x' * 10001, 'updatedAt': now}),
          denied,
        );
      });

      test('una spesa con kind e split non si riscrive senza '
          '(telefono 0.12)', () async {
        final client = as(participant);
        final full = {...data, 'kind': 'expense', 'split': null};
        expect(await client.set(path, full), allowed);
        expect(await client.set(path, data), denied);
        expect(await client.set(path, {...data, 'kind': 'expense'}), denied);
        expect(await client.set(path, {...data, 'split': null}), denied);
        expect(await client.set(path, full), allowed);
      });

      test('una spesa vecchia senza kind si aggiorna anche senza', () async {
        // `expense-1` è scritta come dalla 0.12: senza kind né split.
        expect(
          await as(participant).set('trips/$trip/expenses/expense-1', {
            ...expenseData(trip, 'expense-1', participant),
            'amountMinor': 1500,
          }),
          allowed,
        );
      });

      test('le altre raccolte non sono toccate', () async {
        expect(
          await as(participant).set(stop(trip, 'stop-2'), {
            ...stopData(trip, 'stop-2'),
            'kind': 'transport',
            'split': 7,
          }),
          allowed,
        );
      });
    });

    group('documenti', () {
      test('si scrive solo un documento comune', () async {
        final client = as(participant);
        expect(
          await client.set(
            'trips/$trip/documents/doc-2',
            documentData(trip, 'doc-2', shared: false),
          ),
          denied,
        );
        expect(
          await client.set(
            'trips/$trip/documents/doc-2',
            documentData(trip, 'doc-2', shared: null),
          ),
          denied,
        );
        expect(
          await client.update('trips/$trip/documents/doc-1', {
            'shared': false,
            'updatedAt': now,
          }),
          denied,
        );
        expect(
          await client.set(
            'trips/$trip/documents/doc-2',
            documentData(trip, 'doc-2'),
          ),
          allowed,
        );
      });

      // Lapide: solo i campi che servono a togliere il documento agli altri.
      Map<String, Object?> tombstone(String id) => {
        'id': id,
        'tripId': trip,
        'shared': false,
        'deletedAt': now,
        'updatedAt': now,
        'createdAt': now,
        'addedBy': participant,
      };

      test(
        'lapide (deletedAt, shared qualsiasi) con i soli campi minimi',
        () async {
          final client = as(participant);
          expect(
            await client.set('trips/$trip/documents/doc-1', tombstone('doc-1')),
            allowed,
          );
          expect(
            await client.set('trips/$trip/documents/doc-3', tombstone('doc-3')),
            allowed,
          );
        },
      );

      test('lapide con titolo o nome del file negata', () async {
        final client = as(participant);
        expect(
          await client.set('trips/$trip/documents/doc-3', {
            ...tombstone('doc-3'),
            'title': 'Passaporto',
          }),
          denied,
        );
        expect(
          await client.set('trips/$trip/documents/doc-3', {
            ...tombstone('doc-3'),
            'fileName': 'doc-3.pdf',
          }),
          denied,
        );
        // Un aggiornamento parziale tiene il titolo del documento: negato.
        expect(
          await client.update('trips/$trip/documents/doc-1', {
            'shared': false,
            'deletedAt': now,
            'updatedAt': now,
          }),
          denied,
        );
        expect(
          await client.set('trips/$trip/documents/doc-1', {
            ...tombstone('doc-1'),
            'fileName': 'doc-1.pdf',
          }),
          denied,
        );
      });
    });

    group('creare un viaggio', () {
      const newTrip = 'trip-new';

      test('chi crea il viaggio scrive sé come organizzatore', () async {
        expect(
          await as(stranger).commit({
            'trips/$newTrip': tripData(newTrip),
            member(newTrip, stranger): memberData(
              newTrip,
              stranger,
              'organizer',
            ),
          }),
          allowed,
        );
      });

      // Perché SyncEngine, alla prima condivisione, manda viaggio e
      // organizzatore da soli e le righe dopo: le regole delle righe usano
      // exists/get, che vedono il cloud prima della scrittura.
      test('prima condivisione: viaggio, organizzatore e righe in una sola '
          'scrittura negati; in due scritture permessi', () async {
        final client = as(stranger);
        final organizerRow = memberData(newTrip, stranger, 'organizer');
        expect(
          await client.commit({
            'trips/$newTrip': tripData(newTrip),
            member(newTrip, stranger): organizerRow,
            'trips/$newTrip/stops/s-new': stopData(newTrip, 's-new'),
          }),
          denied,
        );
        expect(
          await client.commit({
            'trips/$newTrip': tripData(newTrip),
            member(newTrip, stranger): organizerRow,
          }),
          allowed,
        );
        expect(
          await client.commit({
            'trips/$newTrip/stops/s-new': stopData(newTrip, 's-new'),
            'trips/$newTrip/stops/s-two': stopData(newTrip, 's-two'),
          }),
          allowed,
        );
      });

      test('anche in due tempi: prima il membro, poi il viaggio', () async {
        final client = as(stranger);
        expect(
          await client.set(
            member(newTrip, stranger),
            memberData(newTrip, stranger, 'organizer'),
          ),
          allowed,
        );
        expect(await client.set('trips/$newTrip', tripData(newTrip)), allowed);
      });

      test('un viaggio senza il proprio membro organizzatore no', () async {
        expect(
          await as(stranger).set('trips/$newTrip', tripData(newTrip)),
          denied,
        );
        expect(
          await as(stranger).commit({
            'trips/$newTrip': tripData(newTrip),
            member(newTrip, stranger): memberData(
              newTrip,
              stranger,
              'participant',
            ),
          }),
          denied,
        );
      });

      test('nessuno si fa organizzatore di un viaggio che esiste', () async {
        expect(
          await as(stranger).set(
            member(trip, stranger),
            memberData(trip, stranger, 'organizer'),
          ),
          denied,
        );
      });

      test('non si scrive il membro di un altro', () async {
        expect(
          await as(stranger).set(
            member(newTrip, joiner),
            memberData(newTrip, joiner, 'organizer'),
          ),
          denied,
        );
      });
    });

    group('entrare con un codice', () {
      Future<int> join(String? code, {String tripId = trip}) => as(joiner).set(
        member(tripId, joiner),
        memberData(tripId, joiner, 'participant', inviteCode: code),
      );

      test('con un codice valido si entra e si legge il viaggio', () async {
        expect(await join(validCode), allowed);
        expect(await as(joiner).get('trips/$trip'), allowed);
      });

      test('codice scaduto', () async {
        expect(await join(expiredCode), denied);
      });

      test('codice di un altro viaggio', () async {
        expect(await join(otherTripCode), denied);
      });

      test('senza codice o con un codice inesistente', () async {
        expect(await join(null), denied);
        expect(await join('NOPE2345'), denied);
      });

      test('non in un viaggio eliminato', () async {
        expect(await join(deletedTripCode, tripId: deletedTrip), denied);
      });

      test('non come organizzatore né per un altro', () async {
        expect(
          await as(joiner).set(
            member(trip, joiner),
            memberData(trip, joiner, 'organizer', inviteCode: validCode),
          ),
          denied,
        );
        expect(
          await as(joiner).set(
            member(trip, stranger),
            memberData(trip, stranger, 'participant', inviteCode: validCode),
          ),
          denied,
        );
      });
    });

    group('membri', () {
      test('nessuno cambia il proprio ruolo', () async {
        expect(
          await as(participant)
              .update(member(trip, participant), {'role': 'organizer'}),
          denied,
        );
        expect(
          await as(organizer)
              .update(member(trip, organizer), {'role': 'participant'}),
          denied,
        );
      });

      test('ognuno aggiorna il proprio nome, non quello degli altri', () async {
        expect(
          await as(participant).update(member(trip, participant), {
            'displayName': 'Marco',
            'updatedAt': now,
          }),
          allowed,
        );
        expect(
          await as(participant).update(member(trip, organizer), {
            'displayName': 'Marco',
            'updatedAt': now,
          }),
          denied,
        );
      });

      test('uscire: il partecipante cancella sé stesso', () async {
        expect(
          await as(participant).delete(member(trip, participant)),
          allowed,
        );
      });

      test('togliere un altro: il partecipante no', () async {
        expect(await as(participant).delete(member(trip, other)), denied);
      });

      test('togliere un altro: l\'organizzatore sì', () async {
        expect(await as(organizer).delete(member(trip, other)), allowed);
      });

      test(
        'togliere chi è già uscito: l\'organizzatore sì, gli altri no',
        () async {
          // La riga di stranger non c'è (è già uscito): l'organizzatore la
          // cancella lo stesso, così toglie anche la propria copia locale.
          expect(await as(organizer).delete(member(trip, stranger)), allowed);
          expect(await as(participant).delete(member(trip, stranger)), denied);
        },
      );

      test('uscire di nuovo dopo essere usciti: negato', () async {
        expect(await as(stranger).delete(member(trip, stranger)), denied);
      });

      test('l\'organizzatore non esce dal proprio viaggio', () async {
        expect(await as(organizer).delete(member(trip, organizer)), denied);
      });
    });

    group('eliminare il viaggio', () {
      test('il partecipante non imposta deletedAt', () async {
        expect(
          await as(participant)
              .update('trips/$trip', {'deletedAt': now, 'updatedAt': now}),
          denied,
        );
      });

      test('l\'organizzatore imposta deletedAt', () async {
        expect(
          await as(organizer)
              .update('trips/$trip', {'deletedAt': now, 'updatedAt': now}),
          allowed,
        );
      });

      test('il partecipante modifica il resto del viaggio', () async {
        expect(
          await as(
            participant,
          ).update('trips/$trip', {'title': 'Giappone 2028', 'updatedAt': now}),
          allowed,
        );
        expect(
          await as(participant).update('trips/$trip', {'createdAt': now}),
          denied,
        );
        expect(
          await as(participant).update('trips/$trip', {'id': 'trip-9'}),
          denied,
        );
      });

      test('deletedAt del viaggio non si toglie né si cambia', () async {
        final client = as(organizer);
        expect(
          await client.update('trips/$deletedTrip', {
            'deletedAt': null,
            'updatedAt': now,
          }),
          denied,
        );
        expect(
          await client.update('trips/$deletedTrip', {
            'deletedAt': now.add(const Duration(minutes: 5)),
            'updatedAt': now,
          }),
          denied,
        );
        expect(
          await client.update('trips/$deletedTrip', {'updatedAt': now}),
          allowed,
        );
      });

      test('il documento del viaggio non si cancella davvero', () async {
        expect(await as(organizer).delete('trips/$trip'), denied);
      });

      test('viaggio eliminato: si legge il viaggio, le righe no', () async {
        final client = as(participant);
        expect(await client.get('trips/$deletedTrip'), allowed);
        expect(await client.get(stop(deletedTrip, 'stop-d')), denied);
        expect(await client.list('trips/$deletedTrip/stops'), denied);
        expect(
          await client.set(
            stop(deletedTrip, 'stop-e'),
            stopData(deletedTrip, 'stop-e'),
          ),
          denied,
        );
        expect(await as(stranger).get('trips/$deletedTrip'), denied);
      });
    });

    group('inviti', () {
      final week = now.add(const Duration(days: 7));

      test('lo crea solo l\'organizzatore del viaggio', () async {
        expect(
          await as(participant).set('invites/NEWCODE2', {
            ...inviteData(trip, week),
            'createdBy': participant,
          }),
          denied,
        );
        expect(
          await as(stranger).set('invites/NEWCODE2', {
            ...inviteData(trip, week),
            'createdBy': stranger,
          }),
          denied,
        );
        expect(
          await as(organizer).set('invites/NEWCODE2', inviteData(trip, week)),
          allowed,
        );
      });

      test('scadenza al massimo 8 giorni avanti', () async {
        expect(
          await as(organizer).set(
            'invites/NEWCODE2',
            inviteData(trip, now.add(const Duration(days: 30))),
          ),
          denied,
        );
        expect(
          await as(organizer).set('invites/NEWCODE2', inviteData(trip, week)),
          allowed,
        );
      });

      test('createdBy è l\'organizzatore stesso', () async {
        expect(
          await as(organizer).set('invites/NEWCODE2', {
            ...inviteData(trip, week),
            'createdBy': participant,
          }),
          denied,
        );
      });

      test('un codice si legge con un account, senza no', () async {
        expect(await as(joiner).get('invites/$validCode'), allowed);
        expect(await as(null).get('invites/$validCode'), denied);
      });

      test('la prova di rete di FirestoreRemoteStore: permessa con un '
          'account (documento che non esiste), negata senza', () async {
        // 404 = lettura permessa, documento assente.
        expect(await as(stranger).get(kReachabilityProbePath), 404);
        expect(await as(null).get(kReachabilityProbePath), denied);
      });

      test('gli inviti non si elencano', () async {
        expect(await as(organizer).list('invites'), denied);
        expect(await as(joiner).list('invites'), denied);
      });

      test('lo cancella solo l\'organizzatore', () async {
        expect(await as(participant).delete('invites/$validCode'), denied);
        expect(await as(organizer).delete('invites/$validCode'), allowed);
      });

      group('codice attivo del viaggio (private/invite)', () {
        Map<String, Object?> privateData(String code) => {
          'code': code,
          'expiresAt': week,
        };

        test("lo legge l'organizzatore, il partecipante no", () async {
          expect(await as(organizer).get(privateInvite), allowed);
          expect(await as(participant).get(privateInvite), denied);
          expect(await as(stranger).get(privateInvite), denied);
          expect(await as(null).get(privateInvite), denied);
        });

        test("l'organizzatore lo scrive insieme al nuovo invito, il "
            'partecipante no', () async {
          expect(
            await as(participant).commit({
              'invites/NEWCODE2': {
                ...inviteData(trip, week),
                'createdBy': participant,
              },
              privateInvite: privateData('NEWCODE2'),
            }),
            denied,
          );
          expect(
            await as(participant).set(privateInvite, privateData(validCode)),
            denied,
          );
          expect(
            await as(organizer).commit({
              'invites/NEWCODE2': inviteData(trip, week),
              privateInvite: privateData('NEWCODE2'),
            }),
            allowed,
          );
        });

        test('solo con un invito di questo viaggio e solo con codice e '
            'scadenza', () async {
          expect(
            await as(organizer).set(privateInvite, privateData('NOCODE23')),
            denied,
          );
          expect(
            await as(organizer).set(privateInvite, privateData(otherTripCode)),
            denied,
          );
          expect(
            await as(organizer)
                .set(privateInvite, {...privateData(validCode), 'note': 'x'}),
            denied,
          );
          expect(
            await as(organizer)
                .set('trips/$trip/private/other', privateData(validCode)),
            denied,
          );
          expect(
            await as(organizer).set(privateInvite, privateData(validCode)),
            allowed,
          );
        });

        test('scadenza al massimo 8 giorni avanti', () async {
          expect(
            await as(organizer).commit({
              'invites/NEWCODE2': inviteData(trip, week),
              privateInvite: {
                'code': 'NEWCODE2',
                'expiresAt': now.add(const Duration(days: 30)),
              },
            }),
            denied,
          );
          expect(
            await as(organizer).commit({
              'invites/NEWCODE2': inviteData(trip, week),
              privateInvite: privateData('NEWCODE2'),
            }),
            allowed,
          );
        });

        test("l'organizzatore lo cancella insieme al vecchio invito, il "
            'partecipante no', () async {
          expect(
            await as(participant)
                .commitDeletes(['invites/$validCode', privateInvite]),
            denied,
          );
          expect(
            await as(organizer)
                .commitDeletes(['invites/$validCode', privateInvite]),
            allowed,
          );
          expect(await as(organizer).get(privateInvite), 404);
        });

        test("lo cancella l'organizzatore, il partecipante no", () async {
          expect(await as(participant).delete(privateInvite), denied);
          expect(await as(organizer).delete(privateInvite), allowed);
        });
      });

      test('non si modifica', () async {
        expect(
          await as(organizer).update('invites/$validCode', {
            'expiresAt': now.add(const Duration(days: 30)),
          }),
          denied,
        );
      });
    });
  });
}
