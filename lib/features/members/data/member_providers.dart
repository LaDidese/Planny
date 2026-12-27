import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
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
  int rank(Member m) => m.role == MemberRole.organizer ? 0 : 1;
  return query.watch().map(
    (members) => members.toList()
      ..sort((a, b) {
        final byRole = rank(a) - rank(b);
        if (byRole != 0) return byRole;
        return a.displayName.toLowerCase().compareTo(
          b.displayName.toLowerCase(),
        );
      }),
  );
});

/// Il codice di invito attivo del viaggio.
final inviteProvider = StreamProvider.family<Invite?, String>(
  (ref, tripId) => ref.watch(sharingServiceProvider).watchInvite(tripId),
);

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
