import 'dart:async';

import 'remote_store.dart';

/// Cloud finto in memoria, per i test (come `FakeAuthService`, ma sta in
/// `lib/` perché lo usano test di cartelle diverse).
///
/// Delle regole di sicurezza applica solo i campi che un aggiornamento non
/// può cambiare (vedi [_checkUnchanged]) o togliere (vedi [_checkKept]); gli
/// altri rifiuti si simulano con [rejectIds].
class FakeRemoteStore implements RemoteStore {
  /// false simula la mancanza di rete: ogni operazione lancia
  /// [RemoteUnavailable]. Le `watch` continuano a dare quello che c'è.
  bool online = true;

  /// ID di righe (o codici, o uid) che il cloud rifiuta.
  Set<String> rejectIds = {};

  /// true simula le regole sulla lettura: per chi legge da [asUser],
  /// `watchTrip` di un viaggio di cui non è (più) membro dà un errore
  /// [RemoteRejected] e si chiude, come un ascolto di Firestore negato.
  bool denyNonMembers = false;

  /// true simula come le regole controllano le righe di un viaggio
  /// (`isMember`, `tripAlive` con `exists`/`get`): guardano il cloud
  /// *prima* della scrittura. Una riga che non sia del viaggio o di un
  /// membro è respinta se il viaggio e almeno un suo membro non c'erano
  /// già prima di questa [write].
  bool rowsNeedTripBefore = false;

  /// Il cloud visto dall'utente [uid] (serve con [denyNonMembers]).
  RemoteStore asUser(String uid) => _UserView(this, uid);

  /// Le righe di ogni chiamata a [write], anche di quelle fallite: serve a
  /// controllare che cosa il telefono ha provato a mandare.
  List<List<RemoteRow>> writes = [];

  final _rows = <(SyncCollection, String, String), RemoteRow>{};
  final _invites = <String, InviteInfo>{};
  final _activeInvites = <String, ActiveInvite>{};
  final _changes = StreamController<void>.broadcast(sync: true);

  @override
  Future<void> write(List<RemoteRow> rows) async {
    if (rows.length > kMaxRowsPerWrite) {
      throw ArgumentError.value(rows.length, 'rows', 'troppe righe');
    }
    writes.add(List.of(rows));
    // Prima tutti i controlli, poi le scritture: o tutto o niente.
    _checkOnline();
    for (final row in rows) {
      _checkAllowed(row.id);
      if (rowsNeedTripBefore) _checkTripBefore(row);
      _checkUnchanged(row);
      _checkKept(row);
    }
    for (final row in rows) {
      final key = (row.collection, row.tripId, row.id);
      // Come Firestore (vedi RemoteStore.write): un membro si unisce ai
      // campi di prima, ogni altra riga sostituisce quella di prima.
      final before = row.collection == SyncCollection.members
          ? _rows[key]?.data
          : null;
      _rows[key] = RemoteRow(
        collection: row.collection,
        tripId: row.tripId,
        id: row.id,
        data: Map.unmodifiable({...?before, ...row.data}),
      );
    }
    _changes.add(null);
  }

  /// Come `unchanged` di `firestore.rules`: su una riga che c'è già, il
  /// viaggio non cambia `createdAt`, le righe del viaggio non cambiano
  /// `tripId`, `createdAt` e `addedBy` (né li aggiungono o li tolgono).
  /// I membri hanno regole proprie e qui non si controllano.
  void _checkUnchanged(RemoteRow row) {
    if (row.collection == SyncCollection.members) return;
    final before = _rows[(row.collection, row.tripId, row.id)]?.data;
    if (before == null) return;
    final keys = row.collection == SyncCollection.trips
        ? const ['createdAt']
        : const ['tripId', 'createdAt', 'addedBy'];
    for (final key in keys) {
      if (before.containsKey(key) != row.data.containsKey(key) ||
          !_same(before[key], row.data[key])) {
        throw RemoteRejected('$key non si cambia: ${row.id}');
      }
    }
  }

  /// Come le regole sulle spese: se la riga ha `kind` o `split`, chi la
  /// riscrive non li può togliere (la 0.12 riscrive la spesa senza questi
  /// campi).
  /// Il finto applica solo questo (`keepsSplit`), non `validExpense`: il codec
  /// non può produrre `kind` o `split` non validi.
  void _checkKept(RemoteRow row) {
    if (row.collection != SyncCollection.expenses) return;
    final before = _rows[(row.collection, row.tripId, row.id)]?.data;
    if (before == null) return;
    for (final key in const ['kind', 'split']) {
      if (before.containsKey(key) && !row.data.containsKey(key)) {
        throw RemoteRejected('$key non si toglie: ${row.id}');
      }
    }
  }

  /// Uguali come per Firestore: una data vale per l'istante, non per il fuso.
  static bool _same(Object? x, Object? y) =>
      x is DateTime && y is DateTime ? x.isAtSameMomentAs(y) : x == y;

  void _checkTripBefore(RemoteRow row) {
    if (row.collection == SyncCollection.trips ||
        row.collection == SyncCollection.members) {
      return;
    }
    final tripBefore = _rows.containsKey((
      SyncCollection.trips,
      row.tripId,
      row.tripId,
    ));
    final memberBefore = _rows.keys.any(
      (key) => key.$1 == SyncCollection.members && key.$2 == row.tripId,
    );
    if (!tripBefore || !memberBefore) {
      throw RemoteRejected('viaggio non ancora nel cloud: ${row.id}');
    }
  }

