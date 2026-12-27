import 'dart:async';
import 'dart:developer' as developer;

import 'package:drift/drift.dart';

import '../../features/trips/data/trip_remover.dart';
import '../../features/trips/data/trip_repository.dart';
import '../database/app_database.dart';
import '../utils/dates.dart';
import 'remote_store.dart';
import 'removed_trip_notices.dart';
import 'row_codec.dart';
import 'sync_tables.dart';

/// Come sta andando la sincronizzazione.
enum SyncState {
  /// Tutto inviato.
  idle,

  /// Ci sono righe da inviare (o l'invio è in corso).
  pending,

  /// L'ultimo invio non ha trovato la rete.
  offline,

  /// Senza account: le modifiche aspettano (lo decide chi crea il
  /// sincronizzatore, non lui).
  paused,

  /// Il cloud ha respinto alcune righe: restano ferme finché non cambiano.
  error,
}

class SyncStatus {
  const SyncStatus({
    required this.state,
    this.pendingRows = 0,
    this.errorMessage,
  });

  final SyncState state;

  /// Righe ancora da inviare, comprese quelle respinte.
  final int pendingRows;
  final String? errorMessage;

  @override
  String toString() => 'SyncStatus($state, $pendingRows, $errorMessage)';
}

/// Esito di [SyncEngine.pushPending].
class PushResult {
  const PushResult({this.sent = 0, this.rejected = 0, this.offline = false});

  /// Righe scritte nel cloud e confermate.
  final int sent;

  /// Righe respinte dal cloud in questo giro.
  final int rejected;

  /// Il giro si è fermato per mancanza di rete.
  final bool offline;

  @override
  String toString() =>
      'PushResult(sent: $sent, rejected: $rejected, '
      'offline: $offline)';
}

/// Una riga da inviare: le sue colonne di sincronizzazione e la versione
/// per il cloud.
class _Outgoing {
  _Outgoing(this.meta, this.row);

  final SyncMeta meta;
  final RemoteRow row;

  /// Chiave del rifiuto: la stessa riga con lo stesso `updatedAt`.
  String get rejectKey =>
      '${meta.collection.name}/${meta.tripId}/${meta.id}'
      '@${meta.updatedAt.microsecondsSinceEpoch}';
}

/// Una riga arrivata dal cloud, già decodificata.
class _Incoming {
  _Incoming(this.remote, this.row);

  final RemoteRow remote;
  final Insertable<DataClass> row;

  DateTime get updatedAt => (remote.data['updatedAt']! as DateTime).toUtc();
}

/// Il sincronizzatore: manda al cloud le righe cambiate dei viaggi
/// condivisi e scrive in Drift quelle arrivate. Vince la riga con
/// `updatedAt` più recente; a parità resta quella del telefono.
///
/// Lavora solo sui viaggi "attivi": condivisi (`sharedAt`), con
/// `accountUid` uguale all'account e non tolti (`remoteRemovedAt`).
///
/// Le operazioni sul database passano una alla volta da una coda (come una
/// sezione critica in C): invio e ricezione non si intrecciano.
class SyncEngine {
  SyncEngine(
    this._db,
    this._remote, {
    required this.accountUid,
    this._remover,
    this.debounce = const Duration(seconds: 2),
    this.restoreTimeout = const Duration(seconds: 15),
    this._clock = nowUtc,
  }) : _tables = SyncTables(_db);

  final AppDatabase _db;
  final RemoteStore _remote;
  final String accountUid;

  /// Ritardo con cui [start] raggruppa le modifiche locali prima di inviare.
  final Duration debounce;

  /// Quanto si aspetta un viaggio da scaricare (vedi [_restoreMissing]).
  final Duration restoreTimeout;

  /// Toglie un viaggio dal telefono con i suoi file. Senza, si cancella solo
  /// nel database (`TripRepository.deleteTrip`).
  final TripRemover? _remover;

  /// Chi toglie i viaggi dal telefono (lo controllano i test dei provider).
  TripRemover? get remover => _remover;
  final DateTime Function() _clock;
  final SyncTables _tables;

  /// Righe respinte, che non si riprovano finché non cambiano. Solo in
  /// memoria: dopo un riavvio dell'app si riprovano una volta.
  final _rejected = <String>{};
  String? _lastRejection;

  /// Righe del cloud non leggibili e saltate (vedi [applyRemote]).
  int get unreadableRows => _unreadable;
  int _unreadable = 0;

  Future<void> _queue = Future.value();
  SyncStatus _status = const SyncStatus(state: SyncState.idle);
  final _statusController = StreamController<SyncStatus>.broadcast();

  bool _started = false;
  Timer? _timer;
  final _subscriptions = <StreamSubscription<Object?>>[];
  final _tripSubscriptions = <String, StreamSubscription<List<RemoteRow>>>{};

