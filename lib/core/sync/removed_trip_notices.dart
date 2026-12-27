import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// "Non fai più parte di «…»": un viaggio tolto da un altro (membro tolto
/// dall'organizzatore, viaggio eliminato) lascia un avviso da mostrare una
/// volta, la prima volta che si apre l'elenco.
///
/// L'avviso sta in `app_settings` (chiave `removedTrip:<id>`, valore il
/// titolo), non nel viaggio: così resta anche dopo che il viaggio è stato
/// cancellato e dopo un riavvio dell'app.
const _prefix = 'removedTrip:';

class RemovedTripNotice {
  const RemovedTripNotice({required this.tripId, required this.title});

  final String tripId;
  final String title;
}

/// Ricorda l'avviso per [tripId] (dentro una transazione, se c'è).
Future<void> addRemovedTripNotice(
  AppDatabase db,
  String tripId,
  String title,
) => db
    .into(db.appSettings)
    .insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: '$_prefix$tripId', value: title),
    );

/// Gli avvisi ancora da mostrare, a ogni cambiamento.
Stream<List<RemovedTripNotice>> watchRemovedTripNotices(AppDatabase db) =>
    (db.select(db.appSettings)
          ..where((s) => s.key.like('$_prefix%'))
          ..orderBy([(s) => OrderingTerm.asc(s.key)]))
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              RemovedTripNotice(
                tripId: row.key.substring(_prefix.length),
                title: row.value,
              ),
          ],
        );

/// L'avviso è stato mostrato: non torna più.
Future<void> clearRemovedTripNotice(AppDatabase db, String tripId) =>
    (db.delete(
      db.appSettings,
    )..where((s) => s.key.equals('$_prefix$tripId'))).go();
