import 'package:drift/drift.dart';

import '../../../core/database/sync_columns.dart';

/// Tabella dei viaggi.
///
/// Drift genera da questa definizione:
/// - la classe `Trip` (una riga della tabella);
/// - la classe `TripsCompanion` (per inserire o modificare righe).
@DataClassName('Trip')
class Trips extends Table with SyncColumns, PushedColumn {
  TextColumn get title => text().withLength(min: 1, max: 100)();
  TextColumn get destination => text().withLength(max: 200)();

  /// Primo e ultimo giorno del viaggio, come mezzanotte UTC
  /// (vedi `calendarDateUtc`).
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime()();

  /// Fuso orario IANA del viaggio, es. "Asia/Tokyo".
  TextColumn get timeZone => text()();

  /// Valuta di riferimento, codice ISO 4217 di 3 lettere, es. "EUR".
  TextColumn get baseCurrency => text().withLength(min: 3, max: 3)();

  /// Percorso locale dell'immagine di copertina (facoltativa).
  TextColumn get coverImage => text().nullable()();

  /// Quando è stato archiviato (UTC); null se non è archiviato.
  /// Un viaggio archiviato sta nella sezione "Archiviati" dell'elenco.
  DateTimeColumn get archivedAt => dateTime().nullable()();

  /// Quando è stato condiviso (UTC); null se sta solo su questo telefono.
  DateTimeColumn get sharedAt => dateTime().nullable()();

  /// uid dell'account con cui il viaggio si sincronizza, se è condiviso.
  TextColumn get accountUid => text().nullable()();

  /// Quando il viaggio risulta tolto dal cloud per questo membro (uscito,
  /// rimosso o viaggio eliminato da un altro).
  DateTimeColumn get remoteRemovedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