  // Rimozione di un viaggio (vedi [_removeMissing]). Gli eventi si
  // ordinano con un contatore in memoria, non con l'orologio: ogni evento
  // prende il numero successivo.
  int _seq = 0;

  /// Quando è stato confermato il proprio membro di ogni viaggio, in questa
  /// sessione (invio riuscito o riga arrivata dal cloud).
  final _ownMemberMark = <String, int>{};

  /// Ultimo elenco di `watchMyTripIds` e quando è arrivato.
  Set<String>? _latestTripIds;
  int _latestTripIdsSeq = 0;

  /// Ultima lettura negata (`RemoteRejected`) di `watchTrip` per viaggio.
  final _deniedAt = <String, int>{};

  /// Viaggi da cui l'utente sta uscendo (vedi [beginLeave]).
  final _leaving = <String>{};

  /// Lo stato attuale, poi ogni cambiamento; finisce con [stop].
  Stream<SyncStatus> get status => Stream.multi((controller) {
    controller.add(_status);
    if (_statusController.isClosed) {
      controller.close();
      return;
    }
    final subscription = _statusController.stream.listen(
      controller.add,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
  });

  // ------------------------------------------------------------------ invio

  /// Invia le righe da inviare dei viaggi attivi, a gruppi di
  /// [kMaxRowsPerWrite] (alla prima condivisione prima viaggio e proprio
  /// membro da soli, vedi [_chunks]); `pushedAt` si scrive solo dopo la
  /// conferma.
  ///
  /// Un gruppo respinto si riprova riga per riga; le righe respinte si
  /// segnano e non ripartono finché non cambiano. Senza rete si ferma e
  /// restituisce `offline`.
  Future<PushResult> pushPending() => _serial(() async {
    final trips = await _pendingByTrip();
    final waiting = trips.expand((rows) => rows).length;
    if (waiting > 0) {
      _emit(SyncStatus(state: SyncState.pending, pendingRows: waiting));
    }

    var sent = 0;
    var rejected = 0;
    var offline = false;
    final pushedTrips = <String>{};
    tripLoop:
    for (final rows in trips) {
      final toSend = [
        for (final row in rows)
          if (!_rejected.contains(row.rejectKey)) row,
      ];
      for (final chunk in _chunks(toSend)) {
        final outcome = await _send(chunk);
        if (outcome.sent > 0) pushedTrips.add(rows.first.meta.tripId);
        sent += outcome.sent;
        rejected += outcome.rejected;
        if (outcome.offline) {
          offline = true;
          break tripLoop;
        }
        // Viaggio o proprio membro respinti: le altre righe lo sarebbero
        // tutte (le regole vogliono il viaggio e il membro già nel cloud).
        // Non partono e non si segnano respinte: si riprovano al prossimo
        // giro, per esempio dopo una nuova condivisione.
        if (outcome.sent < chunk.length && chunk.any(_isHead)) {
          continue tripLoop;
        }
      }
    }

    await _updateStatus(offline: offline);
    // Un ascolto negato prima che il viaggio esistesse nel cloud (prima
    // condivisione) si riapre dopo un invio riuscito.
    if (_started && pushedTrips.isNotEmpty) {
      for (final trip in await _activeTrips().get()) {
        if (trip.deletedAt == null && pushedTrips.contains(trip.id)) {
          _watchTrip(trip.id);
        }
      }
    }
    return PushResult(sent: sent, rejected: rejected, offline: offline);
  });

  /// Le righe respinte di [tripId] si riprovano al prossimo invio (per
  /// esempio dopo un nuovo "Condividi", quando il viaggio era stato
  /// respinto): senza, resterebbero ferme fino al riavvio dell'app.
  void retryRejected(String tripId) =>
      _rejected.removeWhere((key) => key.split('/')[1] == tripId);

  /// Quante righe aspettano di partire (comprese le respinte).
  Future<int> pendingRows() async =>
      (await _pendingByTrip()).expand((rows) => rows).length;

  /// Scrive [chunk]; se il cloud lo respinge riprova a pezzi più piccoli.
  Future<PushResult> _send(List<_Outgoing> chunk) async {
    try {
      await _remote.write([for (final row in chunk) row.row]);
      await _markPushed(chunk);
      return PushResult(sent: chunk.length);
    } on RemoteUnavailable {
      return const PushResult(offline: true);
    } on RemoteRejected catch (error) {
      _lastRejection = error.message;
      if (chunk.length == 1) {
        _rejected.add(chunk.single.rejectKey);
        return const PushResult(rejected: 1);
      }
    }
    // Riga per riga; il viaggio e il proprio membro restano insieme, perché
    // le regole vogliono l'organizzatore nella stessa scrittura del viaggio.
    var sent = 0;
    var rejected = 0;
    for (final unit in _units(chunk)) {
      try {
        await _remote.write([for (final row in unit) row.row]);
        await _markPushed(unit);
        sent += unit.length;
      } on RemoteUnavailable {
        return PushResult(sent: sent, rejected: rejected, offline: true);
      } on RemoteRejected catch (error) {
        _lastRejection = error.message;
        _rejected.addAll(unit.map((row) => row.rejectKey));
        rejected += unit.length;
      }
    }
    return PushResult(sent: sent, rejected: rejected);
  }

  /// Le scritture di un viaggio, al massimo [kMaxRowsPerWrite] righe
  /// ciascuna.
  ///
  /// Se il viaggio o il proprio membro non sono mai partiti (prima
  /// condivisione, ingresso con un codice), vanno da soli nella prima
  /// scrittura e le altre righe dopo: le regole controllano le righe con
  /// `exists`/`get`, che vedono il cloud *prima* della scrittura, quindi un
  /// gruppo con viaggio, membro e righe insieme sarebbe sempre respinto
  /// (vedi il test "prima condivisione" in test/firestore_rules).
  List<List<_Outgoing>> _chunks(List<_Outgoing> rows) {
    final head = rows.where(_isHead).toList();
    final rest = head.isEmpty
        ? rows
        : rows.where((row) => !_isHead(row)).toList();
    return [
      if (head.isNotEmpty) head,
      for (var start = 0; start < rest.length; start += kMaxRowsPerWrite)
        rest.sublist(
          start,
          start + kMaxRowsPerWrite > rest.length
              ? rest.length
              : start + kMaxRowsPerWrite,
        ),
    ];
  }

  /// Il viaggio o il proprio membro mai partiti (vedi [_chunks]).
  bool _isHead(_Outgoing row) =>
      row.meta.pushedAt == null &&
      (row.meta.collection == SyncCollection.trips ||
          (row.meta.collection == SyncCollection.members &&
              row.meta.id == accountUid));

  List<List<_Outgoing>> _units(List<_Outgoing> chunk) {
    bool isTrip(_Outgoing row) => row.meta.collection == SyncCollection.trips;
    bool isOwnMember(_Outgoing row) =>
        row.meta.collection == SyncCollection.members &&
        row.meta.id == accountUid;
    final tripRow = chunk.where(isTrip).firstOrNull;
    final ownMember = chunk.where(isOwnMember).firstOrNull;
    final together = tripRow != null && ownMember != null;
    return [
      if (together) [tripRow, ownMember],
      for (final row in chunk)
        if (!together || (row != tripRow && row != ownMember)) [row],
    ];
  }

  Future<void> _markPushed(List<_Outgoing> rows) async {
    await _db.transaction(() async {
      for (final row in rows) {
        await _tables.markPushed(row.meta, row.meta.updatedAt);
      }
    });
    for (final row in rows) {
      _markOwnMember(row.meta.collection, row.meta.tripId, row.meta.id);
    }
  }

  void _markOwnMember(SyncCollection collection, String tripId, String id) {
    if (collection == SyncCollection.members && id == accountUid) {
      _ownMemberMark[tripId] = ++_seq;
    }
  }

  /// Le righe da inviare, un elenco per viaggio, nell'ordine d'invio:
  /// viaggio, proprio membro (l'unico che parte), poi il resto.
  Future<List<List<_Outgoing>>> _pendingByTrip() async {
    final result = <List<_Outgoing>>[];
    for (final trip in await _activeTrips().get()) {
      final rows = <_Outgoing>[];
      if (trip.deletedAt != null) {
        // Eliminato dall'organizzatore: parte solo la riga del viaggio.
        final out = _outgoing(trip);
        if (out != null) rows.add(out);
      } else {
        for (final collection in SyncTables.order) {
          for (final row in await _tables.rowsOf(collection, trip.id)) {
            final out = _outgoing(row);
            if (out != null) rows.add(out);
          }
        }
      }
      if (rows.isNotEmpty) result.add(rows);
    }
    return result;
  }

  /// La versione per il cloud di [row], o null se non va inviata.
  _Outgoing? _outgoing(DataClass row) {
    final meta = syncMeta(row);
    if (!isPending(meta)) return null;
    // Ognuno scrive solo il proprio membro (così vogliono le regole): le
    // righe degli altri non partono mai, nemmeno per rimandarle.
    if (row is Member && row.id != accountUid) return null;
    if (row is Document && !row.shared) {
      // Personale: non parte mai, a meno che fosse comune (già inviato):
      // allora parte la sua "lapide", senza titolo né file.
      if (row.pushedAt == null) return null;
      return _Outgoing(
        meta,
        RemoteRow(
          collection: SyncCollection.documents,
          tripId: row.tripId,
          id: row.id,
          data: {
            'id': row.id,
            'tripId': row.tripId,
            'shared': false,
            'deletedAt': row.updatedAt.toUtc(),
            'updatedAt': row.updatedAt.toUtc(),
            'createdAt': row.createdAt.toUtc(),
            'addedBy': row.addedBy,
          },
        ),
      );
    }
    return _Outgoing(meta, RowCodec.toRemote(row));
  }

  SimpleSelectStatement<$TripsTable, Trip> _activeTrips() =>
      _db.select(_db.trips)..where(
        (t) =>
            t.sharedAt.isNotNull() &
            t.accountUid.equals(accountUid) &
            t.remoteRemovedAt.isNull(),
      );

  Future<void> _updateStatus({required bool offline}) async {
    final remaining = [for (final rows in await _pendingByTrip()) ...rows];
    final keys = {for (final row in remaining) row.rejectKey};
    // Le righe cambiate o inviate escono dall'elenco dei rifiuti.
    _rejected.retainAll(keys);
    if (_rejected.isNotEmpty) {
      _emit(
        SyncStatus(
          state: SyncState.error,
          pendingRows: remaining.length,
          errorMessage:
              '${_rejected.length} modifiche respinte dal cloud'
              '${_lastRejection == null ? '' : ': $_lastRejection'}',
        ),
      );
    } else if (offline) {
      _emit(
        SyncStatus(state: SyncState.offline, pendingRows: remaining.length),
      );
    } else {
      _emit(
        SyncStatus(
          state: remaining.isEmpty ? SyncState.idle : SyncState.pending,
          pendingRows: remaining.length,
        ),
      );
    }
  }

  // ------------------------------------------------------------- ricezione

  /// Scrive in Drift le righe arrivate dal cloud.
  ///
  /// - Una riga si scrive se manca o se il suo `updatedAt` è più recente
  ///   di quello locale, sempre con `pushedAt = updatedAt` (non si rimanda).
  ///   A parità resta quella locale.
  /// - Se il cloud ha una versione più vecchia di una riga già inviata, la
  ///   riga si rimanda: un altro telefono l'ha sovrascritta con dati vecchi.
  /// - La lapide di un documento che il telefono non ha si ignora.
  /// - Una riga non leggibile si salta (conta in [unreadableRows]).
  /// - Quando [rows] contiene la riga di un viaggio, vale come l'elenco
  ///   completo del viaggio (come `RemoteStore.watchTrip`): se il viaggio è
  ///   eliminato o se manca il proprio membro, il viaggio si segna tolto
  ///   (`remoteRemovedAt`) e si toglie dal telefono.
  /// - Righe di viaggi tolti, eliminati qui o di un altro account si
  ///   ignorano.
  Future<void> applyRemote(List<RemoteRow> rows) =>
      _serial(() => _applyRows(rows));

  /// Scrive il viaggio [tripId] appena scaricato perché ci si è entrati con
  /// un codice ([rows] è l'elenco completo, con il proprio membro).
  ///
  /// Una copia tolta o cancellata (si rientra dopo essere usciti) prima si
  /// butta del tutto: le sue righe hanno l'`updatedAt` della cancellazione,
  /// più recente di quello del cloud, quindi con "vince la più recente"
  /// resterebbero cancellate, e poi partirebbero come cancellazioni.
  /// Una copia viva di un altro account non si tocca (come [applyRemote]).
  Future<void> applyJoinedTrip(String tripId, List<RemoteRow> rows) =>
      _serial(() async {
        final local = await _localTrip(tripId);
        if (local != null &&
            (local.remoteRemovedAt != null || local.deletedAt != null)) {
          // Rimozione rimasta a metà: prima si tolgono i file.
          if (local.deletedAt == null) await _deleteLocally(tripId);
          await _purge(tripId);
        }
        await _applyDownloaded(tripId, rows);
      });

  /// Scrive un viaggio scaricato per intero ([applyJoinedTrip] e
  /// [_restoreMissing]).
  Future<void> _applyDownloaded(String tripId, List<RemoteRow> rows) async {
    // Un rifiuto di lettura di prima dell'ingresso non conta più, né
    // l'avviso "Non fai più parte di…" non ancora mostrato.
    _deniedAt.remove(tripId);
    await clearRemovedTripNotice(_db, tripId);
    await _applyRows(rows);
    _ownMemberMark[tripId] = ++_seq;
  }

  Future<Trip?> _localTrip(String tripId) => (_db.select(
    _db.trips,
  )..where((t) => t.id.equals(tripId))).getSingleOrNull();

  /// Viaggi già scaricati da [_restoreMissing], o da non riprovare, in
  /// questa sessione.
  final _restoreTried = <String>{};

  /// Viaggi tolti dal telefono da questo sincronizzatore (uscita, rimozione,
  /// eliminazione da parte di un altro): in questa sessione non tornano mai,
  /// nemmeno con una lettura del cloud arrivata prima della cancellazione.
  final _removedHere = <String>{};

  /// Scarica i viaggi dell'account che il cloud elenca, come entrando con un
  /// codice, quando sul telefono:
  /// - mancano del tutto (telefono nuovo, app reinstallata);
  /// - oppure sono segnati tolti (`remoteRemovedAt`) ma con questo stesso
  ///   account (per esempio tolti da un cambio di account A → X → A) e il
  ///   cloud conferma adesso che si è membri: elencati, letti senza rifiuto,
  ///   viaggio non eliminato e proprio membro presente. La copia tolta si
  ///   butta prima (come [applyJoinedTrip]).
  ///
  /// Mai un viaggio eliminato qui dall'utente (`deletedAt` senza
  /// `remoteRemovedAt`, o precedente: la cancellazione aspettava di
  /// partire), di un altro account, tolto in questa sessione o da cui si
  /// sta uscendo.
  Future<void> _restoreMissing(Set<String> ids) async {
    for (final tripId in ids) {
      if (!_started || _restoreTried.contains(tripId)) continue;
      if (!_restorable(await _localTrip(tripId), tripId)) continue;
      _restoreTried.add(tripId);
      final List<RemoteRow> rows;
      try {
        rows = await _remote.watchTrip(tripId).first.timeout(restoreTimeout);
      } on RemoteRejected {
        continue; // non leggibile: non si riprova in questa sessione
      } catch (error) {
        // Senza rete: si riprova al prossimo elenco.
        _restoreTried.remove(tripId);
        developer.log('Viaggio non scaricato: $error', name: 'SyncEngine');
        continue;
      }
      if (!_confirmsMembership(tripId, rows)) continue;
      await _serial(() async {
        // Nel frattempo il viaggio può essere arrivato (ingresso con un
        // codice) o essere stato tolto: si ricontrolla.
        final local = await _localTrip(tripId);
        if (!_started || !_restorable(local, tripId)) return;
        if (local != null) {
          if (local.deletedAt == null) await _deleteLocally(tripId);
          await _purge(tripId);
        }
        await _applyDownloaded(tripId, rows);
      });
    }
  }

  bool _restorable(Trip? local, String tripId) {
    if (_removedHere.contains(tripId) || _leaving.contains(tripId)) {
      return false;
    }
    if (local == null) return true;
    final removedAt = local.remoteRemovedAt;
    if (removedAt == null || local.accountUid != accountUid) return false;
    // Le due rimozioni (questo sincronizzatore e il cambio di account)
    // segnano prima `remoteRemovedAt` e poi cancellano: un `deletedAt` di
    // prima è un'eliminazione dell'utente (mai partita), non si annulla.
    final deletedAt = local.deletedAt;
    return deletedAt == null || !deletedAt.isBefore(removedAt);
  }

  /// L'elenco completo del viaggio dice che si è membri adesso.
  bool _confirmsMembership(String tripId, List<RemoteRow> rows) {
    final trip = rows
        .where((r) => r.collection == SyncCollection.trips && r.id == tripId)
        .firstOrNull;
    if (trip == null || trip.data['deletedAt'] != null) return false;
    return rows.any(
      (r) =>
          r.collection == SyncCollection.members &&
          r.id == accountUid &&
          r.data['deletedAt'] == null,
    );
  }

  /// Cancella davvero le righe di un viaggio già tolto dal telefono (le
  /// voci prima del viaggio).
  Future<void> _purge(String tripId) => _db.transaction(() async {
    for (final collection in SyncTables.order.reversed) {
      await _tables.deleteTrip(collection, tripId);
    }
  });

  Future<void> _applyRows(List<RemoteRow> rows) async {
    final byTrip = <String, List<_Incoming>>{};
    for (final remote in rows) {
      try {
        final row = RowCodec.fromRemote(remote);
        (byTrip[remote.tripId] ??= []).add(_Incoming(remote, row));
      } on FormatException catch (error) {
        _skip(error);
      }
    }
    for (final MapEntry(key: tripId, value: incoming) in byTrip.entries) {
      incoming.sort(
        (x, y) =>
            SyncTables.order.indexOf(x.remote.collection) -
            SyncTables.order.indexOf(y.remote.collection),
      );
      await _applyTrip(tripId, incoming);
    }
  }

  Future<void> _applyTrip(String tripId, List<_Incoming> incoming) async {
    final local = await (_db.select(
      _db.trips,
    )..where((t) => t.id.equals(tripId))).getSingleOrNull();
    if (local != null &&
        (local.accountUid != accountUid ||
            local.remoteRemovedAt != null ||
            local.deletedAt != null)) {
      return;
    }

    final tripRow = incoming
        .where((i) => i.remote.collection == SyncCollection.trips)
        .firstOrNull;
    if (tripRow != null) {
      final deleted = tripRow.remote.data['deletedAt'] != null;
      final members = incoming.where(
        (i) => i.remote.collection == SyncCollection.members,
      );
      final member = members.any(
        (i) => i.remote.id == accountUid && i.remote.data['deletedAt'] == null,
      );
      // Senza nessun membro l'elenco non è completo: non si toglie niente
      // (togliere cancella anche i file, non si torna indietro).
      final removed = members.isNotEmpty && !member;
      if (deleted || removed) {
        if (local != null) await _removeLocally(tripId);
        return;
      }
      // Elenco parziale di un viaggio nuovo: non si sa se si è membri.
      if (!member && local == null) return;
    } else if (local == null) {
      return; // righe di un viaggio che il telefono non ha
    }

    await _db.transaction(() async {
      for (final row in incoming) {
        await _applyRow(row);
      }
      final present = {
        for (final i in incoming)
          if (i.remote.collection == SyncCollection.members) i.remote.id,
      };
      // Solo con l'elenco completo (riga del viaggio) e con il proprio
      // membro dentro: un elenco senza membri non è affidabile.
      if (tripRow != null && present.contains(accountUid)) {
        await _dropMissingMembers(tripId, present);
      }
    });
  }

  /// Un membro uscito o tolto non ha più il suo documento nel cloud (si
  /// cancella davvero, e le regole non lasciano scrivere i membri degli
  /// altri): con l'elenco completo del viaggio, gli altri membri che non ci
  /// sono più si cancellano qui, senza rimandarli (`pushedAt = updatedAt`).
  /// Il proprio membro no: la propria uscita la gestisce [_applyTrip].
  Future<void> _dropMissingMembers(String tripId, Set<String> present) async {
    final now = _clock();
    await (_db.update(_db.members)..where(
          (m) =>
              m.tripId.equals(tripId) &
              m.deletedAt.isNull() &
              m.id.equals(accountUid).not() &
              m.id.isNotIn(present),
        ))
        .write(
          MembersCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
            pushedAt: Value(now),
          ),
        );
  }

