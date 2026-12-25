import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../trips/data/trip_providers.dart';
import 'expense_repository.dart';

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
