import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/expenses/data/fx_rate_repository.dart';
import 'package:tplanner/features/expenses/data/fx_rate_source.dart';
import 'package:tplanner/features/expenses/data/provisional_rate_updater.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

/// Fonte finta: [rate] null = offline. Registra le richieste; con [gate] le
/// tiene in sospeso finché il test non lo completa.
class _FakeSource implements FxRateSource {
  double? rate;
  final calls = <String>[];
  Completer<void>? gate;

  @override
  Future<FetchedRate> fetch({
    required String from,
    required String to,
    required DateTime date,
  }) async {
    calls.add('$from>$to@${date.toIso8601String().substring(0, 10)}');
    await gate?.future;
    final r = rate;
    if (r == null) throw const FxRateUnavailableException('offline');
    return FetchedRate(rate: r, rateDate: date);
  }
}

/// Fonte che non ha il cambio di certi giorni (il resto come [_FakeSource]).
class _SkippingSource extends _FakeSource {
  _SkippingSource(this.missingDays);
  final Set<String> missingDays;

  @override
  Future<FetchedRate> fetch({
    required String from,
    required String to,
    required DateTime date,
  }) {
    if (missingDays.contains(date.toIso8601String().substring(0, 10))) {
      calls.add('mancante');
      throw const FxRateUnavailableException('404');
    }
    return super.fetch(from: from, to: to, date: date);
  }
}

void main() {
  late AppDatabase db;
  late ExpenseRepository repo;
  late _FakeSource source;
  late String tripId;
  late DateTime now;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    repo = ExpenseRepository(db);
    source = _FakeSource();
    now = DateTime(2030, 4, 5, 10);
    tripId = await TripRepository(db).createTrip(
      title: 'Giappone 2030',
      destination: 'Tokyo',
      startDate: DateTime(2030, 4, 1),
      endDate: DateTime(2030, 4, 14),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'EUR',
    );
  });

  tearDown(() => db.close());

  ProvisionalRateUpdater updater() =>
      ProvisionalRateUpdater(db, FxRateRepository(db, source), () => now);

  Future<String> add({
    String currency = 'JPY',
    DateTime? date,
    bool provisional = true,
    FxSource fxSource = FxSource.ecb,
    double rate = 0.0061,
  }) {
    return repo.createExpense(
      tripId: tripId,
      amountMinor: 1200,
      currency: currency,
      baseAmountMinor: 732,
      fxRateToBase: rate,
      fxRateDate: DateTime.utc(2030, 4, 1),
      fxSource: fxSource,
      fxProvisional: provisional,
      category: ExpenseCategory.food,
      date: date ?? DateTime(2030, 4, 3),
    );
  }

  Future<Expense> get(String id) async => (await repo.watchExpense(id).first)!;

  test('con rete: cambio del giorno, importo nuovo, segno tolto', () async {
    final id = await add();
    source.rate = 0.0062;

    expect(await updater().run(), 1);

    final e = await get(id);
    expect(e.fxRateToBase, 0.0062);
    expect(e.fxRateDate, DateTime.utc(2030, 4, 3));
    expect(e.baseAmountMinor, 744);
    expect(e.fxProvisional, isFalse);
    expect(e.fxSource, FxSource.ecb);
  });

  test('offline: niente cambia e non lancia', () async {
    final id = await add();

    expect(await updater().run(), 0);

    final e = await get(id);
    expect(e.fxRateToBase, 0.0061);
    expect(e.baseAmountMinor, 732);
    expect(e.fxProvisional, isTrue);
  });

  test('nessuna spesa provvisoria: nessuna richiesta', () async {
    await add(provisional: false);
    await add(fxSource: FxSource.manual, provisional: false, rate: 0.007);
    source.rate = 0.0062;

    expect(await updater().run(), 0);
    expect(source.calls, isEmpty);
  });

  test(
    'spesa futura: resta provvisoria, poi si aggiorna il suo giorno',
    () async {
      final id = await add(date: DateTime(2030, 4, 9));
      source.rate = 0.0062;

      expect(await updater().run(), 0);
      expect(source.calls, isEmpty);
      expect((await get(id)).fxProvisional, isTrue);

      now = DateTime(2030, 4, 9, 18);
      expect(await updater().run(), 1);
      expect(source.calls, ['JPY>EUR@2030-04-09']);
      expect((await get(id)).fxProvisional, isFalse);
    },
  );

  test('spesa cancellata: non si aggiorna', () async {
    final id = await add();
    await repo.deleteExpense(id);
    source.rate = 0.0062;

    expect(await updater().run(), 0);
    expect(source.calls, isEmpty);
  });

  test('stessa coppia e giorno: una richiesta sola', () async {
    final a = await add();
    final b = await add();
    source.rate = 0.0062;

    expect(await updater().run(), 2);
    expect(source.calls, hasLength(1));
    expect((await get(a)).baseAmountMinor, 744);
    expect((await get(b)).baseAmountMinor, 744);
  });

  test('offline: dopo tre coppie andate a vuoto il giro si ferma', () async {
    for (var day = 1; day <= 5; day++) {
      await add(date: DateTime(2030, 4, day));
    }

    expect(await updater().run(), 0);
    expect(source.calls, hasLength(3));
  });

  test('una coppia senza cambio non blocca le altre', () async {
    // Il servizio non ha il 2 aprile (per esempio, fuori dallo storico).
    final missing = await add(date: DateTime(2030, 4, 2));
    final ok = await add(date: DateTime(2030, 4, 3));
    final skipping = _SkippingSource({'2030-04-02'})..rate = 0.0062;

    final updated = await ProvisionalRateUpdater(
      db,
      FxRateRepository(db, skipping),
      () => now,
    ).run();

    expect(updated, 1);
    expect((await get(missing)).fxProvisional, isTrue);
    expect((await get(ok)).fxProvisional, isFalse);
  });

  test('due giri insieme: una sola serie di richieste', () async {
    await add();
    source.rate = 0.0062;
    source.gate = Completer<void>();
    final u = updater();

    final first = u.run();
    final second = u.run();
    await Future<void>.delayed(Duration.zero);
    source.gate!.complete();

    expect(await first, 1);
    expect(await second, 1);
    expect(source.calls, hasLength(1));
  });

  test(
    'spesa modificata mentre si aspetta il cambio: non si sovrascrive',
    () async {
      final id = await add();
      source.rate = 0.0062;
      source.gate = Completer<void>();

      final running = updater().run();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      // Intanto l'utente salva un altro importo con un cambio a mano.
      await repo.updateExpense(
        id,
        amountMinor: 2400,
        currency: 'JPY',
        baseAmountMinor: 17,
        fxRateToBase: 0.007,
        fxRateDate: DateTime.utc(2030, 4, 3),
        fxSource: FxSource.manual,
        category: ExpenseCategory.food,
        date: DateTime(2030, 4, 3),
        payerId: null,
        split: null,
      );
      source.gate!.complete();

      expect(await running, 0);
      final e = await get(id);
      expect(e.amountMinor, 2400);
      expect(e.baseAmountMinor, 17);
      expect(e.fxRateToBase, 0.007);
      expect(e.fxSource, FxSource.manual);
    },
  );
}
