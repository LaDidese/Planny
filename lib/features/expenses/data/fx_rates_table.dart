import 'package:drift/drift.dart';

import '../../../core/database/sync_columns.dart';

/// Cambi salvati, per usarli anche senza internet.
///
/// Una riga dice: il [rateDate] una unità di [fromCurrency] valeva [rate]
/// unità di [toCurrency]. La rete scrive qui; il modulo legge solo da qui.
@DataClassName('FxRate')
class FxRates extends Table with SyncColumns {
  TextColumn get fromCurrency => text().withLength(min: 3, max: 3)();

  TextColumn get toCurrency => text().withLength(min: 3, max: 3)();

  /// Giorno di pubblicazione del cambio, come mezzanotte UTC.
  DateTimeColumn get rateDate => dateTime()();

  RealColumn get rate => real()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  // Un solo cambio per coppia di valute e giorno.
  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {fromCurrency, toCurrency, rateDate},
  ];
}