  Future<void> _applyRow(_Incoming incoming) async {
    final remote = incoming.remote;
    final existing = await _tables.find(
      remote.collection,
      remote.tripId,
      remote.id,
    );
    if (existing == null) {
      if (remote.collection == SyncCollection.documents &&
          remote.data['shared'] != true) {
        return; // lapide di un documento mai visto
      }
      var row = incoming.row;
      if (row is TripsCompanion) {
        // Un viaggio arrivato dal cloud è condiviso con questo account.
        row = row.copyWith(
          sharedAt: Value(_clock()),
          accountUid: Value(accountUid),
        );
      }
      try {
        await _tables.insert(row, remote.collection);
        _markOwnMember(remote.collection, remote.tripId, remote.id);
      } on InvalidDataException catch (error) {
        _skip(error);
      }
      return;
    }

    final meta = syncMeta(existing);
    // Solo un documento personale vivo (o cancellato qui e non ancora
    // inviato): una lapide arrivata da un altro telefono dello stesso
    // account non lo è, e il documento tornato comune deve arrivare.
    if (existing is Document &&
        !existing.shared &&
        existing.addedBy == accountUid &&
        (existing.deletedAt == null || isPending(meta)) &&
        remote.data['shared'] == true) {
      await _keepPersonal(existing, incoming.updatedAt);
      return;
    }
    if (incoming.updatedAt.isAfter(meta.updatedAt)) {
      // Come per l'inserimento: una riga che il database non accetta si
      // salta, senza fermare le altre del viaggio.
      try {
        await _tables.update(
          remote.collection,
          remote.tripId,
          remote.id,
          incoming.row,
        );
        _markOwnMember(remote.collection, remote.tripId, remote.id);
      } on InvalidDataException catch (error) {
        _skip(error);
      }
    } else if (incoming.updatedAt.isBefore(meta.updatedAt) &&
        !isPending(meta)) {
      await _tables.markPushed(meta, kResendPushedAt);
    }
  }

