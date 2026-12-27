import 'dart:math';

import 'package:drift/drift.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/database/app_database.dart';
import '../../../core/sync/remote_store.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/utils/dates.dart';
import 'invite_code.dart';
import 'members_table.dart';

/// Serve l'accesso con l'account del viaggio.
class NeedsAccount implements Exception {
  const NeedsAccount();

  @override
  String toString() => 'NeedsAccount';
}

/// Il codice di invito attivo di un viaggio, come lo ricorda il telefono.
typedef Invite = ActiveInvite;

/// Condivide i viaggi, gestisce il codice di invito e toglie i membri.
///
/// Il codice si ricorda in `app_settings` (la copia di questo telefono, che
/// si mostra subito anche offline) e nel cloud in
/// `trips/{tripId}/private/invite`, che legge solo l'organizzatore: il cloud
/// non permette di elencare gli inviti, quindi è così che un altro telefono
/// dello stesso account lo mostra ([refreshInvite]) e lo cancella quando se
/// ne crea un altro.
class SharingService {
  SharingService(
    this._db, {
    this._remote,
    this._engine,
    this._random,
    this._clock = nowUtc,
  });

  final AppDatabase _db;
  final RemoteStore? _remote;
  final SyncEngine? _engine;
  final Random? _random;
  final DateTime Function() _clock;

  static String _key(String tripId) => 'invite:$tripId';

  /// Segna un codice scritto qui ma non ancora confermato dal cloud.
  static const _pending = 'pending';

  /// Condivide il viaggio con l'account [user] (organizzatore), lo invia e
  /// crea il codice di invito.
  ///
  /// Si può ripetere: se un passo fallisce ([RemoteUnavailable],
  /// [RemoteRejected]) lo stato locale resta e si riprende da lì.
  Future<void> share(String tripId, AppUser user) async {
    // Senza cloud non si segna niente: il viaggio resta solo sul telefono.
    final (_, engine) = _cloud(user);
    // Un tentativo di prima respinto (per esempio il viaggio): si riprova.
    engine.retryRejected(tripId);
    await _db.transaction(() async {
      final trip = await _trip(tripId);
      if (trip.sharedAt == null) {
        // Colonne solo locali: `updatedAt` non cambia.
        await (_db.update(_db.trips)..where((t) => t.id.equals(tripId))).write(
          TripsCompanion(
            sharedAt: Value(_clock()),
            accountUid: Value(user.uid),
          ),
        );
        // Solo la prima volta: dopo, una riga può essere già nel cloud senza
        // che `pushedAt` sia stato segnato (app chiusa a metà invio).
        await _signRows(tripId, user.uid);
      } else if (trip.accountUid != user.uid) {
        throw const NeedsAccount();
      }
      await _db
          .into(_db.members)
          .insert(
            MembersCompanion.insert(
              id: Value(user.uid),
              tripId: tripId,
              uid: user.uid,
              displayName: user.displayName.trim(),
              role: MemberRole.organizer,
            ),
            mode: InsertMode.insertOrIgnore,
          );
    });
    await newInvite(tripId, user);
  }

  /// Documenti e spese di prima della condivisione sono di chi condivide:
  /// così gli altri vedono il suo nome. Solo le righe mai inviate, per cui il
  /// primo invio le crea: su una già nel cloud le regole non lasciano
  /// cambiare `addedBy`.
  Future<void> _signRows(String tripId, String uid) async {
    await (_db.update(_db.documents)..where(
          (d) =>
              d.tripId.equals(tripId) &
              d.addedBy.isNull() &
              d.pushedAt.isNull(),
        ))
        .write(DocumentsCompanion(addedBy: Value(uid)));
    await (_db.update(_db.expenses)..where(
          (e) =>
              e.tripId.equals(tripId) &
              e.addedBy.isNull() &
              e.pushedAt.isNull(),
        ))
        .write(ExpensesCompanion(addedBy: Value(uid)));
  }

