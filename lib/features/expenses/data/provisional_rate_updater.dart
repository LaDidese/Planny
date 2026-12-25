import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/utils/dates.dart';
import 'expense_repository.dart';
import 'fx_rate_repository.dart';

/// Rimette il cambio BCE giusto sulle spese salvate con un cambio di riserva
/// (provvisorio), appena il servizio risponde.
///
/// Non sa se c'è rete: ci prova e basta. Si chiama all'avvio, al ritorno in
/// primo piano e all'apertura della scheda Spese. Senza spese provvisorie
/// non fa nessuna richiesta.
class ProvisionalRateUpdater {
  ProvisionalRateUpdater(this._db, this._rates, this._clock);

  final AppDatabase _db;
  final FxRateRepository _rates;
  final DateTime Function() _clock;

  /// Coppie andate a vuoto dopo cui il giro si ferma (senza rete).
  static const _maxMissing = 3;

  /// Il giro in corso: un secondo `run()` aspetta questo invece di partire.
  Future<int>? _running;

  /// Aggiorna quello che può e restituisce quante spese ha aggiornato.
  /// Non lancia mai: un errore ferma il giro, si riprova la volta dopo.
  Future<int> run() {
    return _running ??= _run().whenComplete(() => _running = null);
  }

  Future<int> _run() async {
    try {
      final repo = ExpenseRepository(_db);
      final today = calendarDateUtc(_clock());
      final pending = [
        for (final e in await repo.provisionalExpenses())
          // Per un giorno futuro la BCE non ha ancora il cambio.
          if (!e.date.isAfter(today)) e,
      ];
      if (pending.isEmpty) return 0;

      final baseOf = {
        for (final t in await _db.select(_db.trips).get()) t.id: t.baseCurrency,
      };
      // Nello stesso giro una coppia valuta/giorno si chiede una volta sola.
      final quotes = <String, FxQuote>{};
      final missing = <String>{};
      var updated = 0;
      for (final expense in pending) {
        final base = baseOf[expense.tripId];
        if (base == null) continue;
        final key = '${expense.currency}>$base@${expense.date}';
        if (missing.contains(key)) continue;
        var quote = quotes[key];
        if (quote == null) {
          final fetched = await _rates.quote(
            from: expense.currency,
            to: base,
            date: expense.date,
          );
          if (fetched == null || !fetched.fresh) {
            // Quella coppia non c'è (o non c'è rete): si passa alla
            // prossima. Dopo tre a vuoto è quasi certo che manca la rete.
            missing.add(key);
            if (missing.length >= _maxMissing) break;
            continue;
          }
          quote = quotes[key] = fetched;
        }
        final written = await repo.applyFreshRate(
          expense.id,
          // Cambiata nel frattempo dall'utente: si lascia la sua versione.
          expectedUpdatedAt: expense.updatedAt,
          fxRateToBase: quote.rate,
          fxRateDate: quote.rateDate,
          baseAmountMinor: convertMinor(
            amountMinor: expense.amountMinor,
            from: expense.currency,
            to: base,
            rate: quote.rate,
          ),
        );
        if (written) updated++;
      }
      return updated;
    } catch (_) {
      // Database o servizio in errore: si riprova al prossimo momento.
      return 0;
    }
  }
}
