import 'dart:developer' as developer;

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/sync/removed_trip_notices.dart';
import '../../../core/sync/sync_providers.dart';
import '../../trips/data/trip_providers.dart';
import 'join_service.dart';
import 'members_table.dart';
import 'sharing_service.dart';

final sharingServiceProvider = Provider<SharingService>(
  (ref) => SharingService(
    ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteStoreProvider),
    engine: ref.watch(syncEngineProvider),
  ),
);

/// I viaggi condivisi in cui l'account del viaggio è un partecipante (non
/// l'organizzatore): hanno "Esci dal viaggio" al posto di "Elimina viaggio".
final participantTripIdsProvider = StreamProvider<Set<String>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final query =
      db.select(db.members).join([
        innerJoin(
          db.trips,
          db.trips.id.equalsExp(db.members.tripId) &
              db.trips.accountUid.equalsExp(db.members.id),
        ),
      ])..where(
        db.members.role.equalsValue(MemberRole.participant) &
            db.members.deletedAt.isNull() &
            db.trips.sharedAt.isNotNull(),
      );
  return query.watch().map(
    (rows) => {for (final row in rows) row.readTable(db.members).tripId},
  );
});

/// Gli avvisi "Non fai più parte di «…»" ancora da mostrare.
final removedTripNoticesProvider = StreamProvider<List<RemovedTripNotice>>(
  (ref) => watchRemovedTripNotices(ref.watch(appDatabaseProvider)),
);

final joinServiceProvider = Provider<JoinService>(
  (ref) => JoinService(
    ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteStoreProvider),
    engine: ref.watch(syncEngineProvider),
  ),
);

/// I membri di un viaggio (da Drift): prima l'organizzatore, poi per nome.
final membersProvider = StreamProvider.family<List<Member>, String>((
  ref,
  tripId,
) {
  final db = ref.watch(appDatabaseProvider);
  final query = db.select(db.members)
    ..where((m) => m.tripId.equals(tripId) & m.deletedAt.isNull());
  return query.watch().map(sortMembers);
});

/// [members] in un elenco nuovo: prima l'organizzatore, poi per nome.
List<Member> sortMembers(List<Member> members) {
  int rank(Member m) => m.role == MemberRole.organizer ? 0 : 1;
  return members.toList()..sort((a, b) {
    final byRole = rank(a) - rank(b);
    if (byRole != 0) return byRole;
    return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
  });
}

/// I membri usciti o rimossi (righe cancellate): servono per i nomi nelle
/// spese e nei saldi.
final removedMembersProvider = StreamProvider.family<List<Member>, String>((
  ref,
  tripId,
) {
  final db = ref.watch(appDatabaseProvider);
  final query = db.select(db.members)
    ..where((m) => m.tripId.equals(tripId) & m.deletedAt.isNotNull());
  return query.watch();
});

/// Il codice di invito attivo del viaggio.
final inviteProvider = StreamProvider.family<Invite?, String>(
  (ref, tripId) => ref.watch(sharingServiceProvider).watchInvite(tripId),
);

/// Legge il codice attivo dal cloud ogni volta che si apre la scheda del
/// codice (`autoDispose`): così un altro telefono dello stesso organizzatore
/// mostra il codice giusto. Gli errori (senza rete) si ignorano: resta il
/// codice ricordato sul telefono.
final inviteRefreshProvider = FutureProvider.autoDispose.family<void, String>((
  ref,
  tripId,
) async {
  final service = ref.watch(sharingServiceProvider);
  final user = ref.watch(authServiceProvider).currentUser;
  if (user == null) return;
  try {
    await service.refreshInvite(tripId, user);
  } catch (error) {
    developer.log('Codice non letto: $error', name: 'SharingService');
  }
});

/// I viaggi con un'operazione di condivisione in corso (per l'indicatore di
/// attesa e per non avviarne due).
final sharingBusyProvider = NotifierProvider<SharingBusy, Set<String>>(
  SharingBusy.new,
);

class SharingBusy extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  /// Esegue [action] segnando il viaggio come occupato; se lo è già non fa
  /// niente.
  Future<void> run(String tripId, Future<void> Function() action) async {
    if (state.contains(tripId)) return;
    state = {...state, tripId};
    try {
      await action();
    } finally {
      state = {...state}..remove(tripId);
    }
  }
}
