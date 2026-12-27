import 'package:drift/drift.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/database/app_database.dart';
import '../../../core/sync/remote_store.dart';
import '../../../core/sync/row_codec.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/utils/dates.dart';
import 'invite_code.dart';
import 'members_table.dart';
import 'sharing_service.dart';

export 'sharing_service.dart' show NeedsAccount;

/// Il codice non esiste, è scaduto o non è scritto bene.
class InviteInvalid implements Exception {
  const InviteInvalid();

  @override
  String toString() => 'InviteInvalid';
}

/// Il viaggio del codice è già su questo telefono, con questo account.
class AlreadyMember implements Exception {
  const AlreadyMember();

  @override
  String toString() => 'AlreadyMember';
}

/// Il viaggio è già sul telefono, condiviso con un altro account: passarlo a
/// questo manderebbe le sue modifiche sotto un altro nome.
class TripOfOtherAccount implements Exception {
  const TripOfOtherAccount();

  @override
  String toString() => 'TripOfOtherAccount';
}

/// Quanto si aspetta il viaggio prima di dire "senza rete".
const kJoinTimeout = Duration(seconds: 15);

/// Entra in un viaggio condiviso con il codice di invito.
///
/// Due tempi, perché le regole del cloud lasciano leggere il viaggio solo ai
/// membri: prima si scrive la propria riga in `members` (con il codice),
/// poi si scarica il viaggio.
class JoinService {
  JoinService(
    this._db, {
    this._remote,
    this._engine,
    this._clock = nowUtc,
    this.timeout = kJoinTimeout,
  });

  final AppDatabase _db;
  final RemoteStore? _remote;
  final SyncEngine? _engine;
  final DateTime Function() _clock;
  final Duration timeout;

  /// Restituisce l'ID del viaggio.
  ///
  /// Errori: [InviteInvalid], [AlreadyMember], [TripOfOtherAccount],
  /// [NeedsAccount], [RemoteUnavailable]. Si può ripetere dopo un errore.
  Future<String> join(String code, AppUser user) async {
    final normalized = normalizeInviteCode(code);
    if (!isInviteCode(normalized)) throw const InviteInvalid();
    final remote = _remote;
    final engine = _engine;
    if (remote == null || engine == null) {
      throw const RemoteUnavailable('cloud non disponibile');
    }
    // L'account è cambiato nel frattempo.
    if (engine.accountUid != user.uid) throw const NeedsAccount();

    final invite = await remote.readInvite(normalized);
    if (invite == null || !invite.expiresAt.isAfter(_clock())) {
      throw const InviteInvalid();
    }
    final tripId = invite.tripId;
    await _checkLocal(tripId, user.uid);

    // La scrittura può essere respinta anche se si è già membri nel cloud
    // (tentativo di prima fermato al download, o ingresso da un altro
    // telefono): le regole non lasciano cambiare la propria riga così. Lo
    // dice il download, che ai non membri è negato.
    var written = true;
    try {
      await remote.write([_memberRow(tripId, normalized, user)]);
    } on RemoteRejected {
      written = false;
    }

    final List<RemoteRow> rows;
    try {
      rows = await remote
          .watchTrip(tripId)
          .first
          .timeout(
            timeout,
            onTimeout: () =>
                throw const RemoteUnavailable('viaggio non scaricato'),
          );
    } on RemoteRejected {
      // Codice cambiato o viaggio eliminato nel frattempo.
      throw const InviteInvalid();
    }
    final trip = rows
        .where((r) => r.collection == SyncCollection.trips)
        .firstOrNull;
    if (trip == null || trip.data['deletedAt'] != null) {
      throw const InviteInvalid();
    }
    final isMember = rows.any(
      (r) => r.collection == SyncCollection.members && r.id == user.uid,
    );
    if (!isMember) {
      if (!written) throw const InviteInvalid();
      throw const RemoteUnavailable('viaggio incompleto');
    }

    await engine.applyJoinedTrip(tripId, rows);
    if ((await _liveTrip(tripId))?.accountUid != user.uid) {
      throw const RemoteUnavailable('viaggio non scritto');
    }
    return tripId;
  }

  RemoteRow _memberRow(String tripId, String code, AppUser user) {
    final now = _clock();
    final row = RowCodec.toRemote(
      Member(
        id: user.uid,
        tripId: tripId,
        uid: user.uid,
        displayName: user.displayName.trim(),
        role: MemberRole.participant,
        createdAt: now,
        updatedAt: now,
      ),
    );
    // `inviteCode` serve solo alle regole del cloud: in Drift non c'è.
    return RemoteRow(
      collection: row.collection,
      tripId: row.tripId,
      id: row.id,
      data: {...row.data, 'inviteCode': code},
    );
  }

  /// Prima di scrivere nel cloud: il viaggio sul telefono, se c'è ed è
  /// vivo, non deve essere già di [uid] né di un altro account.
  Future<void> _checkLocal(String tripId, String uid) async {
    final account = (await _liveTrip(tripId))?.accountUid;
    if (account == uid) throw const AlreadyMember();
    if (account != null) throw const TripOfOtherAccount();
  }

  /// Il viaggio sul telefono, non eliminato e non tolto, o null.
  Future<Trip?> _liveTrip(String tripId) =>
      (_db.select(_db.trips)..where(
            (t) =>
                t.id.equals(tripId) &
                t.deletedAt.isNull() &
                t.remoteRemovedAt.isNull(),
          ))
          .getSingleOrNull();
}
