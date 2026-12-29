import '../../../core/database/app_database.dart';
import 'expenses_table.dart';

/// Calcoli sulle spese per la schermata: funzioni pure, senza database,
/// come funzioni C che lavorano solo sui parametri.
///
/// I rimborsi (`kind == settlement`) sono soldi che passano tra due persone,
/// non soldi spesi: non entrano in totali e percentuali.

/// Le righe di un giorno (spese e rimborsi) e il totale delle sole spese
/// nella valuta del viaggio.
class DayGroup {
  const DayGroup({
    required this.day,
    required this.expenses,
    required this.totalBaseMinor,
  });

  /// Il giorno, come mezzanotte UTC.
  final DateTime day;
  final List<Expense> expenses;
  final int totalBaseMinor;
}

/// Raggruppa le spese per giorno, giorno più recente prima. Dentro un
/// giorno le spese restano nell'ordine ricevuto. I rimborsi restano nella
/// lista ma non nel totale del giorno.
List<DayGroup> groupByDay(List<Expense> expenses) {
  final byDay = <DateTime, List<Expense>>{};
  for (final e in expenses) {
    (byDay[e.date] ??= []).add(e);
  }
  final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final day in days)
      DayGroup(
        day: day,
        expenses: byDay[day]!,
        totalBaseMinor: totalBaseMinor(byDay[day]!),
      ),
  ];
}

/// Le righe che sono soldi spesi: tutte tranne i rimborsi.
Iterable<Expense> _spending(List<Expense> expenses) =>
    expenses.where((e) => e.kind != ExpenseKind.settlement);

/// Somma degli importi nella valuta del viaggio, senza i rimborsi.
int totalBaseMinor(List<Expense> expenses) =>
    _spending(expenses).fold(0, (sum, e) => sum + e.baseAmountMinor);

/// Percentuale intera di ogni categoria sul totale, senza i rimborsi. Ci sono
/// solo le categorie con importo maggiore di zero; la mappa è vuota se il
/// totale è zero.
///
/// Metodo dei resti più grandi: ognuna prende la parte intera, poi i punti
/// che mancano a 100 vanno a chi ha il resto più grande. Così la somma è
/// sempre esattamente 100 (tre terzi diventano 34, 33, 33).
Map<ExpenseCategory, int> percentByCategory(List<Expense> expenses) {
  final amounts = <ExpenseCategory, int>{};
  for (final e in _spending(expenses)) {
    amounts[e.category] = (amounts[e.category] ?? 0) + e.baseAmountMinor;
  }
  amounts.removeWhere((_, amount) => amount <= 0);
  final total = amounts.values.fold(0, (a, b) => a + b);
  if (total <= 0) return {};

  // Conti con interi: parte intera e resto di amount * 100 / total.
  final result = <ExpenseCategory, int>{};
  final remainders = <ExpenseCategory, int>{};
  for (final entry in amounts.entries) {
    result[entry.key] = entry.value * 100 ~/ total;
    remainders[entry.key] = entry.value * 100 % total;
  }
  var missing = 100 - result.values.fold(0, (a, b) => a + b);
  // A parità di resto vince l'ordine delle categorie, così il risultato non
  // dipende dall'ordine delle spese.
  final byRemainder = remainders.keys.toList()
    ..sort((a, b) {
      final cmp = remainders[b]!.compareTo(remainders[a]!);
      return cmp != 0 ? cmp : a.index.compareTo(b.index);
    });
  for (final category in byRemainder) {
    if (missing == 0) break;
    result[category] = result[category]! + 1;
    missing--;
  }
  return result;
}
