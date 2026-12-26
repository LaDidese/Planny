import 'package:drift/drift.dart';

/// Impostazioni dell'app su questo telefono, come coppie chiave → valore
/// (es. "welcome_done" → "1"). Restano solo qui: non si sincronizzano.
@DataClassName('AppSetting')
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