  /// Crea un codice nuovo e cancella quello di prima. Restituisce il codice.
  Future<String> newInvite(String tripId, AppUser user) async {
    final (remote, engine) = _cloud(user);
    final trip = await _trip(tripId);
    if (trip.sharedAt == null || trip.accountUid != user.uid) {
      throw const NeedsAccount();
    }
    await _push(engine, tripId, user.uid);

    // Il codice di prima: quello ricordato qui e quello attivo nel cloud
    // (diverso se l'ha creato un altro telefono dello stesso account).
    final old = await _read(tripId);
    final active = await remote.readActiveInvite(tripId);
    final stale = {?old?.invite.code, ?active?.code};
    if (stale.isNotEmpty) {
      // Solo quelli che esistono (un tentativo mai arrivato non c'è, e le
      // regole negano di cancellarlo), insieme al codice attivo nel cloud.
      // Se un altro telefono dell'organizzatore ne cancella uno tra la
      // lettura e la scrittura, il batch è respinto (RemoteRejected): basta
      // riprovare "Nuovo codice".
      final existing = [
        for (final code in stale)
          if (await remote.readInvite(code) != null) code,
      ];
      await remote.retireInvites(tripId: tripId, codes: existing);
    }

    final code = newInviteCode(_random);
    final expiresAt = _clock().add(kInviteValidity);
    // Prima si ricorda, poi si scrive: se la risposta del cloud si perde,
    // il prossimo tentativo sa quale codice cancellare.
    await _write(tripId, code, expiresAt, confirmed: false);
    await remote.createInvite(
      code: code,
      tripId: tripId,
      createdBy: user.uid,
      expiresAt: expiresAt,
    );
    await _write(tripId, code, expiresAt, confirmed: true);
    return code;
  }

