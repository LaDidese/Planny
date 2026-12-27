import 'dart:async';
import 'dart:developer' as developer;

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/trips/data/trip_providers.dart';
import '../auth/auth_providers.dart';
import 'account_switch.dart';
import 'remote_store.dart';
import 'sync_engine.dart';

/// Il cloud. Di base null (Firebase non avviato, come nei test): `main` lo
/// sostituisce con `FirestoreRemoteStore` se l'avvio di Firebase riesce.
final remoteStoreProvider = Provider<RemoteStore?>((ref) => null);

/// Il sincronizzatore dell'account attuale, già avviato.
///
/// C'è solo con un utente e un cloud. Cambia l'account (uscita, accesso
/// con un altro) → il vecchio si ferma (`stop` in `onDispose`) e ne nasce
/// uno nuovo; un cambio del solo nome non lo ricrea.
final syncEngineProvider = Provider<SyncEngine?>((ref) {
  // Con un account (all'avvio, dopo un accesso, dopo un cambio del nome):
  // via i viaggi condivisi di un altro account, nome aggiornato nei propri
  // membri. Anche senza cloud: le righe partiranno quando ci sarà.
  final accounts = ref.watch(accountSwitchProvider);
  ref.listen(currentUserProvider, (_, next) {
    final user = next.value;
    if (user == null) return;
    unawaited(
      accounts.onSignedIn(user).catchError((Object error) {
        developer.log('Cambio di account: $error', name: 'SyncEngine');
      }),
    );
  }, fireImmediately: true);

  final remote = ref.watch(remoteStoreProvider);
  // `select`: si ricrea solo quando cambia l'uid, non il nome o l'email.
  final uid = ref.watch(currentUserProvider.select((user) => user.value?.uid));
  if (remote == null || uid == null) return null;
  final engine = SyncEngine(
    ref.watch(appDatabaseProvider),
    remote,
    accountUid: uid,
    // Il vero TripRemover: un viaggio tolto perde anche i suoi file.
    remover: ref.watch(tripRemoverProvider),
  )..start();
  ref.onDispose(() => unawaited(engine.stop()));
  return engine;
});

/// Come va la sincronizzazione, per l'interfaccia.
///
/// Senza sincronizzatore (nessun account o nessun cloud): `paused` se ci
/// sono viaggi condivisi (le loro modifiche aspettano), altrimenti `idle`.
final syncStatusProvider = StreamProvider<SyncStatus>((ref) {
  final engine = ref.watch(syncEngineProvider);
  if (engine != null) return engine.status;
  final db = ref.watch(appDatabaseProvider);
  final shared = db.select(db.trips)
    ..where(
      (t) =>
          t.sharedAt.isNotNull() &
          t.deletedAt.isNull() &
          t.remoteRemovedAt.isNull(),
    );
  return shared.watch().map(
    (trips) =>
        SyncStatus(state: trips.isEmpty ? SyncState.idle : SyncState.paused),
  );
});
