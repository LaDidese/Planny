import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'remote_store.dart';
import 'trip_snapshot_combiner.dart';

/// Documento letto dal server prima di ogni scrittura, per sapere se la
/// rete c'è. Le regole permettono `get` di `invites/{code}` a ogni account
/// (anche di un codice che non esiste): costa una lettura e non rivela
/// niente. `_` non fa parte dell'alfabeto dei codici, quindi non è mai un
/// invito vero.
const kReachabilityProbePath = 'invites/_ping';

/// Quanto si aspetta il server (prova di rete, conferma di una scrittura,
/// lettura di un invito) prima di dire "senza rete".
const kServerTimeout = Duration(seconds: 15);

/// Le date in [Timestamp], senza perdere i microsecondi (anche dentro liste
/// e mappe). Gli altri valori restano com'erano.
Map<String, Object?> toFirestoreData(Map<String, Object?> data) => {
  for (final MapEntry(:key, :value) in data.entries) key: _toFirestore(value),
};

Object? _toFirestore(Object? value) => switch (value) {
  DateTime() => Timestamp.fromMicrosecondsSinceEpoch(
    value.microsecondsSinceEpoch,
  ),
  List() => [for (final item in value) _toFirestore(item)],
  Map() => {
    for (final MapEntry(:key, :value) in value.entries)
      key: _toFirestore(value),
  },
  _ => value,
};

/// I [Timestamp] in [DateTime] UTC, senza perdere i microsecondi.
Map<String, Object?> fromFirestoreData(Map<String, Object?> data) => {
  for (final MapEntry(:key, :value) in data.entries) key: _fromFirestore(value),
};

Object? _fromFirestore(Object? value) => switch (value) {
  Timestamp() => DateTime.fromMicrosecondsSinceEpoch(
    value.microsecondsSinceEpoch,
    isUtc: true,
  ),
  List() => [for (final item in value) _fromFirestore(item)],
  Map() => {
    for (final MapEntry(:key, :value) in value.entries)
      key: _fromFirestore(value),
  },
  _ => value,
};

/// Traduce un errore di Firestore negli errori di [RemoteStore].
///
/// [RemoteRejected] quando riprovare identico non serve (permesso negato,
/// dati non validi); [RemoteUnavailable] per tutto il resto (rete, tempo
/// scaduto, quota, indice mancante, accesso da rinnovare): si riprova più
/// tardi.
Exception remoteErrorFor(Object error) {
  if (error is RemoteRejected) return error;
  if (error is RemoteUnavailable) return error;
  if (error is FirebaseException) {
    final message = '${error.code}: ${error.message ?? ''}';
    return switch (error.code) {
      'permission-denied' ||
      'invalid-argument' ||
      'not-found' ||
      'already-exists' ||
      'out-of-range' => RemoteRejected(message),
      _ => RemoteUnavailable(message),
    };
  }
  if (error is TimeoutException) {
    return const RemoteUnavailable('il server non risponde');
  }
  return RemoteUnavailable('$error');
}

/// Una scrittura di un batch: dove, cosa e se unire ai campi che ci sono.
class FirestoreWrite {
  const FirestoreWrite(this.path, this.data, {required this.merge});

  final String path;
  final Map<String, Object?> data;
  final bool merge;
}

/// Le scritture per [rows] (al massimo [kMaxRowsPerWrite], se no
/// [ArgumentError]). I membri si uniscono (`merge`): `inviteCode`, scritto
/// all'ingresso e che il telefono non tiene, resta. Ogni altra riga
/// sostituisce il documento per intero (la lapide di un documento perde
/// titolo e file).
List<FirestoreWrite> planWrite(List<RemoteRow> rows) {
  if (rows.length > kMaxRowsPerWrite) {
    throw ArgumentError.value(
      rows.length,
      'rows',
      'al massimo $kMaxRowsPerWrite righe per scrittura',
    );
  }
  return [
    for (final row in rows)
      FirestoreWrite(
        '${row.collection.path(row.tripId)}/${row.id}',
        toFirestoreData(row.data),
        merge: row.collection == SyncCollection.members,
      ),
  ];
}

