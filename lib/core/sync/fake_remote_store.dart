import 'dart:async';

import 'remote_store.dart';

/// Cloud finto in memoria, per i test (come `FakeAuthService`, ma sta in
/// `lib/` perché lo usano test di cartelle diverse).
///
/// Non applica le regole di sicurezza: un rifiuto si simula con [rejectIds].
class FakeRemoteStore implements RemoteStore {
  /// false simula la mancanza di rete: ogni operazione lancia
  /// [RemoteUnavailable]. Le `watch` continuano a dare quello che c'è.
  bool online = true;

  /// ID di righe (o codici, o uid) che il cloud rifiuta.
  Set<String> rejectIds = {};

  /// Le righe di ogni chiamata a [write], anche di quelle fallite: serve a
  /// controllare che cosa il telefono ha provato a mandare.
  List<List<RemoteRow>> writes = [];

  final _rows = <(SyncCollection, String, String), RemoteRow>{};
  final _invites = <String, InviteInfo>{};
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
    }
    for (final row in rows) {
      // La riga sostituisce quella di prima, campi compresi.
      _rows[(row.collection, row.tripId, row.id)] = RemoteRow(
        collection: row.collection,
        tripId: row.tripId,
        id: row.id,
        data: Map.unmodifiable(row.data),
      );
    }
    _changes.add(null);
  }

  @override
  Stream<List<RemoteRow>> watchTrip(String tripId) => _watch(
    () => [
      for (final row in _rows.values)
        if (row.tripId == tripId) row,
    ],
  );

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