  /// Un proprio documento reso personale resta personale anche se arriva
  /// una versione comune (per esempio un altro ne ha cambiato il titolo
  /// prima di ricevere la lapide): non si scrive, e la lapide riparte con un
  /// `updatedAt` più recente di quella arrivata, così vince sugli altri
  /// telefoni.
  Future<void> _keepPersonal(Document local, DateTime incoming) async {
    var updatedAt = local.updatedAt.toUtc();
    if (!updatedAt.isAfter(incoming)) {
      final now = _clock();
      final next = incoming.add(const Duration(milliseconds: 1));
      updatedAt = now.isAfter(next) ? now : next;
    }
    // `pushedAt` diverso da `updatedAt`: la lapide parte al prossimo invio
    // (anche se il telefono non l'aveva mai mandata).
    final pushedAt = local.pushedAt ?? kResendPushedAt;
    await (_db.update(_db.documents)
          ..where((d) => d.tripId.equals(local.tripId) & d.id.equals(local.id)))
        .write(
          DocumentsCompanion(
            updatedAt: Value(updatedAt),
            pushedAt: Value(
              pushedAt.isAtSameMomentAs(updatedAt) ? kResendPushedAt : pushedAt,
            ),
          ),
        );
  }

  /// Toglie dal telefono il viaggio da cui si è usciti
  /// (`SharingService.leave`, dopo la cancellazione del proprio membro nel
  /// cloud): come quando lo toglie un altro, ma senza l'avviso "Non fai più
  /// parte di…". Passa dalla coda, quindi non si intreccia con un invio, e
  /// dopo nessuna riga del viaggio parte più.
  ///
  /// Toglie anche un avviso già scritto: se l'elenco dei viaggi e il
  /// rifiuto della lettura sono arrivati prima della risposta del cloud, il
  /// viaggio può essere già stato tolto "da un altro".
  Future<void> forgetTrip(String tripId) => _serial(() async {
    await _removeLocally(tripId, notify: false);
    await clearRemovedTripNotice(_db, tripId);
    _leaving.remove(tripId);
  });

