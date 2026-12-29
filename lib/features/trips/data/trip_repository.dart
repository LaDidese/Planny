import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/dates.dart';
import '../../checklist/data/checklist_repository.dart';
import '../../expenses/data/expenses_table.dart';

/// Righe di un viaggio che restano fuori da nuove date (vedi
/// [TripRepository.countOutsideDates]).
class OutsideDates {
  const OutsideDates({this.stops = 0, this.items = 0, this.expenses = 0});

  final int stops;
  final int items;
  final int expenses;

  int get total => stops + items + expenses;
}

/// Cosa contiene un viaggio, per il dialogo di eliminazione.
class TripContents {
  const TripContents({
    this.items = 0,
    this.expenses = 0,
    this.documents = 0,
    this.receipts = 0,
  });

  final int items;
  final int expenses;
  final int documents;

  /// Spese con lo scontrino.
  final int receipts;
}

/// Nomi dei file di un viaggio appena cancellato, da togliere dal telefono.
class TripFiles {
  const TripFiles({this.documents = const [], this.receipts = const []});

  /// File nella cartella `documents/`.
  final List<String> documents;

  /// File nella cartella `receipts/`.
  final List<String> receipts;
}

/// Unico punto di accesso ai viaggi salvati nel database locale.
///
/// Le schermate non scrivono query: chiamano questi metodi.
class TripRepository {
  TripRepository(this._db);

  final AppDatabase _db;

