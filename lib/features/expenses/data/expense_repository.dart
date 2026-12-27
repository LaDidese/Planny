import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/ids.dart';
import 'expenses_table.dart';

/// Unico punto di accesso alle spese nel database locale.
class ExpenseRepository {
  ExpenseRepository(this._db);

  final AppDatabase _db;

  /// Spese non cancellate di un viaggio: giorno più recente prima, e nello
  /// stesso giorno l'ultima creata prima.
  Stream<List<Expense>> watchExpenses(String tripId) {
    final query = _db.select(_db.expenses)
      ..where((e) => e.tripId.equals(tripId) & e.deletedAt.isNull())
      ..orderBy([
        (e) => OrderingTerm.desc(e.date),
        (e) => OrderingTerm.desc(e.createdAt),
      ]);
    return query.watch();
  }

  /// Una spesa (o null se non esiste o è cancellata).
  Stream<Expense?> watchExpense(String id) {
    final query = _db.select(_db.expenses)
      ..where((e) => e.id.equals(id) & e.deletedAt.isNull());
    return query.watchSingleOrNull();
  }

  /// Crea una spesa e restituisce il suo ID. [date] diventa mezzanotte UTC
  /// del giorno; una nota vuota si salva come null.
  Future<String> createExpense({
    required String tripId,
    required int amountMinor,
    required String currency,
    required int baseAmountMinor,
    required double fxRateToBase,
    required DateTime fxRateDate,
    required FxSource fxSource,
    bool fxProvisional = false,
    required ExpenseCategory category,
    required DateTime date,
    String? note,
    String? receiptFileName,
    String? addedBy,
  }) async {
    final id = newId();
    await _db
        .into(_db.expenses)
        .insert(
          ExpensesCompanion.insert(
            id: Value(id),
            tripId: tripId,
            amountMinor: amountMinor,
            currency: currency,
            baseAmountMinor: baseAmountMinor,
            fxRateToBase: fxRateToBase,
            fxRateDate: calendarDateUtc(fxRateDate),
            fxSource: fxSource,
            fxProvisional: Value(fxProvisional),
            category: category,
            date: calendarDateUtc(date),
            note: Value(_cleanNote(note)),
            receiptFileName: Value(receiptFileName),
            addedBy: Value(addedBy),
          ),
        );
    return id;
  }

  /// Riscrive tutti i campi modificabili di una spesa (anche quelli null).
  Future<void> updateExpense(
    String id, {
    required int amountMinor,
    required String currency,
    required int baseAmountMinor,
    required double fxRateToBase,
    required DateTime fxRateDate,
    required FxSource fxSource,
    bool fxProvisional = false,
    required ExpenseCategory category,
    required DateTime date,
    String? note,
    String? receiptFileName,
  }) async {
    await (_db.update(_db.expenses)..where((e) => e.id.equals(id))).write(
      ExpensesCompanion(
        amountMinor: Value(amountMinor),
        currency: Value(currency),
        baseAmountMinor: Value(baseAmountMinor),
        fxRateToBase: Value(fxRateToBase),
        fxRateDate: Value(calendarDateUtc(fxRateDate)),
        fxSource: Value(fxSource),
        fxProvisional: Value(fxProvisional),
        category: Value(category),
        date: Value(calendarDateUtc(date)),
        note: Value(_cleanNote(note)),
        receiptFileName: Value(receiptFileName),
        updatedAt: Value(nowUtc()),
      ),
    );
  }

  /// Spese non cancellate (di tutti i viaggi) con il cambio provvisorio.
  Future<List<Expense>> provisionalExpenses() {
    return (_db.select(
      _db.expenses,
    )..where((e) => e.fxProvisional.equals(true) & e.deletedAt.isNull())).get();
  }

  /// Mette il cambio definitivo (BCE o mercato) su una spesa provvisoria e toglie il
  /// segno. Gli altri campi restano come sono.
  ///
  /// Scrive solo se la spesa è ancora quella letta ([expectedUpdatedAt]),
  /// ancora provvisoria e non cancellata: se l'utente l'ha cambiata mentre si
  /// aspettava il cambio, vince la sua versione. Restituisce true se ha
  /// scritto.
  Future<bool> applyFreshRate(
    String id, {
    required DateTime expectedUpdatedAt,
    required double fxRateToBase,
    required DateTime fxRateDate,
    required int baseAmountMinor,
  }) async {
    final rows =
        await (_db.update(_db.expenses)..where(
              (e) =>
                  e.id.equals(id) &
                  e.updatedAt.equals(expectedUpdatedAt) &
                  e.fxProvisional.equals(true) &
                  e.deletedAt.isNull(),
            ))
            .write(
              ExpensesCompanion(
                fxRateToBase: Value(fxRateToBase),
                fxRateDate: Value(calendarDateUtc(fxRateDate)),
                baseAmountMinor: Value(baseAmountMinor),
                fxProvisional: const Value(false),
                updatedAt: Value(nowUtc()),
              ),
            );
    return rows > 0;
  }

  /// Cancellazione morbida: la riga resta, segnata come cancellata.
  Future<void> deleteExpense(String id) async {
    final now = nowUtc();
    await (_db.update(_db.expenses)..where((e) => e.id.equals(id))).write(
      ExpensesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  /// Valuta dell'ultima spesa creata nel viaggio (non cancellata), o null.
  /// Serve a proporre la stessa valuta nella spesa successiva.
  Future<String?> lastCurrency(String tripId) async {
    final query = _db.select(_db.expenses)
      ..where((e) => e.tripId.equals(tripId) & e.deletedAt.isNull())
      ..orderBy([(e) => OrderingTerm.desc(e.createdAt)])
      ..limit(1);
    return (await query.getSingleOrNull())?.currency;
  }

  /// Cambio dell'ultima spesa del viaggio in [currency] con il cambio scritto
  /// a mano (la più recente creata, non cancellata), o null.
  Future<double?> lastManualRate(String tripId, String currency) async {
    final query = _db.select(_db.expenses)
      ..where(
        (e) =>
            e.tripId.equals(tripId) &
            e.currency.equals(currency) &
            e.fxSource.equalsValue(FxSource.manual) &
            e.deletedAt.isNull(),
      )
      ..orderBy([(e) => OrderingTerm.desc(e.createdAt)])
      ..limit(1);
    return (await query.getSingleOrNull())?.fxRateToBase;
  }

  /// Valute distinte delle spese non cancellate del viaggio.
  Future<List<String>> usedCurrencies(String tripId) async {
    final query = _db.selectOnly(_db.expenses, distinct: true)
      ..addColumns([_db.expenses.currency])
      ..where(
        _db.expenses.tripId.equals(tripId) & _db.expenses.deletedAt.isNull(),
      );
    final rows = await query.get();
    return [for (final row in rows) row.read(_db.expenses.currency)!];
  }

  static String? _cleanNote(String? note) {
    final trimmed = note?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
