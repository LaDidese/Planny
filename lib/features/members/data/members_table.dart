import 'package:drift/drift.dart';

import '../../../core/database/sync_columns.dart';

/// Ruolo di un membro in un viaggio condiviso. Nel database si salva il nome.
enum MemberRole { organizer, participant }

/// Chi partecipa a un viaggio condiviso.
///
/// Eccezione alla regola "UUID v4": l'`id` di un membro è uguale al suo
/// [uid], così le regole del cloud lo trovano dall'utente. La stessa persona
/// può stare in più viaggi: per questo la chiave è viaggio più id.
@DataClassName('Member')
class Members extends Table with SyncColumns, PushedColumn {
  /// Viaggio a cui appartiene il membro (`Trips.id`).
  TextColumn get tripId => text()();

  /// uid dell'account Firebase.
  TextColumn get uid => text()();

  TextColumn get displayName => text()();

  TextColumn get role => textEnum<MemberRole>()();

  @override
  Set<Column<Object>> get primaryKey => {tripId, id};
}
