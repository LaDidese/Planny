import 'package:drift/drift.dart';

import '../../../core/database/sync_columns.dart';

/// Categoria di una spesa. Sono fisse: nel database si salva il nome
/// (`'food'`, `'transport'`...), non la posizione, così l'ordine si può
/// cambiare senza rompere i dati.
enum ExpenseCategory { food, transport, lodging, activities, shopping, other }

/// Da dove viene il cambio di una spesa:
/// - `identity`: la spesa è già nella valuta del viaggio (cambio 1);
/// - `ecb`: cambio della Banca Centrale Europea, scaricato o salvato;
/// - `manual`: cambio scritto a mano.
enum FxSource { identity, ecb, manual, market }

/// Che riga è:
/// - `expense`: una spesa;
/// - `settlement`: un rimborso tra due persone, pagato da chi dà e diviso
///   tutto su chi riceve.
enum ExpenseKind { expense, settlement }

/// Spesa di un viaggio.
///
/// Gli importi sono interi in unità minori (centesimi, yen...), mai `double`.
/// Si salva sia l'importo pagato ([amountMinor] in [currency]) sia quello
/// convertito nella valuta del viaggio ([baseAmountMinor]) con il cambio
/// usato in quel momento: così i totali non cambiano se il cambio cambia.
@DataClassName('Expense')
class Expenses extends Table with SyncColumns, PushedColumn {
  /// Viaggio a cui appartiene la spesa (`Trips.id`).
  TextColumn get tripId => text()();

  /// Importo pagato, in unità minori di [currency].
  IntColumn get amountMinor => integer()();

  /// Codice ISO della valuta pagata, es. `JPY`.
  TextColumn get currency => text().withLength(min: 3, max: 3)();

  /// Importo nella valuta del viaggio, in unità minori.
  IntColumn get baseAmountMinor => integer()();

  /// Quante unità della valuta del viaggio vale una unità di [currency].
  /// È un rapporto, non un importo: per questo è un numero con la virgola.
  RealColumn get fxRateToBase => real()();

  /// Giorno a cui si riferisce il cambio (mezzanotte UTC).
  DateTimeColumn get fxRateDate => dateTime()();

  TextColumn get fxSource => textEnum<FxSource>()();

  /// true se il cambio è di riserva (l'ultimo salvato, o il più recente per
  /// un giorno futuro): si aggiorna da solo quando c'è rete.
  BoolColumn get fxProvisional =>
      boolean().withDefault(const Constant(false))();

  TextColumn get category => textEnum<ExpenseCategory>()();

  /// Giorno della spesa, come mezzanotte UTC (vedi `calendarDateUtc`).
  DateTimeColumn get date => dateTime()();

  TextColumn get note => text().withLength(max: 200).nullable()();

  /// Nome del file dello scontrino nella cartella `receipts/`, se c'è.
  TextColumn get receiptFileName => text().nullable()();

  /// Chi ha pagato (`Members.id`). Sempre null finché l'app si usa da soli.
  TextColumn get payerId => text().nullable()();

  /// Spesa normale o rimborso (vedi [ExpenseKind]).
  TextColumn get kind =>
      textEnum<ExpenseKind>().withDefault(const Constant('expense'))();

  /// Tra chi si divide: il JSON di `ExpenseSplit`, null se non divisa.
  TextColumn get split => text().nullable()();

  /// uid di chi ha aggiunto la spesa, nei viaggi condivisi.
  TextColumn get addedBy => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