/// Le scritture di [RemoteStore.createInvite]: l'invito e il codice attivo
/// del viaggio, insieme (le regole vogliono il secondo con l'invito).
List<FirestoreWrite> planCreateInvite({
  required String code,
  required String tripId,
  required String createdBy,
  required DateTime expiresAt,
}) => [
  FirestoreWrite(
    'invites/$code',
    toFirestoreData({
      'tripId': tripId,
      'createdBy': createdBy,
      'expiresAt': expiresAt.toUtc(),
    }),
    merge: false,
  ),
  FirestoreWrite(
    activeInvitePath(tripId),
    toFirestoreData({'code': code, 'expiresAt': expiresAt.toUtc()}),
    merge: false,
  ),
];

/// I documenti che [RemoteStore.retireInvites] cancella in un batch.
List<String> planRetireInvites({
  required String tripId,
  required List<String> codes,
}) => [for (final code in codes) 'invites/$code', activeInvitePath(tripId)];

/// Dove sta il codice attivo del viaggio (solo per l'organizzatore).
String activeInvitePath(String tripId) => 'trips/$tripId/private/invite';

/// Il codice attivo letto da Firestore; [RemoteRejected] se non è valido.
ActiveInvite activeInviteFromFirestore(Map<String, Object?> raw) {
  final data = fromFirestoreData(raw);
  final code = data['code'];
  final expiresAt = data['expiresAt'];
  if (code is! String || expiresAt is! DateTime) {
    throw const RemoteRejected('codice attivo non leggibile');
  }
  return ActiveInvite(code: code, expiresAt: expiresAt);
}

/// La riga di un documento letto da Firestore.
RemoteRow rowFromFirestore(
  SyncCollection collection, {
  required String tripId,
  required String id,
  required Map<String, Object?> data,
}) => RemoteRow(
  collection: collection,
  tripId: tripId,
  id: id,
  data: fromFirestoreData(data),
);

/// `trips/{tripId}/members/{uid}` → `tripId`; null per altri percorsi.
String? tripIdOfMemberPath(String path) {
  final parts = path.split('/');
  if (parts.length != 4 || parts[0] != 'trips' || parts[2] != 'members') {
    return null;
  }
  return parts[1];
}

/// [RemoteStore] su Cloud Firestore.
///
/// - Scritture: prima una lettura dal server ([kReachabilityProbePath]),
///   poi il batch con un tempo massimo ([kServerTimeout]). Senza rete
///   lancia [RemoteUnavailable] invece di lasciare la scrittura in coda
///   nell'SDK come se fosse riuscita (il sincronizzatore la rimanderà).
///   Resta un rischio piccolo: se la rete cade tra la prova e la conferma,
///   l'SDK tiene la scrittura in memoria e la manda quando torna; sono
///   comunque dati che l'utente aveva scelto di condividere in quel
///   momento, e le scritture partono nell'ordine (una lapide successiva
///   arriva dopo). Con la copia offline di Firestore spenta (vedi `main`)
///   quella coda non sopravvive alla chiusura dell'app.
/// - Ascolti: solo istantanee confermate dal server (vedi
///   [combineTripSnapshots] e [serverConfirmed]); errori tradotti con
///   [remoteErrorFor] e sempre asincroni.
class FirestoreRemoteStore implements RemoteStore {
  FirestoreRemoteStore(this._db, {this.timeout = kServerTimeout});

  final FirebaseFirestore _db;
  final Duration timeout;

  /// Le sottoraccolte di un viaggio (tutte tranne `trips`).
  static final _subcollections = [
    for (final collection in SyncCollection.values)
      if (collection != SyncCollection.trips) collection,
  ];

