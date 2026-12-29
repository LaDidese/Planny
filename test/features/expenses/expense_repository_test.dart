import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expense_split.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/members/data/member_providers.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';

void main() {
  late AppDatabase db;
  late ExpenseRepository repo;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    repo = ExpenseRepository(db);
  });

  tearDown(() => db.close());

  Future<String> add({
    String tripId = 'viaggio',
    String currency = 'JPY',
    int amountMinor = 1200,
    required DateTime date,
    String? note,
    double rate = 0.0061,
    FxSource fxSource = FxSource.ecb,
    bool provisional = false,
  }) {
    return repo.createExpense(
      tripId: tripId,
      amountMinor: amountMinor,
      currency: currency,
      baseAmountMinor: 732,
      fxRateToBase: rate,
      fxRateDate: DateTime.utc(2027, 4, 1),
      fxSource: fxSource,
      fxProvisional: provisional,
      category: ExpenseCategory.food,
      date: date,
      note: note,
    );
  }

  test('watchExpenses: data più recente prima, poi creata più tardi', () async {
    final older = await add(date: DateTime(2027, 4, 1, 15, 30));
    final newer = await add(date: DateTime(2027, 4, 3));
    final sameDayLater = await add(date: DateTime(2027, 4, 3));
    await add(tripId: 'altro', date: DateTime(2027, 4, 5));

    final list = await repo.watchExpenses('viaggio').first;
    expect(list.map((e) => e.id), [sameDayLater, newer, older]);
    // La data si salva come mezzanotte UTC del giorno.
    expect(list.last.date, DateTime.utc(2027, 4, 1));
  });

  test('deleteExpense la toglie dall’elenco (cancellazione morbida)', () async {
    final id = await add(date: DateTime(2027, 4, 1));
    await repo.deleteExpense(id);

    expect(await repo.watchExpenses('viaggio').first, isEmpty);
    expect(await repo.watchExpense(id).first, isNull);
    final row = await (db.select(db.expenses)).getSingle();
    expect(row.deletedAt, isNotNull);
  });

  test(
    'nota di soli spazi si salva null, le altre senza spazi ai lati',
    () async {
      final blank = await add(date: DateTime(2027, 4, 1), note: '  ');
      final text = await add(date: DateTime(2027, 4, 1), note: ' Ramen ');

      expect((await repo.watchExpense(blank).first)!.note, isNull);
      expect((await repo.watchExpense(text).first)!.note, 'Ramen');
    },
  );

  test('updateExpense cambia i campi e updatedAt', () async {
    final id = await add(date: DateTime(2027, 4, 1));
    final before = (await repo.watchExpense(id).first)!;
    await Future<void>.delayed(const Duration(milliseconds: 5));

    await repo.updateExpense(
      id,
      amountMinor: 1250,
      currency: 'EUR',
      baseAmountMinor: 1250,
      fxRateToBase: 1,
      fxRateDate: DateTime.utc(2027, 4, 2),
      fxSource: FxSource.identity,
      category: ExpenseCategory.transport,
      date: DateTime(2027, 4, 2, 9),
      note: '',
      receiptFileName: 'r.jpg',
      payerId: null,
      split: null,
    );

    final after = (await repo.watchExpense(id).first)!;
    expect(after.amountMinor, 1250);
    expect(after.currency, 'EUR');
    expect(after.fxSource, FxSource.identity);
    expect(after.category, ExpenseCategory.transport);
    expect(after.date, DateTime.utc(2027, 4, 2));
    expect(after.note, isNull);
    expect(after.receiptFileName, 'r.jpg');
    expect(after.updatedAt.isAfter(before.updatedAt), isTrue);
  });

  test(
    'lastCurrency: valuta dell’ultima spesa creata, anche se modificata',
    () async {
      expect(await repo.lastCurrency('viaggio'), isNull);
      final first = await add(currency: 'JPY', date: DateTime(2027, 4, 5));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final last = await add(currency: 'KRW', date: DateTime(2027, 4, 1));
      expect(await repo.lastCurrency('viaggio'), 'KRW');

      // Modificare quella vecchia non la rende "l'ultima".
      await repo.updateExpense(
        first,
        amountMinor: 1300,
        currency: 'JPY',
        baseAmountMinor: 793,
        fxRateToBase: 0.0061,
        fxRateDate: DateTime.utc(2027, 4, 1),
        fxSource: FxSource.ecb,
        category: ExpenseCategory.food,
        date: DateTime(2027, 4, 5),
        payerId: null,
        split: null,
      );
      expect(await repo.lastCurrency('viaggio'), 'KRW');

      // Le cancellate non contano.
      await repo.deleteExpense(last);
      expect(await repo.lastCurrency('viaggio'), 'JPY');
    },
  );

  test('usedCurrencies: senza doppioni e senza cancellate', () async {
    await add(currency: 'JPY', date: DateTime(2027, 4, 1));
    await add(currency: 'JPY', date: DateTime(2027, 4, 2));
    await add(currency: 'EUR', date: DateTime(2027, 4, 2));
    final gone = await add(currency: 'USD', date: DateTime(2027, 4, 2));
    await repo.deleteExpense(gone);

    expect((await repo.usedCurrencies('viaggio'))..sort(), ['EUR', 'JPY']);
  });

  test(
    'lastManualRate: ultimo cambio a mano per la valuta nel viaggio',
    () async {
      expect(await repo.lastManualRate('viaggio', 'VND'), isNull);
      await add(
        currency: 'VND',
        date: DateTime(2027, 4, 1),
        rate: 0.00004,
        fxSource: FxSource.manual,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final last = await add(
        currency: 'VND',
        date: DateTime(2027, 4, 1),
        rate: 0.00005,
        fxSource: FxSource.manual,
      );
      // Un cambio BCE, un'altra valuta o un altro viaggio non contano.
      await add(currency: 'VND', date: DateTime(2027, 4, 2));
      await add(
        currency: 'THB',
        date: DateTime(2027, 4, 2),
        rate: 0.03,
        fxSource: FxSource.manual,
      );
      await add(
        tripId: 'altro',
        currency: 'VND',
        date: DateTime(2027, 4, 2),
        rate: 0.00009,
        fxSource: FxSource.manual,
      );

      expect(await repo.lastManualRate('viaggio', 'VND'), 0.00005);

      await repo.deleteExpense(last);
      expect(await repo.lastManualRate('viaggio', 'VND'), 0.00004);
    },
  );

  test(
    'fxProvisional: si salva e provisionalExpenses trova solo quelle',
    () async {
      final normal = await add(date: DateTime(2027, 4, 1));
      final provisional = await add(
        date: DateTime(2027, 4, 2),
        provisional: true,
      );
      final otherTrip = await add(
        tripId: 'altro',
        date: DateTime(2027, 4, 2),
        provisional: true,
      );
      final gone = await add(date: DateTime(2027, 4, 3), provisional: true);
      await repo.deleteExpense(gone);

      final found = await repo.provisionalExpenses();
      expect(found.map((e) => e.id).toSet(), {provisional, otherTrip});
      expect((await repo.watchExpense(normal).first)!.fxProvisional, isFalse);
    },
  );

  test('applyFreshRate: cambio, giorno e importo nuovi, segno tolto', () async {
    final id = await add(date: DateTime(2027, 4, 2), provisional: true);
    final before = (await repo.watchExpense(id).first)!;
    await Future<void>.delayed(const Duration(milliseconds: 5));

    await repo.applyFreshRate(
      id,
      expectedUpdatedAt: before.updatedAt,
      fxRateToBase: 0.0062,
      fxRateDate: DateTime.utc(2027, 4, 2),
      baseAmountMinor: 744,
    );

    final after = (await repo.watchExpense(id).first)!;
    expect(after.fxRateToBase, 0.0062);
    expect(after.fxRateDate, DateTime.utc(2027, 4, 2));
    expect(after.baseAmountMinor, 744);
    expect(after.fxProvisional, isFalse);
    expect(after.updatedAt.isAfter(before.updatedAt), isTrue);
    expect(after.amountMinor, before.amountMinor);
  });

  test(
    'applyFreshRate: se la spesa è cambiata nel frattempo non scrive',
    () async {
      final id = await add(date: DateTime(2027, 4, 2), provisional: true);
      final read = (await repo.watchExpense(id).first)!;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await repo.updateExpense(
        id,
        amountMinor: 2400,
        currency: 'JPY',
        baseAmountMinor: 1464,
        fxRateToBase: 0.0061,
        fxRateDate: DateTime.utc(2027, 4, 1),
        fxSource: FxSource.ecb,
        fxProvisional: true,
        category: ExpenseCategory.food,
        date: DateTime(2027, 4, 2),
        payerId: null,
        split: null,
      );

      final written = await repo.applyFreshRate(
        id,
        expectedUpdatedAt: read.updatedAt,
        fxRateToBase: 0.0062,
        fxRateDate: DateTime.utc(2027, 4, 2),
        baseAmountMinor: 744,
      );

      expect(written, isFalse);
      final e = (await repo.watchExpense(id).first)!;
      expect(e.baseAmountMinor, 1464);
      expect(e.fxProvisional, isTrue);
    },
  );

  const split = ExpenseSplit(
    payerName: 'Davide',
    mode: SplitMode.equal,
    members: [
      SplitMember(id: 'uidA', name: 'Davide'),
      SplitMember(id: 'uidB', name: 'Anna'),
    ],
  );

  Future<String> addShared({bool provisional = false}) {
    return repo.createExpense(
      tripId: 'viaggio',
      amountMinor: 1200,
      currency: 'JPY',
      baseAmountMinor: 732,
      fxRateToBase: 0.0061,
      fxRateDate: DateTime.utc(2027, 4, 1),
      fxSource: FxSource.ecb,
      fxProvisional: provisional,
      category: ExpenseCategory.food,
      date: DateTime(2027, 4, 1),
      payerId: 'uidA',
      split: split,
    );
  }

  Future<void> update(
    String id, {
    required String? payerId,
    required ExpenseSplit? split,
  }) {
    return repo.updateExpense(
      id,
      amountMinor: 2400,
      currency: 'JPY',
      baseAmountMinor: 1464,
      fxRateToBase: 0.0061,
      fxRateDate: DateTime.utc(2027, 4, 1),
      fxSource: FxSource.ecb,
      category: ExpenseCategory.food,
      date: DateTime(2027, 4, 1),
      payerId: payerId,
      split: split,
    );
  }

  test('createExpense salva payerId e split codificato', () async {
    final id = await addShared();

    final e = (await repo.watchExpense(id).first)!;
    expect(e.kind, ExpenseKind.expense);
    expect(e.payerId, 'uidA');
    expect(e.split, split.encode());

    final plain = await add(date: DateTime(2027, 4, 1));
    final p = (await repo.watchExpense(plain).first)!;
    expect(p.payerId, isNull);
    expect(p.split, isNull);
  });

  test(
    'updateExpense cambia insieme importo, payerId e split in una scrittura',
    () async {
      final id = await addShared();
      final before = (await repo.watchExpense(id).first)!;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      var writes = 0;
      final sub = db.tableUpdates().listen((_) => writes++);
      const other = ExpenseSplit(
        payerName: 'Anna',
        mode: SplitMode.equal,
        members: [SplitMember(id: 'uidB', name: 'Anna')],
      );

      await update(id, payerId: 'uidB', split: other);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(writes, 1);
      final after = (await repo.watchExpense(id).first)!;
      expect(after.amountMinor, 2400);
      expect(after.payerId, 'uidB');
      expect(after.split, other.encode());
      expect(after.updatedAt.isAfter(before.updatedAt), isTrue);
    },
  );

  test('updateExpense con payerId null e split null li svuota', () async {
    final id = await addShared();

    await update(id, payerId: null, split: null);

    final e = (await repo.watchExpense(id).first)!;
    expect(e.payerId, isNull);
    expect(e.split, isNull);
  });

  test(
    'updateExpense con keepPayerAndSplit non tocca payerId né split',
    () async {
      final id = await addShared();
      // Una divisione scritta da una versione futura, che qui non si legge.
      await (db.update(db.expenses)..where((e) => e.id.equals(id))).write(
        const ExpensesCompanion(split: Value('{"futuro":true}')),
      );

      await repo.updateExpense(
        id,
        amountMinor: 2400,
        currency: 'JPY',
        baseAmountMinor: 1464,
        fxRateToBase: 0.0061,
        fxRateDate: DateTime.utc(2027, 4, 1),
        fxSource: FxSource.ecb,
        category: ExpenseCategory.food,
        date: DateTime(2027, 4, 1),
        payerId: null,
        split: null,
        keepPayerAndSplit: true,
      );

      final e = (await repo.watchExpense(id).first)!;
      expect(e.amountMinor, 2400);
      expect(e.payerId, 'uidA');
      expect(e.split, '{"futuro":true}');
    },
  );

  Future<String> settle() {
    return repo.createSettlement(
      tripId: 'viaggio',
      fromId: 'uidB',
      fromName: 'Anna',
      toId: 'uidA',
      toName: 'Davide',
      amountMinor: 3333,
      currency: 'EUR',
      date: DateTime(2027, 4, 2, 23, 30),
      addedBy: 'uidB',
    );
  }

  test('createSettlement crea un rimborso identity, other, pagato da chi dà, '
      'diviso su chi riceve', () async {
    final id = await settle();

    final e = (await repo.watchExpense(id).first)!;
    expect(e.kind, ExpenseKind.settlement);
    expect(e.tripId, 'viaggio');
    expect(e.amountMinor, 3333);
    expect(e.baseAmountMinor, 3333);
    expect(e.currency, 'EUR');
    expect(e.fxSource, FxSource.identity);
    expect(e.fxRateToBase, 1);
    expect(e.fxProvisional, isFalse);
    expect(e.date, DateTime.utc(2027, 4, 2));
    expect(e.fxRateDate, DateTime.utc(2027, 4, 2));
    expect(e.category, ExpenseCategory.other);
    expect(e.payerId, 'uidB');
    expect(e.addedBy, 'uidB');
    expect(
      ExpenseSplit.tryDecode(e.split),
      const ExpenseSplit(
        payerName: 'Anna',
        mode: SplitMode.equal,
        members: [SplitMember(id: 'uidA', name: 'Davide')],
      ),
    );
  });

  test('updateSettlement cambia persone, importo e giorno', () async {
    final id = await settle();
    final before = (await repo.watchExpense(id).first)!;
    await Future<void>.delayed(const Duration(milliseconds: 5));

    await repo.updateSettlement(
      id,
      fromId: 'uidC',
      fromName: 'Luca',
      toId: 'uidB',
      toName: 'Anna',
      amountMinor: 1000,
      date: DateTime(2027, 4, 3, 18),
    );

    final e = (await repo.watchExpense(id).first)!;
    expect(e.kind, ExpenseKind.settlement);
    expect(e.amountMinor, 1000);
    expect(e.baseAmountMinor, 1000);
    expect(e.currency, 'EUR');
    expect(e.date, DateTime.utc(2027, 4, 3));
    expect(e.fxRateDate, DateTime.utc(2027, 4, 3));
    expect(e.payerId, 'uidC');
    expect(
      ExpenseSplit.tryDecode(e.split),
      const ExpenseSplit(
        payerName: 'Luca',
        mode: SplitMode.equal,
        members: [SplitMember(id: 'uidB', name: 'Anna')],
      ),
    );
    expect(e.addedBy, 'uidB');
    expect(e.updatedAt.isAfter(before.updatedAt), isTrue);
  });

  test(
    'updateSettlement con l’id di una spesa normale non cambia niente',
    () async {
      final id = await add(date: DateTime(2027, 4, 1));
      final before = (await repo.watchExpense(id).first)!;
      await Future<void>.delayed(const Duration(milliseconds: 5));

      await repo.updateSettlement(
        id,
        fromId: 'uidC',
        fromName: 'Luca',
        toId: 'uidB',
        toName: 'Anna',
        amountMinor: 1000,
        date: DateTime(2027, 4, 3),
      );

      final after = (await repo.watchExpense(id).first)!;
      expect(after, before);
    },
  );

  test('provisionalExpenses ignora i rimborsi', () async {
    final id = await settle();
    await (db.update(db.expenses)..where((e) => e.id.equals(id))).write(
      const ExpensesCompanion(fxProvisional: Value(true)),
    );

    expect(await repo.provisionalExpenses(), isEmpty);
  });

  test('applyFreshRate su una spesa divisa: split e payerId restano, cambia '
      'solo base', () async {
    final id = await addShared(provisional: true);
    final before = (await repo.watchExpense(id).first)!;

    final written = await repo.applyFreshRate(
      id,
      expectedUpdatedAt: before.updatedAt,
      fxRateToBase: 0.0062,
      fxRateDate: DateTime.utc(2027, 4, 1),
      baseAmountMinor: 744,
    );

    expect(written, isTrue);
    final after = (await repo.watchExpense(id).first)!;
    expect(after.baseAmountMinor, 744);
    expect(after.amountMinor, before.amountMinor);
    expect(after.payerId, 'uidA');
    expect(after.split, before.split);
  });

  test(
    'dopo un rimborso lastCurrency resta la valuta dell’ultima spesa',
    () async {
      await add(currency: 'JPY', date: DateTime(2027, 4, 1));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await settle(); // in EUR, creato dopo

      expect(await repo.lastCurrency('viaggio'), 'JPY');
      expect(await repo.usedCurrencies('viaggio'), ['JPY']);
    },
  );

  test('removedMembersProvider elenca solo i membri cancellati', () async {
    Future<void> member(
      String uid, {
      String tripId = 'viaggio',
      bool removed = false,
    }) => db
        .into(db.members)
        .insert(
          MembersCompanion.insert(
            id: Value(uid),
            tripId: tripId,
            uid: uid,
            displayName: uid,
            role: MemberRole.participant,
            deletedAt: Value(removed ? DateTime.utc(2027, 4, 2) : null),
          ),
        );
    await member('attivo');
    await member('uscito', removed: true);
    await member('altrove', tripId: 'altro', removed: true);
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    container.listen(removedMembersProvider('viaggio'), (_, _) {});

    final removed = await container.read(
      removedMembersProvider('viaggio').future,
    );

    expect(removed.map((m) => m.id), ['uscito']);
  });
}