  /// Si sta uscendo da [tripId] (prima di cancellare il proprio membro nel
  /// cloud): se nel frattempo il sincronizzatore scopre di non essere più
  /// membro, toglie il viaggio senza l'avviso "Non fai più parte di…".
  void beginLeave(String tripId) => _leaving.add(tripId);

  /// L'uscita non è riuscita: un'eventuale rimozione dopo torna ad avvisare.
  void cancelLeave(String tripId) => _leaving.remove(tripId);

  /// Il viaggio è stato tolto o eliminato da un altro: da ora il
  /// sincronizzatore lo ignora (prima si segna, poi si cancella, così
  /// nessuna riga riparte) e sparisce dal telefono. Con [notify] resta
  /// l'avviso per l'elenco (vedi `removed_trip_notices.dart`), scritto
  /// insieme al segno.
  Future<void> _removeLocally(String tripId, {bool notify = true}) async {
    _removedHere.add(tripId);
    await _db.transaction(() async {
      final trip = await (_db.select(
        _db.trips,
      )..where((t) => t.id.equals(tripId))).getSingleOrNull();
      if (trip == null) return;
      await (_db.update(_db.trips)..where((t) => t.id.equals(tripId))).write(
        TripsCompanion(remoteRemovedAt: Value(_clock())),
      );
      if (notify && !_leaving.contains(tripId)) {
        await addRemovedTripNotice(_db, tripId, trip.title);
      }
    });
    await _deleteLocally(tripId);
  }

