import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/expenses/data/fx_rate_repository.dart';
import 'package:tplanner/features/expenses/data/fx_rate_source.dart';

/// Fonte finta: conta le chiamate e risponde con [result] o fallisce.
class _FakeSource implements FxRateSource {
  _FakeSource([this.result]);

  final FetchedRate? result;
  int calls = 0;

  @override
  Future<FetchedRate> fetch({
    required String from,
    required String to,
    required DateTime date,
  }) async {
    calls++;
    final r = result;
    if (r == null) throw const FxRateUnavailableException('offline');
    return r;
  }
}

void main() {
  late AppDatabase db;
  final day = DateTime.utc(2026, 12, 20);

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  FxRateRepository repo(FxRateSource source) => FxRateRepository(db, source);

  Future<void> save(String from, String to, DateTime date, double rate) {
    return db
        .into(db.fxRates)
        .insert(
          FxRatesCompanion.insert(
            fromCurrency: from,
            toCurrency: to,
            rateDate: date,
            rate: rate,
            id: const Value.absent(),
          ),
        );
  }

  test('stessa valuta: 1, identity, nessuna chiamata', () async {
    final source = _FakeSource();
    final quote = await repo(source).quote(from: 'EUR', to: 'EUR', date: day);

    expect(quote!.rate, 1);
    expect(quote.source, FxSource.identity);
    expect(quote.fresh, isTrue);
    expect(source.calls, 0);
  });

  test('fonte che risponde: fresh e cambio salvato', () async {
    final source = _FakeSource(
      FetchedRate(rate: 0.0061, rateDate: DateTime.utc(2026, 12, 18)),
    );
    final quote = await repo(source).quote(from: 'JPY', to: 'EUR', date: day);

    expect(quote!.rate, 0.0061);
    expect(quote.rateDate, DateTime.utc(2026, 12, 18));
    expect(quote.source, FxSource.ecb);
    expect(quote.fresh, isTrue);
    final rows = await db.select(db.fxRates).get();
    expect(rows, hasLength(1));
    expect(rows.single.fromCurrency, 'JPY');
    expect(rows.single.toCurrency, 'EUR');
    expect(rows.single.rate, 0.0061);
  });

  test('lo stesso cambio scaricato due volte resta una riga sola', () async {
    final first = _FakeSource(FetchedRate(rate: 0.0060, rateDate: day));
    final second = _FakeSource(FetchedRate(rate: 0.0061, rateDate: day));
    await repo(first).quote(from: 'JPY', to: 'EUR', date: day);
    await repo(second).quote(from: 'JPY', to: 'EUR', date: day);

    final rows = await db.select(db.fxRates).get();
    expect(rows.single.rate, 0.0061);
  });

  test('offline: usa il cambio salvato più vicino alla data', () async {
    await save('JPY', 'EUR', day.subtract(const Duration(days: 10)), 0.0059);
    await save('JPY', 'EUR', day.subtract(const Duration(days: 3)), 0.0060);

    final quote = await repo(_FakeSource())
        .quote(from: 'JPY', to: 'EUR', date: day);

    expect(quote!.rate, 0.0060);
    expect(quote.rateDate, DateTime.utc(2026, 12, 17));
    expect(quote.source, FxSource.ecb);
    expect(quote.fresh, isFalse);
  });

  test('offline: a pari distanza vince il cambio più recente', () async {
    await save('JPY', 'EUR', day.subtract(const Duration(days: 2)), 0.0059);
    await save('JPY', 'EUR', day.add(const Duration(days: 2)), 0.0062);

    final quote = await repo(_FakeSource())
        .quote(from: 'JPY', to: 'EUR', date: day);
    expect(quote!.rate, 0.0062);
  });

  test('offline: solo la coppia inversa salvata → 1/cambio', () async {
    await save('EUR', 'JPY', day, 160);

    final quote = await repo(_FakeSource())
        .quote(from: 'JPY', to: 'EUR', date: day);
    expect(quote!.rate, closeTo(1 / 160, 1e-12));
    expect(quote.fresh, isFalse);
  });

  test('offline e niente salvato → null', () async {
    final quote = await repo(_FakeSource())
        .quote(from: 'JPY', to: 'EUR', date: day);
    expect(quote, isNull);
  });

  test('valuta fuori BCE: nessuna chiamata, solo cambi salvati', () async {
    final source = _FakeSource(FetchedRate(rate: 1, rateDate: day));
    expect(await repo(source).quote(from: 'VND', to: 'EUR', date: day), isNull);
    await save('VND', 'EUR', day, 0.000036);
    final quote = await repo(source).quote(from: 'VND', to: 'EUR', date: day);
    expect(quote!.rate, 0.000036);
    expect(source.calls, 0);
  });

  group('isProvisionalRate', () {
    final today = DateTime(2030, 4, 2, 9);

    test('BCE "ultimo salvato": provvisorio', () {
      expect(
        isProvisionalRate(
          source: FxSource.ecb,
          fresh: false,
          date: DateTime(2030, 4, 2),
          today: today,
        ),
        isTrue,
      );
    });

    test('BCE appena scaricato per oggi o prima: definitivo', () {
      for (final date in [DateTime(2030, 4, 2), DateTime(2030, 3, 20)]) {
        expect(
          isProvisionalRate(
            source: FxSource.ecb,
            fresh: true,
            date: date,
            today: today,
          ),
          isFalse,
        );
      }
    });

    test('BCE per un giorno futuro: provvisorio anche se scaricato', () {
      expect(
        isProvisionalRate(
          source: FxSource.ecb,
          fresh: true,
          date: DateTime(2030, 4, 3),
          today: today,
        ),
        isTrue,
      );
    });

    test('a mano o stessa valuta: mai provvisorio', () {
      for (final source in [FxSource.manual, FxSource.identity]) {
        expect(
          isProvisionalRate(
            source: source,
            fresh: false,
            date: DateTime(2030, 4, 9),
            today: today,
          ),
          isFalse,
        );
      }
    });
  });

  group('cambi di mercato', () {
    test('coppia BCE: solo la fonte BCE', () async {
      final ecb = _FakeSource(
        FetchedRate(rate: 0.0061, rateDate: DateTime.utc(2030, 4, 1)),
      );
      final market = _FakeSource(
        FetchedRate(rate: 0.9, rateDate: DateTime.utc(2030, 4, 1)),
      );
      final q = await FxRateRepository(
        db,
        ecb,
        market: market,
      ).quote(from: 'JPY', to: 'EUR', date: DateTime(2030, 4, 1));
      expect(q!.source, FxSource.ecb);
      expect(q.rate, 0.0061);
      expect(market.calls, 0);
    });

    test('valuta fuori dalla BCE: fonte di mercato, salvata', () async {
      final ecb = _FakeSource();
      final market = _FakeSource(
        FetchedRate(rate: 0.000036, rateDate: DateTime.utc(2030, 4, 1)),
      );
      final q = await FxRateRepository(
        db,
        ecb,
        market: market,
      ).quote(from: 'VND', to: 'EUR', date: DateTime(2030, 4, 1));
      expect(q!.source, FxSource.market);
      expect(q.fresh, isTrue);
      expect(q.rate, 0.000036);
      expect(ecb.calls, 0);

      // Poi offline: l'ultimo salvato, sempre di mercato.
      final offline = await FxRateRepository(
        db,
        ecb,
        market: _FakeSource(),
      ).quote(from: 'VND', to: 'EUR', date: DateTime(2030, 4, 3));
      expect(offline!.source, FxSource.market);
      expect(offline.fresh, isFalse);
      expect(offline.rate, 0.000036);
    });

    test('senza fonte di mercato: nessuna richiesta, cambio a mano', () async {
      final ecb = _FakeSource();
      final q = await FxRateRepository(
        db,
        ecb,
      ).quote(from: 'VND', to: 'EUR', date: DateTime(2030, 4, 1));
      expect(q, isNull);
      expect(ecb.calls, 0);
    });

    test('isProvisionalRate: il mercato vale come la BCE', () {
      expect(
        isProvisionalRate(
          source: FxSource.market,
          fresh: false,
          date: DateTime(2030, 4, 1),
          today: DateTime(2030, 4, 2),
        ),
        isTrue,
      );
      expect(
        isProvisionalRate(
          source: FxSource.market,
          fresh: true,
          date: DateTime(2030, 4, 1),
          today: DateTime(2030, 4, 2),
        ),
        isFalse,
      );
    });
  });
}
