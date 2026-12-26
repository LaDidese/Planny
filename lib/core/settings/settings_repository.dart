import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';

/// Legge e scrive le impostazioni dell'app (tabella `app_settings`).
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  static const _welcomeDone = 'welcome_done';

  /// Vero se la schermata iniziale ha già avuto una risposta (ospite o
  /// accesso).
  Stream<bool> watchWelcomeDone() =>
      (_db.select(_db.appSettings)..where((s) => s.key.equals(_welcomeDone)))
          .watchSingleOrNull()
          .map((row) => row != null);

  Future<void> setWelcomeDone() => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: _welcomeDone, value: '1'),
      );
}

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(appDatabaseProvider)),
);

/// Se la schermata iniziale è già stata superata.
final welcomeDoneProvider = StreamProvider<bool>(
  (ref) => ref.watch(settingsRepositoryProvider).watchWelcomeDone(),
);