  Future<void> _deleteLocally(String tripId) async {
    final remover = _remover;
    if (remover != null) {
      await remover.remove(tripId);
    } else {
      await TripRepository(_db).deleteTrip(tripId);
    }
  }

  void _skip(Object error) {
    _unreadable++;
    developer.log('Riga saltata: $error', name: 'SyncEngine');
  }

  // ------------------------------------------------------- avvio e arresto

  /// Ascolta i viaggi attivi nel cloud e le tabelle di Drift: le righe
  /// arrivate si scrivono, le modifiche locali partono dopo [debounce].
  ///
  /// Segue anche l'elenco dei propri viaggi nel cloud
  /// (`RemoteStore.watchMyTripIds`): chi viene tolto da un viaggio non può
  /// più leggerlo (le regole negano `watchTrip`), quindi lo scopre da lì.
  /// All'avvio finisce le rimozioni rimaste a metà.
  void start() {
    if (_started) return;
    _started = true;
    _quietly(_finishRemovals());
    _subscriptions
      ..add(_activeTrips().watch().listen(_watchTrips))
      ..add(
        _remote.watchMyTripIds(accountUid).listen(
          (ids) {
            _latestTripIds = ids.toSet();
            _latestTripIdsSeq = ++_seq;
            _quietly(_removeMissing());
            _quietly(_restoreMissing(_latestTripIds!));
          },
          onError: (Object error) => developer.log(
            'Elenco dei viaggi non disponibile: $error',
            name: 'SyncEngine',
          ),
        ),
      )
      ..add(
        _db
            .tableUpdates(TableUpdateQuery.onAllTables(_tables.all))
            .listen((_) => _schedulePush()),
      );
    _schedulePush();
  }