  /// Legge il codice attivo dal cloud e lo ricorda qui (aprendo la pagina
  /// Membri): così un altro telefono dello stesso organizzatore mostra il
  /// codice giusto. Solo per l'organizzatore del viaggio con l'account del
  /// viaggio; altrimenti non fa niente. Senza codice nel cloud resta quello
  /// ricordato. Errori: [RemoteUnavailable], [RemoteRejected].
  Future<void> refreshInvite(String tripId, AppUser user) async {
    final (remote, _) = _cloud(user);
    final trip =
        await (_db.select(_db.trips)..where(
              (t) =>
                  t.id.equals(tripId) &
                  t.deletedAt.isNull() &
                  t.remoteRemovedAt.isNull(),
            ))
            .getSingleOrNull();
    if (trip == null || trip.sharedAt == null || trip.accountUid != user.uid) {
      return;
    }
    final own =
        await (_db.select(_db.members)..where(
              (m) =>
                  m.tripId.equals(tripId) &
                  m.id.equals(user.uid) &
                  m.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (own?.role != MemberRole.organizer) return;

    final before = await _raw(tripId);
    // Un codice ancora da confermare qui (creazione interrotta): lo
    // sistema il prossimo "Nuovo codice", non una lettura.
    final saved = _decode(before);
    if (saved != null && !saved.confirmed) return;
    final active = await remote.readActiveInvite(tripId);
    if (active == null) return;
    // Nel frattempo questo telefono ha creato un codice: vale quello.
    if (await _raw(tripId) != before) return;
    if (saved != null &&
        saved.invite.code == active.code &&
        saved.invite.expiresAt.isAtSameMomentAs(active.expiresAt)) {
      return;
    }
    await _write(tripId, active.code, active.expiresAt, confirmed: true);
  }

  /// Toglie un altro membro: prima nel cloud, poi qui (cancellazione
  /// morbida). Lancia [StateError] sull'organizzatore.
  Future<void> removeMember(String tripId, String uid) async {
    final remote = _remote;
    if (remote == null) throw const RemoteUnavailable('cloud non disponibile');
    final key = _db.members.tripId.equals(tripId) & _db.members.id.equals(uid);
    final member = await (_db.select(
      _db.members,
    )..where((_) => key)).getSingleOrNull();
    if (member == null) return;
    if (member.role == MemberRole.organizer) {
      throw StateError('L\'organizzatore non si può togliere');
    }
    await remote.deleteMember(tripId, uid);
    final now = _clock();
    // `pushedAt = updatedAt`: la riga non va rimandata al cloud.
    await (_db.update(_db.members)..where((_) => key)).write(
      MembersCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        pushedAt: Value(now),
      ),
    );
  }

  /// Esce dal viaggio condiviso [tripId] (un partecipante; l'organizzatore
  /// non esce: [StateError]).
  ///
  /// Prima si cancella il proprio membro nel cloud (serve la rete: senza,
  /// [RemoteUnavailable] e sul telefono non cambia niente), poi il viaggio
  /// si segna tolto e sparisce dal telefono, file e documenti personali
  /// compresi, senza l'avviso "Non fai più parte di…". Le modifiche non
  /// ancora inviate si perdono. Le righe aggiunte restano agli altri.
  Future<void> leave(String tripId, AppUser user) async {
    final (remote, engine) = _cloud(user);
    final trip = await _trip(tripId);
    if (trip.sharedAt == null || trip.accountUid != user.uid) {
      throw const NeedsAccount();
    }
    final own =
        await (_db.select(_db.members)
              ..where((m) => m.tripId.equals(tripId) & m.id.equals(user.uid)))
            .getSingleOrNull();
    if (own?.role == MemberRole.organizer) {
      throw StateError('L\'organizzatore non esce dal proprio viaggio');
    }
    // Da qui il sincronizzatore sa che l'uscita è nostra: se scopre prima
    // della risposta del cloud di non essere più membri, niente avviso.
    engine.beginLeave(tripId);
    try {
      await remote.deleteMember(tripId, user.uid);
    } on RemoteRejected {
      // Le regole negano di cancellare un membro che non c'è più: si era
      // già fuori (tolti dall'organizzatore o usciti da un altro telefono).
    } catch (_) {
      engine.cancelLeave(tripId);
      rethrow;
    }
    await engine.forgetTrip(tripId);
  }

  /// Il codice confermato del viaggio (anche se scaduto), o null.
  Stream<Invite?> watchInvite(String tripId) =>
      (_db.select(_db.appSettings)..where((s) => s.key.equals(_key(tripId))))
          .watchSingleOrNull()
          .map((row) {
            final saved = _decode(row?.value);
            return saved == null || !saved.confirmed ? null : saved.invite;
          });

  (RemoteStore, SyncEngine) _cloud(AppUser user) {
    final remote = _remote;
    final engine = _engine;
    if (remote == null || engine == null || engine.accountUid != user.uid) {
      throw const RemoteUnavailable('cloud non disponibile');
    }
    return (remote, engine);
  }

  Future<Trip> _trip(String tripId) =>
      (_db.select(_db.trips)..where(
            (t) =>
                t.id.equals(tripId) &
                t.deletedAt.isNull() &
                t.remoteRemovedAt.isNull(),
          ))
          .getSingle();

  /// Invia e controlla che viaggio e organizzatore siano nel cloud: senza,
  /// le regole rifiutano l'invito.
  Future<void> _push(SyncEngine engine, String tripId, String uid) async {
    final result = await engine.pushPending();
    final trip = await _trip(tripId);
    final member =
        await (_db.select(_db.members)
              ..where((m) => m.tripId.equals(tripId) & m.id.equals(uid)))
            .getSingleOrNull();
    if (trip.pushedAt != null && member?.pushedAt != null) return;
    if (result.offline) throw const RemoteUnavailable('viaggio non inviato');
    throw const RemoteRejected('viaggio non inviato');
  }

  Future<({Invite invite, bool confirmed})?> _read(String tripId) async =>
      _decode(await _raw(tripId));

  Future<String?> _raw(String tripId) async => (await (_db.select(
    _db.appSettings,
  )..where((s) => s.key.equals(_key(tripId)))).getSingleOrNull())?.value;

  Future<void> _write(
    String tripId,
    String code,
    DateTime expiresAt, {
    required bool confirmed,
  }) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(
          key: _key(tripId),
          value: [
            code,
            expiresAt.toUtc().toIso8601String(),
            if (!confirmed) _pending,
          ].join('|'),
        ),
      );

  static ({Invite invite, bool confirmed})? _decode(String? value) {
    final parts = value?.split('|');
    if (parts == null || parts.length < 2) return null;
    final expiresAt = DateTime.tryParse(parts[1]);
    if (expiresAt == null) return null;
    return (
      invite: Invite(code: parts[0], expiresAt: expiresAt),
      confirmed: parts.length == 2,
    );
  }
}