  @override
  Stream<List<RemoteRow>> watchTrip(String tripId) => _watch(
    () => [
      for (final row in _rows.values)
        if (row.tripId == tripId) row,
    ],
  );

  bool _isMember(String tripId, String uid) =>
      _rows.containsKey((SyncCollection.members, tripId, uid));

  /// `watchTrip` per [uid]: negato a chi non è membro (vedi
  /// [denyNonMembers]).
  Stream<List<RemoteRow>> _watchTripAs(String tripId, String uid) {
    if (!denyNonMembers) return watchTrip(tripId);
    return Stream.multi((controller) {
      StreamSubscription<List<RemoteRow>>? subscription;
      void deny() {
        subscription?.cancel();
        controller
          ..addError(RemoteRejected('lettura negata: $tripId'))
          ..close();
      }

      if (!_isMember(tripId, uid)) return deny();
      subscription = watchTrip(tripId).listen((rows) {
        if (_isMember(tripId, uid)) {
          controller.add(rows);
        } else {
          deny();
        }
      });
      controller.onCancel = () => subscription?.cancel();
    });
  }

  @override
  Stream<List<String>> watchMyTripIds(String uid) => _watch(
    () => [
      for (final row in _rows.values)
        if (row.collection == SyncCollection.members && row.data['uid'] == uid)
          row.tripId,
    ]..sort(),
  );

  @override
  Future<void> createInvite({
    required String code,
    required String tripId,
    required String createdBy,
    required DateTime expiresAt,
  }) async {
    _checkOnline();
    _checkAllowed(code);
    _invites[code] = InviteInfo(
      tripId: tripId,
      createdBy: createdBy,
      expiresAt: expiresAt,
    );
    _activeInvites[tripId] = ActiveInvite(code: code, expiresAt: expiresAt);
  }

  @override
  Future<ActiveInvite?> readActiveInvite(String tripId) async {
    _checkOnline();
    return _activeInvites[tripId];
  }

  @override
  Future<void> retireInvites({
    required String tripId,
    required List<String> codes,
  }) async {
    _checkOnline();
    for (final code in codes) {
      _checkAllowed(code);
      if (_invites[code]?.tripId != tripId) {
        throw RemoteRejected('invito che non c\'è: $code');
      }
    }
    codes.forEach(_invites.remove);
    _activeInvites.remove(tripId);
  }

  /// Come `isOrganizer` delle regole, per [asUser].
  void _checkOrganizer(String tripId, String uid) {
    final role = _rows[(SyncCollection.members, tripId, uid)]?.data['role'];
    if (role != 'organizer') {
      throw RemoteRejected('solo l\'organizzatore: $tripId');
    }
  }

  @override
  Future<void> deleteInvite(String code) async {
    _checkOnline();
    _checkAllowed(code);
    _invites.remove(code);
  }

  @override
  Future<InviteInfo?> readInvite(String code) async {
    _checkOnline();
    return _invites[code];
  }

  @override
  Future<void> deleteMember(String tripId, String uid) async {
    _checkOnline();
    _checkAllowed(uid);
    _rows.remove((SyncCollection.members, tripId, uid));
    _changes.add(null);
  }

  void _checkOnline() {
    if (!online) throw const RemoteUnavailable('senza rete');
  }

  void _checkAllowed(String id) {
    if (rejectIds.contains(id)) throw RemoteRejected('rifiutato: $id');
  }

  /// Il valore di adesso, poi uno nuovo a ogni cambiamento.
  Stream<T> _watch<T>(T Function() snapshot) => Stream.multi((controller) {
    controller.add(snapshot());
    final subscription = _changes.stream.listen(
      (_) => controller.add(snapshot()),
    );
    controller.onCancel = subscription.cancel;
  });
}

/// Il cloud finto visto da un utente: tutto come [FakeRemoteStore], tranne
/// `watchTrip` (vedi [FakeRemoteStore.denyNonMembers]) e il codice attivo
/// del viaggio, che come nelle regole scrive e legge solo l'organizzatore.
class _UserView implements RemoteStore {
  _UserView(this._store, this._uid);

  final FakeRemoteStore _store;
  final String _uid;

  @override
  Future<void> write(List<RemoteRow> rows) => _store.write(rows);

  @override
  Stream<List<RemoteRow>> watchTrip(String tripId) =>
      _store._watchTripAs(tripId, _uid);

  @override
  Stream<List<String>> watchMyTripIds(String uid) => _store.watchMyTripIds(uid);

  @override
  Future<void> createInvite({
    required String code,
    required String tripId,
    required String createdBy,
    required DateTime expiresAt,
  }) async {
    _store._checkOnline();
    _store._checkOrganizer(tripId, _uid);
    await _store.createInvite(
      code: code,
      tripId: tripId,
      createdBy: createdBy,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<void> deleteInvite(String code) => _store.deleteInvite(code);

  @override
  Future<void> retireInvites({
    required String tripId,
    required List<String> codes,
  }) async {
    _store._checkOnline();
    _store._checkOrganizer(tripId, _uid);
    await _store.retireInvites(tripId: tripId, codes: codes);
  }

  @override
  Future<ActiveInvite?> readActiveInvite(String tripId) async {
    _store._checkOnline();
    _store._checkOrganizer(tripId, _uid);
    return _store.readActiveInvite(tripId);
  }

  @override
  Future<InviteInfo?> readInvite(String code) => _store.readInvite(code);

  @override
  Future<void> deleteMember(String tripId, String uid) =>
      _store.deleteMember(tripId, uid);
}