  /// Toglie i viaggi attivi da cui l'account è stato tolto. Servono due
  /// conferme, tutte e due arrivate *dopo* la conferma del proprio membro
  /// (così un elenco vecchio o incompleto, per esempio dalla copia offline
  /// di Firestore, o il rifiuto di un ascolto aperto prima della
  /// condivisione, non tolgono niente):
  /// 1. il viaggio manca dall'ultimo elenco di `watchMyTripIds`;
  /// 2. `watchTrip` del viaggio è stato negato (`RemoteRejected`).
  ///
  /// Senza il proprio membro confermato (viaggio che si sta condividendo)
  /// non si toglie mai. Un viaggio eliminato dall'organizzatore resta
  /// nell'elenco e si scopre dalla sua riga (vedi [applyRemote]).
  Future<void> _removeMissing() => _serial(() async {
    final latest = _latestTripIds;
    if (latest == null) return;
    final trips = await (_activeTrips()..where((t) => t.deletedAt.isNull()))
        .get();
    for (final trip in trips) {
      if (latest.contains(trip.id)) continue;
      var mark = _ownMemberMark[trip.id];
      if (mark == null) {
        // Confermato in una sessione precedente: prima di ogni evento.
        final own =
            await (_db.select(_db.members)..where(
                  (m) => m.tripId.equals(trip.id) & m.id.equals(accountUid),
                ))
                .getSingleOrNull();
        if (own?.pushedAt == null) continue;
        mark = 0;
      }
      final listed = _latestTripIdsSeq > mark;
      final denied = (_deniedAt[trip.id] ?? -1) > mark;
      if (listed && denied) await _removeLocally(trip.id);
    }
  });

