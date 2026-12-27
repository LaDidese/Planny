import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/clock.dart';
import '../../documents/data/document_file_store.dart';
import '../../members/data/files_elsewhere.dart';
import '../../members/data/member_providers.dart';
import '../../trips/data/trip_providers.dart';
import 'expense_repository.dart';
import 'fx_rate_repository.dart';
import 'fx_rate_source.dart';
import 'provisional_rate_updater.dart';
import 'receipt_files.dart';

/// Il repository delle spese, sopra lo stesso database dei viaggi.
final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  return ExpenseRepository(ref.watch(appDatabaseProvider));
});

/// Spese di un viaggio (parametro: tripId).
final expensesProvider = StreamProvider.family<List<Expense>, String>((
  ref,
  tripId,
) {
  return ref.watch(expenseRepositoryProvider).watchExpenses(tripId);
});

/// Una spesa (parametro: id).
final expenseProvider = StreamProvider.family<Expense?, String>((ref, id) {
  return ref.watch(expenseRepositoryProvider).watchExpense(id);
});

/// Il repository dei cambi: Frankfurter (BCE), Currency API (mercato) e
/// cambi salvati.
final fxRateRepositoryProvider = Provider<FxRateRepository>((ref) {
  return FxRateRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(fxRateSourceProvider),
    market: ref.watch(marketRateSourceProvider),
  );
});

/// Aggiorna i cambi provvisori quando il servizio risponde: uno solo per
/// tutta l'app, così due richiami insieme fanno un giro solo.
final provisionalRateUpdaterProvider = Provider<ProvisionalRateUpdater>((ref) {
  return ProvisionalRateUpdater(
    ref.watch(appDatabaseProvider),
    ref.watch(fxRateRepositoryProvider),
    ref.watch(clockProvider),
  );
});

/// I file degli scontrini, nella cartella `receipts/` dentro la cartella
/// Documenti dell'app (inclusa nel backup). Nei test si sostituisce con una
/// cartella temporanea.
final receiptFileStoreProvider = Provider<DocumentFileStore>((ref) {
  return DocumentFileStore(
    getApplicationDocumentsDirectory,
    folder: 'receipts',
    tempDir: getTemporaryDirectory,
  );
});

/// Gli scontrini: import con nome nuovo, file e cancellazione.
final receiptFilesProvider = Provider<ReceiptFiles>((ref) {
  return ReceiptFiles(ref.watch(receiptFileStoreProvider));
});

/// Le spese di un viaggio con lo scontrino sul telefono di un altro membro
/// (parametro: tripId).
final expensesElsewhereProvider = FutureProvider.family<FilesElsewhere, String>(
  (ref, tripId) async {
    final files = ref.watch(receiptFileStoreProvider);
    final trip = ref.watch(tripProvider(tripId).future);
    final expenses = ref.watch(expensesProvider(tripId).future);
    final members = ref.watch(membersProvider(tripId).future);
    return findFilesElsewhere(
      trip: await trip,
      members: await members,
      files: files,
      rows: [
        for (final e in await expenses)
          (id: e.id, fileName: e.receiptFileName, addedBy: e.addedBy),
      ],
    );
  },
);
