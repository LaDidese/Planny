import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/ids.dart';
import 'expense_split.dart';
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
  /// del giorno; una nota vuota si salva come null. La riga è sempre di tipo
  /// [ExpenseKind.expense]; [payerId] e [split] servono solo nei viaggi
  /// condivisi.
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
    String? payerId,
    ExpenseSplit? split,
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
            payerId: Value(payerId),
            split: Value(split?.encode()),
            addedBy: Value(addedBy),
          ),
        );
    return id;
  }

  /// Riscrive tutti i campi modificabili di una spesa (anche quelli null).
  /// Importo, [payerId] e [split] vanno nella stessa scrittura: nella
  /// sincronizzazione vince la riga intera.
  ///
  /// Con [keepPayerAndSplit] `payerId` e `split` restano quelli salvati
  /// ([payerId] e [split] si ignorano): così una divisione che questa
  /// versione non sa leggere non si perde cambiando solo l'importo.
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
    required String? payerId,
    required ExpenseSplit? split,
    bool keepPayerAndSplit = false,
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
        payerId: keepPayerAndSplit ? const Value.absent() : Value(payerId),
        split: keepPayerAndSplit
            ? const Value.absent()
            : Value(split?.encode()),
        updatedAt: Value(nowUtc()),
      ),
    );
  }

  /// Segna un rimborso e restituisce il suo ID: pagato da [fromId] (chi dà)
  /// e diviso tutto su [toId] (chi riceve). [currency] è la valuta del
  /// viaggio, quindi il cambio è 1.
  Future<String> createSettlement({
    required String tripId,
    required String fromId,
    required String fromName,
    required String toId,
    required String toName,
    required int amountMinor,
    required String currency,
    required DateTime date,
    String? addedBy,
  }) async {
    final id = newId();
    final day = calendarDateUtc(date);
    await _db
        .into(_db.expenses)
        .insert(
          ExpensesCompanion.insert(
            id: Value(id),
            tripId: tripId,
            kind: const Value(ExpenseKind.settlement),
            amountMinor: amountMinor,
            currency: currency,
            baseAmountMinor: amountMinor,
            fxRateToBase: 1,
            fxRateDate: day,
            fxSource: FxSource.identity,
            category: ExpenseCategory.other,
            date: day,
            payerId: Value(fromId),
            split: Value(_settlementSplit(fromName, toId, toName)),
            addedBy: Value(addedBy),
          ),
        );
    return id;
  }

  /// Cambia persone, importo (nella valuta del viaggio) e giorno di un
  /// rimborso. Con l'id di una spesa normale non scrive niente.
  Future<void> updateSettlement(
    String id, {
    required String fromId,
    required String fromName,
    required String toId,
    required String toName,
    required int amountMinor,
    required DateTime date,
  }) async {
    final day = calendarDateUtc(date);
    await (_db.update(_db.expenses)..where(
          (e) => e.id.equals(id) & e.kind.equalsValue(ExpenseKind.settlement),
        ))
        .write(
          ExpensesCompanion(
            amountMinor: Value(amountMinor),
            baseAmountMinor: Value(amountMinor),
            fxRateDate: Value(day),
            date: Value(day),
            payerId: Value(fromId),
            split: Value(_settlementSplit(fromName, toId, toName)),
            updatedAt: Value(nowUtc()),
          ),
        );
  }

  /// Spese non cancellate (di tutti i viaggi) con il cambio provvisorio. I
  /// rimborsi sono nella valuta del viaggio: non ne fanno parte.
  Future<List<Expense>> provisionalExpenses() {
    return (_db.select(_db.expenses)..where(
          (e) =>
              e.fxProvisional.equals(true) &
              e.deletedAt.isNull() &
              e.kind.equalsValue(ExpenseKind.settlement).not(),
        ))
        .get();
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
  /// Serve a proporre la stessa valuta nella spesa successiva: i rimborsi,
  /// sempre nella valuta del viaggio, non contano.
  Future<String?> lastCurrency(String tripId) async {
    final query = _db.select(_db.expenses)
      ..where(
        (e) =>
            e.tripId.equals(tripId) &
            e.deletedAt.isNull() &
            e.kind.equalsValue(ExpenseKind.settlement).not(),
      )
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

  /// Valute distinte delle spese non cancellate del viaggio, senza i
  /// rimborsi.
  Future<List<String>> usedCurrencies(String tripId) async {
    final query = _db.selectOnly(_db.expenses, distinct: true)
      ..addColumns([_db.expenses.currency])
      ..where(
        _db.expenses.tripId.equals(tripId) &
            _db.expenses.deletedAt.isNull() &
            _db.expenses.kind.equalsValue(ExpenseKind.settlement).not(),
      );
    final rows = await query.get();
    return [for (final row in rows) row.read(_db.expenses.currency)!];
  }

  /// La divisione di un rimborso: tutto su chi riceve.
  static String _settlementSplit(String fromName, String toId, String toName) =>
      ExpenseSplit(
        payerName: fromName,
        mode: SplitMode.equal,
        members: [SplitMember(id: toId, name: toName)],
      ).encode();

  static String? _cleanNote(String? note) {
    final trimmed = note?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
