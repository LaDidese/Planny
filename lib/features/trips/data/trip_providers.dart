import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../documents/data/document_providers.dart';
import '../../expenses/data/expense_providers.dart';
import 'trip_remover.dart';
import 'trip_repository.dart';

/// Il database: creato una sola volta e chiuso quando l'app termina.
/// Nei test lo si sostituisce con un database in memoria.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Il repository dei viaggi, costruito sopra il database.
final tripRepositoryProvider = Provider<TripRepository>((ref) {
  return TripRepository(ref.watch(appDatabaseProvider));
});

/// Elimina un viaggio con i suoi file (documenti e scontrini).
final tripRemoverProvider = Provider<TripRemover>((ref) {
  return TripRemover(
    ref.watch(tripRepositoryProvider),
    ref.watch(documentFileStoreProvider),
    ref.watch(receiptFilesProvider),
  );
});

/// Elenco dei viaggi, aggiornato in tempo reale.
final tripsListProvider = StreamProvider<List<Trip>>((ref) {
  return ref.watch(tripRepositoryProvider).watchTrips();
});

/// Un singolo viaggio dato il suo ID.
/// `.family` = provider con un parametro (qui l'ID del viaggio).
final tripProvider = StreamProvider.family<Trip?, String>((ref, tripId) {
  return ref.watch(tripRepositoryProvider).watchTrip(tripId);
});
