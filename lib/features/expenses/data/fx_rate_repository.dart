import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/money/currencies.dart';
import '../../../core/utils/dates.dart';
import 'expenses_table.dart';
import 'fx_rate_source.dart';

/// Il cambio da usare per una spesa.
class FxQuote {
  const FxQuote({
    required this.rate,
    required this.rateDate,
    required this.source,
    required this.fresh,
  });

  final double rate;

  /// Giorno a cui si riferisce il cambio (mezzanotte UTC).
  final DateTime rateDate;
  final FxSource source;

  /// true se il cambio è appena arrivato dal servizio (o è 1 per la stessa
  /// valuta); false se è uno salvato prima.
  final bool fresh;
}

/// Un cambio è provvisorio (da aggiornare quando c'è rete) se viene dalla BCE
/// o dal mercato e non è appena arrivato dal servizio, oppure se la spesa è di un giorno
/// dopo [today]: per un giorno futuro la BCE non ha ancora il cambio. I cambi
/// scritti a mano e quelli della stessa valuta non lo sono mai.
bool isProvisionalRate({
  required FxSource source,
  required bool fresh,
  required DateTime date,
  required DateTime today,
}) {
  if (source != FxSource.ecb && source != FxSource.market) return false;
  if (!fresh) return true;
  return calendarDateUtc(date).isAfter(calendarDateUtc(today));
}

/// Sceglie il cambio: prima il servizio, poi i cambi salvati.
///
/// La rete scrive sempre nella tabella `fx_rates`; senza rete si legge
/// solo da lì. Così l'app funziona anche offline.
class FxRateRepository {
  FxRateRepository(this._db, this._source, {this.market});

  final AppDatabase _db;

  /// Fonte BCE, per le coppie di valute che la BCE pubblica tutte e due.
  final FxRateSource _source;

  /// Fonte di mercato per tutte le altre coppie (null: solo a mano).
  final FxRateSource? market;

  static bool _isEcbPair(String from, String to) =>
      ecbCurrencies.contains(from) && ecbCurrencies.contains(to);

  /// Cambio da [from] a [to] per il giorno [date], o null se non c'è né
  /// in rete né salvato (allora si scrive a mano).
  Future<FxQuote?> quote({
    required String from,
    required String to,
    required DateTime date,
  }) async {
    final day = calendarDateUtc(date);
    if (from == to) {
      return FxQuote(
        rate: 1,
        rateDate: day,
        source: FxSource.identity,
        fresh: true,
      );
    }
    // Coppie BCE alla BCE; le altre alla fonte di mercato, se c'è.
    final ecb = _isEcbPair(from, to);
    final source = ecb ? _source : market;
    if (source != null) {
      try {
        final fetched = await source.fetch(from: from, to: to, date: day);
        await _save(from, to, fetched);
        return FxQuote(
          rate: fetched.rate,
          rateDate: fetched.rateDate,
          source: ecb ? FxSource.ecb : FxSource.market,
          fresh: true,
        );
      } on FxRateUnavailableException {
        // Si passa ai cambi salvati.
      }
    }
    return _saved(from, to, day);
  }

  /// Salva il cambio; se c'è già una riga per la stessa coppia e giorno
  /// la aggiorna.
  Future<void> _save(String from, String to, FetchedRate fetched) async {
    await _db
        .into(_db.fxRates)
        .insert(
          FxRatesCompanion.insert(
            fromCurrency: from,
            toCurrency: to,
            rateDate: fetched.rateDate,
            rate: fetched.rate,
          ),
          onConflict: DoUpdate(
            (_) => FxRatesCompanion(
              rate: Value(fetched.rate),
              updatedAt: Value(nowUtc()),
            ),
            target: [
              _db.fxRates.fromCurrency,
              _db.fxRates.toCurrency,
              _db.fxRates.rateDate,
            ],
          ),
        );
  }

  /// Cambio salvato più vicino a [day] (a pari distanza il più recente):
  /// prima la coppia diretta, poi quella inversa con 1/cambio.
  Future<FxQuote?> _saved(String from, String to, DateTime day) async {
    // La tabella non dice da dove viene il cambio: si ricava dalla coppia.
    final kind = _isEcbPair(from, to) ? FxSource.ecb : FxSource.market;
    final direct = await _closest(from, to, day);
    if (direct != null) {
      return FxQuote(
        rate: direct.rate,
        rateDate: direct.rateDate,
        source: kind,
        fresh: false,
      );
    }
    final inverse = await _closest(to, from, day);
    if (inverse != null) {
      return FxQuote(
        rate: 1 / inverse.rate,
        rateDate: inverse.rateDate,
        source: kind,
        fresh: false,
      );
    }
    return null;
  }

  Future<FxRate?> _closest(String from, String to, DateTime day) async {
    final rows =
        await (_db.select(_db.fxRates)..where(
              (r) =>
                  r.fromCurrency.equals(from) &
                  r.toCurrency.equals(to) &
                  r.deletedAt.isNull(),
            ))
            .get();
    FxRate? best;
    Duration? bestDistance;
    for (final row in rows) {
      final distance = row.rateDate.difference(day).abs();
      final better =
          best == null ||
          distance < bestDistance! ||
          (distance == bestDistance && row.rateDate.isAfter(best.rateDate));
      if (better) {
        best = row;
        bestDistance = distance;
      }
    }
    return best;
  }
}