  /// Viaggi segnati come tolti ma ancora sul telefono (app chiusa tra il
  /// segno e la cancellazione): si finisce di toglierli.
  Future<void> _finishRemovals() => _serial(() async {
    final trips =
        await (_db.select(_db.trips)..where(
              (t) => t.remoteRemovedAt.isNotNull() & t.deletedAt.isNull(),
            ))
            .get();
    for (final trip in trips) {
      await _deleteLocally(trip.id);
    }
  });

  /// Ferma ascolti e timer e aspetta il lavoro in corso.
  Future<void> stop() async {
    _started = false;
    _timer?.cancel();
    _timer = null;
    for (final subscription in [
      ..._subscriptions,
      ..._tripSubscriptions.values,
    ]) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    _tripSubscriptions.clear();
    await _queue;
    if (!_statusController.isClosed) await _statusController.close();
  }

  void _watchTrips(List<Trip> trips) {
    if (!_started) return;
    // Un viaggio eliminato qui non riceve più niente.
    final ids = {
      for (final trip in trips)
        if (trip.deletedAt == null) trip.id,
    };
    for (final id in _tripSubscriptions.keys.toList()) {
      if (!ids.contains(id)) unawaited(_tripSubscriptions.remove(id)!.cancel());
    }
    ids.forEach(_watchTrip);
  }

  /// Apre l'ascolto di [tripId] se non c'è. Un ascolto finito (errore o
  /// chiusura) esce dall'elenco e si riapre al prossimo cambio dei viaggi o
  /// dopo un invio riuscito: niente tentativi a ripetizione.
  void _watchTrip(String tripId) {
    if (!_started || _tripSubscriptions.containsKey(tripId)) return;
    late final StreamSubscription<List<RemoteRow>> subscription;
    void drop() {
      if (_tripSubscriptions[tripId] == subscription) {
        _tripSubscriptions.remove(tripId);
      }
      unawaited(subscription.cancel());
    }

    subscription = _remote
        .watchTrip(tripId)
        .listen(
          (rows) {
            // Di nuovo leggibile (per esempio si è rientrati): un rifiuto
            // di prima non conta più.
            _deniedAt.remove(tripId);
            _quietly(applyRemote(rows));
          },
          onError: (Object error) {
            developer.log('Ascolto fallito: $error', name: 'SyncEngine');
            drop();
            if (error is RemoteRejected) {
              _deniedAt[tripId] = ++_seq;
              _quietly(_removeMissing());
            }
          },
          onDone: drop,
        );
    _tripSubscriptions[tripId] = subscription;
  }

  void _schedulePush() {
    if (!_started) return;
    _timer?.cancel();
    _timer = Timer(debounce, () {
      if (_started) _quietly(pushPending());
    });
  }

  /// Gli errori del lavoro in sottofondo finiscono nel log, non nell'app.
  void _quietly(Future<Object?> work) {
    unawaited(
      work.then<void>(
        (_) {},
        onError: (Object error) =>
            developer.log('Sincronizzazione: $error', name: 'SyncEngine'),
      ),
    );
  }

  Future<T> _serial<T>(Future<T> Function() task) {
    final run = _queue.then((_) => task());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  void _emit(SyncStatus status) {
    _status = status;
    if (!_statusController.isClosed) _statusController.add(status);
  }
}