  /// Elenco dei viaggi non cancellati, dal più vicino al più lontano.
  ///
  /// Restituisce uno Stream: emette un nuovo elenco ogni volta che
  /// la tabella cambia, così l'interfaccia si aggiorna da sola.
  Stream<List<Trip>> watchTrips() {
    final query = _db.select(_db.trips)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.asc(t.startDate),
        (t) => OrderingTerm.asc(t.title),
      ]);
    return query.watch();
  }

  /// Un singolo viaggio (o null se non esiste o è cancellato).
  Stream<Trip?> watchTrip(String id) {
    final query = _db.select(_db.trips)
      ..where((t) => t.id.equals(id) & t.deletedAt.isNull());
    return query.watchSingleOrNull();
  }

  /// Crea un viaggio e restituisce il suo ID.
  ///
  /// Le date vengono convertite in giorni del calendario UTC.
  /// Insieme al viaggio crea le due categorie fisse della checklist
  /// (vedi `ChecklistRepository.ensureFixedCategories`), tutto in una
  /// transazione: se una categoria fallisce non resta nemmeno il viaggio.
  /// Lancia [ArgumentError] se la fine è prima dell'inizio.
  Future<String> createTrip({
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    required String timeZone,
    required String baseCurrency,
  }) async {
    final start = calendarDateUtc(startDate);
    final end = calendarDateUtc(endDate);
    if (end.isBefore(start)) {
      throw ArgumentError('La data di fine è prima della data di inizio');
    }

    return _db.transaction(() async {
      final row = await _db
          .into(_db.trips)
          .insertReturning(
            TripsCompanion.insert(
              title: title.trim(),
              destination: destination.trim(),
              startDate: start,
              endDate: end,
              timeZone: timeZone,
              baseCurrency: baseCurrency.toUpperCase(),
            ),
          );
      await ChecklistRepository(_db).ensureFixedCategories(row.id);
      return row.id;
    });
  }

  /// Modifica i dati di un viaggio. Le date diventano giorni del
  /// calendario UTC, come in [createTrip].
  ///
  /// Lancia [ArgumentError] se la fine è prima dell'inizio e [StateError]
  /// se si cambia la valuta di un viaggio con spese: ogni spesa ha già
  /// l'importo convertito nella valuta del viaggio.
  Future<void> updateTrip(
    String id, {
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    required String timeZone,
    required String baseCurrency,
  }) async {
    final start = calendarDateUtc(startDate);
    final end = calendarDateUtc(endDate);
    if (end.isBefore(start)) {
      throw ArgumentError('La data di fine è prima della data di inizio');
    }
    final currency = baseCurrency.toUpperCase();
    await _db.transaction(() async {
      final current = await (_db.select(
        _db.trips,
      )..where((t) => t.id.equals(id))).getSingle();
      if (currency != current.baseCurrency && await hasExpenses(id)) {
        throw StateError('Il viaggio ha spese: la valuta non si cambia');
      }
      await (_db.update(_db.trips)..where((t) => t.id.equals(id))).write(
        TripsCompanion(
          title: Value(title.trim()),
          destination: Value(destination.trim()),
          startDate: Value(start),
          endDate: Value(end),
          timeZone: Value(timeZone),
          baseCurrency: Value(currency),
          updatedAt: Value(nowUtc()),
        ),
      );
    });
  }

  /// Vero se il viaggio ha almeno una spesa non cancellata.
  Future<bool> hasExpenses(String tripId) async {
    final row =
        await (_db.select(_db.expenses)
              ..where((e) => e.tripId.equals(tripId) & e.deletedAt.isNull())
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }

  /// Archivia ([archived] vero) o ripristina un viaggio.
  ///
  /// L'archivio vale solo su questo telefono: `updatedAt` non cambia, così
  /// un viaggio condiviso non riparte verso il cloud.
  Future<void> setArchived(String id, {required bool archived}) async {
    await (_db.update(_db.trips)..where((t) => t.id.equals(id))).write(
      TripsCompanion(archivedAt: Value(archived ? nowUtc() : null)),
    );
  }

  /// Le spese non cancellate del viaggio, senza i rimborsi: per chi le usa
  /// un rimborso non è una spesa.
  Future<List<Expense>> _expensesOnly(String tripId) =>
      (_db.select(_db.expenses)..where(
            (e) =>
                e.tripId.equals(tripId) &
                e.deletedAt.isNull() &
                e.kind.equalsValue(ExpenseKind.expense),
          ))
          .get();

  /// Quante tappe, voci dell'itinerario e spese (non cancellate) restano
  /// fuori dai giorni da [start] a [end] compresi. Una tappa è fuori se
  /// l'arrivo o la partenza cadono fuori.
  Future<OutsideDates> countOutsideDates(
    String tripId,
    DateTime start,
    DateTime end,
  ) async {
    final from = calendarDateUtc(start);
    final to = calendarDateUtc(end);
    bool outside(DateTime day) {
      final d = calendarDateUtc(day);
      return d.isBefore(from) || d.isAfter(to);
    }

    final stops = await (_db.select(
      _db.stops,
    )..where((s) => s.tripId.equals(tripId) & s.deletedAt.isNull())).get();
    final items = await (_db.select(
      _db.itineraryItems,
    )..where((i) => i.tripId.equals(tripId) & i.deletedAt.isNull())).get();
    final expenses = await _expensesOnly(tripId);
    return OutsideDates(
      stops: stops
          .where((s) => outside(s.arrivalDate) || outside(s.departureDate))
          .length,
      items: items.where((i) => outside(i.date)).length,
      expenses: expenses.where((e) => outside(e.date)).length,
    );
  }

  /// Quante voci, spese, documenti e scontrini ha il viaggio.
  Future<TripContents> contents(String tripId) async {
    final items = await (_db.select(
      _db.itineraryItems,
    )..where((i) => i.tripId.equals(tripId) & i.deletedAt.isNull())).get();
    final expenses = await _expensesOnly(tripId);
    final documents = await (_db.select(
      _db.documents,
    )..where((d) => d.tripId.equals(tripId) & d.deletedAt.isNull())).get();
    return TripContents(
      items: items.length,
      expenses: expenses.length,
      documents: documents.length,
      receipts: expenses.where((e) => e.receiptFileName != null).length,
    );
  }

  /// Cancellazione morbida del viaggio e di tutto ciò che contiene, in una
  /// transazione. Restituisce i file di documenti e scontrini da togliere
  /// dal telefono (lo fa `TripRemover`).
  Future<TripFiles> deleteTrip(String id) {
    return _db.transaction(() async {
      final now = nowUtc();
      final documents = await (_db.select(
        _db.documents,
      )..where((d) => d.tripId.equals(id) & d.deletedAt.isNull())).get();
      final expenses = await (_db.select(
        _db.expenses,
      )..where((e) => e.tripId.equals(id) & e.deletedAt.isNull())).get();

      // Come un ciclo su un array di tabelle in C: stessa UPDATE per tutte.
      for (final table in const [
        'stops',
        'itinerary_items',
        'checklist_categories',
        'checklist_items',
        'documents',
        'expenses',
        'members',
      ]) {
        await _db.customUpdate(
          'UPDATE $table SET deleted_at = ?, updated_at = ? '
          'WHERE trip_id = ? AND deleted_at IS NULL',
          variables: [
            Variable.withDateTime(now),
            Variable.withDateTime(now),
            Variable.withString(id),
          ],
        );
      }
      await (_db.update(_db.trips)..where((t) => t.id.equals(id))).write(
        TripsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      return TripFiles(
        documents: [for (final d in documents) d.fileName],
        receipts: [for (final e in expenses) ?e.receiptFileName],
      );
    });
  }
}