  /// Esegue [action] traducendo ogni errore.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      throw remoteErrorFor(error);
    }
  }

  /// Il server risponde? Se no [RemoteUnavailable] (tramite [_guard]).
  Future<void> _checkServer() => _db
      .doc(kReachabilityProbePath)
      .get(const GetOptions(source: Source.server))
      .timeout(timeout);

  /// Prova di rete e poi [commit] con il tempo massimo.
  Future<void> _write(Future<void> Function() commit) => _guard(() async {
    await _checkServer();
    await commit().timeout(timeout);
  });

  @override
  Future<void> write(List<RemoteRow> rows) async {
    final plan = planWrite(rows); // ArgumentError prima di ogni rete
    if (plan.isEmpty) return;
    await _write(() {
      final batch = _db.batch();
      for (final op in plan) {
        final ref = _db.doc(op.path);
        if (op.merge) {
          batch.set(ref, op.data, SetOptions(merge: true));
        } else {
          batch.set(ref, op.data);
        }
      }
      return batch.commit();
    });
  }

  static SourceSnapshot<List<RemoteRow>> _query(
    SyncCollection collection,
    String tripId,
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) => SourceSnapshot([
    for (final doc in snapshot.docs)
      rowFromFirestore(
        collection,
        tripId: tripId,
        id: doc.id,
        data: doc.data(),
      ),
  ], fromCache: snapshot.metadata.isFromCache);

  RemoteRow? _tripRow(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    if (data == null) return null;
    return rowFromFirestore(
      SyncCollection.trips,
      tripId: snapshot.id,
      id: snapshot.id,
      data: data,
    );
  }

  @override
  Stream<List<RemoteRow>> watchTrip(String tripId) {
    final tripRef = _db.doc('trips/$tripId');
    return combineTripSnapshots(
      // includeMetadataChanges: arriva anche l'istantanea che conferma dal
      // server dati uguali a quelli della copia locale.
      trip: tripRef.snapshots(includeMetadataChanges: true).map((snapshot) {
        final row = _tripRow(snapshot);
        return SourceSnapshot([?row], fromCache: snapshot.metadata.isFromCache);
      }),
      collections: [
        for (final collection in _subcollections)
          _db
              .collection(collection.path(tripId))
              .snapshots(includeMetadataChanges: true)
              .map((snapshot) => _query(collection, tripId, snapshot)),
      ],
      readTripFromServer: () => _guard(() async {
        final snapshot = await tripRef
            .get(const GetOptions(source: Source.server))
            .timeout(timeout);
        return _tripRow(snapshot);
      }),
      mapError: remoteErrorFor,
    );
  }

  @override
  Stream<List<String>> watchMyTripIds(String uid) => serverConfirmed(
    _db
        .collectionGroup('members')
        .where('uid', isEqualTo: uid)
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => SourceSnapshot([
            for (final doc in snapshot.docs)
              ?tripIdOfMemberPath(doc.reference.path),
          ], fromCache: snapshot.metadata.isFromCache),
        ),
    mapError: remoteErrorFor,
  );

  @override
  Future<void> createInvite({
    required String code,
    required String tripId,
    required String createdBy,
    required DateTime expiresAt,
  }) {
    final plan = planCreateInvite(
      code: code,
      tripId: tripId,
      createdBy: createdBy,
      expiresAt: expiresAt,
    );
    return _write(() {
      final batch = _db.batch();
      for (final op in plan) {
        batch.set(_db.doc(op.path), op.data);
      }
      return batch.commit();
    });
  }

  @override
  Future<void> retireInvites({
    required String tripId,
    required List<String> codes,
  }) {
    final paths = planRetireInvites(tripId: tripId, codes: codes);
    return _write(() {
      final batch = _db.batch();
      for (final path in paths) {
        batch.delete(_db.doc(path));
      }
      return batch.commit();
    });
  }

  @override
  Future<ActiveInvite?> readActiveInvite(String tripId) => _guard(() async {
    final snapshot = await _db
        .doc(activeInvitePath(tripId))
        .get(const GetOptions(source: Source.server))
        .timeout(timeout);
    final raw = snapshot.data();
    return raw == null ? null : activeInviteFromFirestore(raw);
  });

  @override
  Future<void> deleteInvite(String code) =>
      _write(() => _db.doc('invites/$code').delete());

  @override
  Future<InviteInfo?> readInvite(String code) => _guard(() async {
    final snapshot = await _db
        .doc('invites/$code')
        .get(const GetOptions(source: Source.server))
        .timeout(timeout);
    final raw = snapshot.data();
    if (raw == null) return null;
    final data = fromFirestoreData(raw);
    final tripId = data['tripId'];
    final createdBy = data['createdBy'];
    final expiresAt = data['expiresAt'];
    if (tripId is! String || createdBy is! String || expiresAt is! DateTime) {
      throw RemoteRejected('invito non leggibile: $code');
    }
    return InviteInfo(
      tripId: tripId,
      createdBy: createdBy,
      expiresAt: expiresAt,
    );
  });

  @override
  Future<void> deleteMember(String tripId, String uid) => _write(
    () => _db.doc('${SyncCollection.members.path(tripId)}/$uid').delete(),
  );
}
