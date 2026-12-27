import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/trips/data/trip_providers.dart';
import '../../features/trips/data/trip_remover.dart';
import '../../features/trips/data/trip_repository.dart';
import '../auth/auth_service.dart';
import '../database/app_database.dart';
import '../utils/dates.dart';

/// Cosa succede ai viaggi condivisi quando cambia l'account del telefono.
///
/// - Uscendo dall'account i viaggi condivisi restano, in pausa.
/// - Rientrando con lo stesso account il sincronizzatore riparte e manda
///   quello che è stato fatto nel frattempo.
/// - Con un altro account i viaggi condivisi del primo spariscono dal
///   telefono ([removeTripsOfOtherAccounts]); prima di accedere l'app
///   avvisa ([hasSharedTripsOfOtherAccount]).
/// - Cambiando il nome dell'account si aggiorna la propria riga in
///   `members` di tutti i viaggi condivisi ([updateOwnMemberNames]).
class AccountSwitch {
  AccountSwitch(this._db, {this._remover, this._clock = nowUtc});

  final AppDatabase _db;
  final TripRemover? _remover;
  final DateTime Function() _clock;

  /// Le operazioni una alla volta (come in [SyncEngine]).
  Future<void> _queue = Future.value();

  static String _emailKey(String uid) => 'accountEmail:$uid';

  static String _normalized(String email) => email.trim().toLowerCase();

  /// I viaggi condivisi sul telefono, ancora visibili, con il loro account.
  SimpleSelectStatement<$TripsTable, Trip> _shared() =>
      _db.select(_db.trips)..where(
        (t) =>
            t.sharedAt.isNotNull() &
            t.accountUid.isNotNull() &
            t.deletedAt.isNull() &
            t.remoteRemovedAt.isNull(),
      );

  /// Ricorda l'email dell'account [user], per sapere prima di un accesso se
  /// è lo stesso account (l'uid lo dà Firebase solo dopo).
  Future<void> rememberAccount(AppUser user) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(
          key: _emailKey(user.uid),
          value: _normalized(user.email),
        ),
      );

  /// Se accedendo con [email] (null: un account nuovo) spariranno viaggi
  /// condivisi: ce n'è uno di un account con un'altra email, o di cui non
  /// si conosce l'email.
  Future<bool> hasSharedTripsOfOtherAccount({String? email}) async {
    final uids = {for (final trip in await _shared().get()) trip.accountUid!};
    if (uids.isEmpty) return false;
    if (email == null) return true;
    final wanted = _normalized(email);
    for (final uid in uids) {
      final saved = await (_db.select(
        _db.appSettings,
      )..where((s) => s.key.equals(_emailKey(uid)))).getSingleOrNull();
      if (saved?.value != wanted) return true;
    }
    return false;
  }

  /// Toglie dal telefono i viaggi condivisi con un account diverso da
  /// [uid], come quando si esce dal viaggio: file e documenti personali
  /// compresi; le modifiche non inviate si perdono. I viaggi non condivisi
  /// restano.
  ///
  /// Prima si segnano tolti (`remoteRemovedAt`): così, se il primo account
  /// rientra, il suo sincronizzatore non manda la cancellazione al cloud
  /// (per l'organizzatore sarebbe l'eliminazione per tutti).
  Future<void> removeTripsOfOtherAccounts(String uid) => _serial(() async {
    final trips =
        await (_db.select(_db.trips)..where(
              (t) =>
                  t.accountUid.isNotNull() &
                  t.accountUid.equals(uid).not() &
                  t.remoteRemovedAt.isNull(),
            ))
            .get();
    for (final trip in trips) {
      await (_db.update(_db.trips)..where((t) => t.id.equals(trip.id))).write(
        TripsCompanion(remoteRemovedAt: Value(_clock())),
      );
      if (trip.deletedAt != null) continue;
      final remover = _remover;
      if (remover != null) {
        await remover.remove(trip.id);
      } else {
        await TripRepository(_db).deleteTrip(trip.id);
      }
    }
  });

  /// Scrive il nome di [user] nella sua riga in `members` dei suoi viaggi
  /// condivisi, dove è diverso; il sincronizzatore la manda (i membri si
  /// uniscono nel cloud, quindi resta anche `inviteCode`).
  Future<void> updateOwnMemberNames(AppUser user) => _serial(() async {
    final name = user.displayName.trim();
    if (name.isEmpty) return;
    final tripIds = [
      for (final trip
          in await (_shared()..where((t) => t.accountUid.equals(user.uid)))
              .get())
        trip.id,
    ];
    if (tripIds.isEmpty) return;
    await (_db.update(_db.members)..where(
          (m) =>
              m.id.equals(user.uid) &
              m.tripId.isIn(tripIds) &
              m.deletedAt.isNull() &
              m.displayName.equals(name).not(),
        ))
        .write(
          MembersCompanion(
            displayName: Value(name),
            updatedAt: Value(_clock()),
          ),
        );
  });

  /// Tutto quello che va fatto quando c'è un account (all'avvio, dopo un
  /// accesso, dopo un cambio del nome).
  Future<void> onSignedIn(AppUser user) async {
    await rememberAccount(user);
    await removeTripsOfOtherAccounts(user.uid);
    await updateOwnMemberNames(user);
  }

  Future<void> _serial(Future<void> Function() task) {
    final run = _queue.then((_) => task());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }
}

final accountSwitchProvider = Provider<AccountSwitch>(
  (ref) => AccountSwitch(
    ref.watch(appDatabaseProvider),
    remover: ref.watch(tripRemoverProvider),
  ),
);
