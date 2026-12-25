import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/database/app_database.dart';
import '../../documents/data/document_file_store.dart';
import '../../trips/data/trip_providers.dart';
import 'expense_repository.dart';
import 'fx_rate_repository.dart';
import 'fx_rate_source.dart';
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

/// Il repository dei cambi: servizio Frankfurter più cambi salvati.
final fxRateRepositoryProvider = Provider<FxRateRepository>((ref) {
  return FxRateRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(fxRateSourceProvider),
  );
});

/// I file degli scontrini, nella cartella `receipts/` dentro la cartella
/// Documenti dell'app (inclusa nel backup). Nei test si sostituisce con una
/// cartella temporanea.
final receiptFileStoreProvider = Provider<DocumentFileStore>((ref) {
  return DocumentFileStore(
    getApplicationDocumentsDirectory,
    folder: 'receipts',
  );
});

/// Gli scontrini: import con nome nuovo, file e cancellazione.
final receiptFilesProvider = Provider<ReceiptFiles>((ref) {
  return ReceiptFiles(ref.watch(receiptFileStoreProvider));
});
