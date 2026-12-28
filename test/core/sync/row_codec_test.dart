import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/row_codec.dart';
import 'package:tplanner/features/checklist/data/checklist_tables.dart';
import 'package:tplanner/features/documents/data/documents_table.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/itinerary/data/itinerary_items_table.dart';
import 'package:tplanner/features/members/data/members_table.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  // Date con i millisecondi, per vedere che non si perdono.
  final created = DateTime.utc(2027, 1, 2, 3, 4, 5, 6);
  final updated = DateTime.utc(2027, 1, 3, 4, 5, 6, 7);
  final deleted = DateTime.utc(2027, 1, 4);
  final pushed = DateTime.utc(2027, 1, 1);
  final day = DateTime.utc(2027, 4, 1);

  /// Decodifica [remote], scrive il risultato nel database vuoto e rilegge la
  /// riga: così si vede quello che arriverà davvero sul telefono.
  Future<D> store<T extends Table, D>(
    TableInfo<T, D> table,
    RemoteRow remote,
  ) async {
    await db.into(table).insert(RowCodec.fromRemote(remote) as Insertable<D>);
    return db.select(table).getSingle();
  }

  /// Guardia sulle colonne: `data` ha tutti i campi di [row] meno quelli
  /// locali, così una colonna aggiunta in futuro non si perde in silenzio.
  void expectAllColumns(DataClass row, {Set<String> local = const {}}) {
    expect(
      RowCodec.toRemote(row).data.keys.toSet(),
      row.toJson().keys.toSet().difference({'pushedAt', ...local}),
    );
  }

  /// Le chiavi di `data`: nessun campo che vale solo su questo telefono.
  void expectNoLocalFields(RemoteRow remote) {
    for (final key in [
      'pushedAt',
      'archivedAt',
      'sharedAt',
      'accountUid',
      'remoteRemovedAt',
      'coverImage',
    ]) {
      expect(remote.data.containsKey(key), isFalse, reason: key);
    }
  }

  test('viaggio: andata e ritorno senza i campi locali', () async {
    final trip = Trip(
      id: 't1',
      createdAt: created,
      updatedAt: updated,
      deletedAt: deleted,
      pushedAt: pushed,
      title: 'Giappone',
      destination: 'Tokyo',
      startDate: day,
      endDate: day.add(const Duration(days: 10)),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'EUR',
      coverImage: 'cover.jpg',
      archivedAt: pushed,
      sharedAt: pushed,
      accountUid: 'u1',
      remoteRemovedAt: pushed,
    );

    final remote = RowCodec.toRemote(trip);
    expectAllColumns(
      trip,
      local: {
        'archivedAt',
        'sharedAt',
        'accountUid',
        'remoteRemovedAt',
        'coverImage',
      },
    );

    expect(remote.collection, SyncCollection.trips);
    expect(remote.tripId, 't1');
    expect(remote.id, 't1');
    expect(remote.data['updatedAt'], updated);
    expect(remote.data.containsKey('tripId'), isFalse);
    expectNoLocalFields(remote);
    expect(
      await store(db.trips, remote),
      trip.copyWith(
        pushedAt: Value(updated),
        coverImage: const Value(null),
        archivedAt: const Value(null),
        sharedAt: const Value(null),
        accountUid: const Value(null),
        remoteRemovedAt: const Value(null),
      ),
    );
  });

  test('membro: andata e ritorno', () async {
    final member = Member(
      id: 'u1',
      createdAt: created,
      updatedAt: updated,
      pushedAt: pushed,
      tripId: 't1',
      uid: 'u1',
      displayName: 'Davide',
      role: MemberRole.organizer,
    );

    final remote = RowCodec.toRemote(member);
    expectAllColumns(member);

    expect(remote.collection, SyncCollection.members);
    expect(remote.tripId, 't1');
    expect(remote.data['role'], 'organizer');
    expect(remote.data.containsKey('deletedAt'), isTrue);
    expectNoLocalFields(remote);
    expect(
      await store(db.members, remote),
      member.copyWith(pushedAt: Value(updated)),
    );
  });

  test('tappa: andata e ritorno, coordinate anche se intere', () async {
    final stop = Stop(
      id: 's1',
      createdAt: created,
      updatedAt: updated,
      pushedAt: pushed,
      tripId: 't1',
      name: 'Kyoto',
      arrivalDate: day,
      departureDate: day,
      notes: 'templi',
      lat: 35,
      lng: 135.5,
    );

    final remote = RowCodec.toRemote(stop);
    expectAllColumns(stop);

    expect(remote.collection, SyncCollection.stops);
    expectNoLocalFields(remote);
    // Dal cloud un numero senza decimali può tornare come intero.
    final fromCloud = RemoteRow(
      collection: remote.collection,
      tripId: remote.tripId,
      id: remote.id,
      data: {...remote.data, 'lat': 35},
    );
    expect(
      await store(db.stops, fromCloud),
      stop.copyWith(pushedAt: Value(updated)),
    );
  });

  test('voce dell’itinerario: andata e ritorno', () async {
    final item = ItineraryItem(
      id: 'i1',
      createdAt: created,
      updatedAt: updated,
      pushedAt: pushed,
      tripId: 't1',
      date: day,
      startMinutes: 492,
      kind: ItemKind.transport,
      title: 'Treno',
      place: 'Tokyo Station',
      notes: '',
    );

    final remote = RowCodec.toRemote(item);
    expectAllColumns(item);

    expect(remote.collection, SyncCollection.itineraryItems);
    expect(remote.data['kind'], 'transport');
    expectNoLocalFields(remote);
    expect(
      await store(db.itineraryItems, remote),
      item.copyWith(pushedAt: Value(updated)),
    );
  });

  test('categoria della checklist: andata e ritorno', () async {
    final category = ChecklistCategory(
      id: 'c1',
      createdAt: created,
      updatedAt: updated,
      pushedAt: pushed,
      tripId: 't1',
      name: 'during',
      kind: ChecklistCategoryKind.during,
      position: 1,
      sortMode: 'manual',
    );

    final remote = RowCodec.toRemote(category);
    expectAllColumns(category);

    expect(remote.collection, SyncCollection.checklistCategories);
    expect(remote.data['kind'], 'during');
    expectNoLocalFields(remote);
    expect(
      await store(db.checklistCategories, remote),
      category.copyWith(pushedAt: Value(updated)),
    );
  });

  test('voce della checklist: andata e ritorno', () async {
    final item = ChecklistItem(
      id: 'k1',
      createdAt: created,
      updatedAt: updated,
      pushedAt: pushed,
      tripId: 't1',
      categoryId: 'c1',
      title: 'Passaporto',
      dueDate: day,
      assigneeId: 'u1',
      done: true,
      completedAt: updated,
      position: 3,
    );

    final remote = RowCodec.toRemote(item);
    expectAllColumns(item);

    expect(remote.collection, SyncCollection.checklistItems);
    expectNoLocalFields(remote);
    expect(
      await store(db.checklistItems, remote),
      item.copyWith(pushedAt: Value(updated)),
    );
  });

  test('spesa: andata e ritorno, importi interi', () async {
    final expense = Expense(
      id: 'e1',
      createdAt: created,
      updatedAt: updated,
      pushedAt: pushed,
      tripId: 't1',
      amountMinor: 1200,
      currency: 'JPY',
      baseAmountMinor: 750,
      fxRateToBase: 0.00625,
      fxRateDate: day,
      fxSource: FxSource.ecb,
      fxProvisional: true,
      category: ExpenseCategory.food,
      date: day,
      note: 'ramen',
      receiptFileName: 'e1.jpg',
      payerId: 'u1',
      addedBy: 'u1',
      kind: ExpenseKind.expense,
    );

    final remote = RowCodec.toRemote(expense);
    expectAllColumns(expense);

    expect(remote.collection, SyncCollection.expenses);
    expect(remote.data['amountMinor'], isA<int>());
    expect(remote.data['fxSource'], 'ecb');
    expect(remote.data['category'], 'food');
    expectNoLocalFields(remote);
    expect(
      await store(db.expenses, remote),
      expense.copyWith(pushedAt: Value(updated)),
    );
  });

  Expense sharedExpense() => Expense(
    id: 'e1',
    createdAt: created,
    updatedAt: updated,
    pushedAt: pushed,
    tripId: 't1',
    amountMinor: 1200,
    currency: 'EUR',
    baseAmountMinor: 1200,
    fxRateToBase: 1,
    fxRateDate: day,
    fxSource: FxSource.identity,
    fxProvisional: false,
    category: ExpenseCategory.other,
    date: day,
    payerId: 'u1',
    addedBy: 'u1',
    kind: ExpenseKind.settlement,
    split:
        '{"payerName":"Anna","mode":"equal",'
        '"members":[{"id":"u2","name":"Bea"}]}',
  );

  RemoteRow withData(RemoteRow remote, Map<String, Object?> data) => RemoteRow(
    collection: remote.collection,
    tripId: remote.tripId,
    id: remote.id,
    data: data,
  );

  test('spesa: andata e ritorno con kind settlement e split', () async {
    final expense = sharedExpense();

    final remote = RowCodec.toRemote(expense);
    expectAllColumns(expense);

    expect(remote.data['kind'], 'settlement');
    expect(remote.data['split'], expense.split);
    expect(
      await store(db.expenses, remote),
      expense.copyWith(pushedAt: Value(updated)),
    );
  });

  test('spesa: riga senza kind vale expense', () async {
    final remote = RowCodec.toRemote(sharedExpense());

    final stored = await store(
      db.expenses,
      withData(
        remote,
        {...remote.data}
          ..remove('kind')
          ..remove('split'),
      ),
    );

    expect(stored.kind, ExpenseKind.expense);
    expect(stored.split, isNull);
  });

  test('spesa: split non stringa diventa null', () async {
    final remote = RowCodec.toRemote(sharedExpense());

    final stored = await store(
      db.expenses,
      withData(remote, {...remote.data, 'split': 42}),
    );

    expect(stored.split, isNull);
  });

  test('spesa: kind sconosciuto dà FormatException', () {
    final remote = RowCodec.toRemote(sharedExpense());

    expect(
      () => RowCodec.fromRemote(
        withData(remote, {...remote.data, 'kind': 'regalo'}),
      ),
      throwsFormatException,
    );
  });

  test('documento comune: andata e ritorno', () async {
    final document = Document(
      id: 'd1',
      createdAt: created,
      updatedAt: updated,
      pushedAt: pushed,
      tripId: 't1',
      title: 'Biglietto',
      kind: DocumentKind.pdf,
      fileName: 'd1.pdf',
      itemId: 'i1',
      checklistItemId: 'k1',
      expiresAt: day,
      shared: true,
      addedBy: 'u1',
    );

    final remote = RowCodec.toRemote(document);
    expectAllColumns(document);

    expect(remote.collection, SyncCollection.documents);
    expect(remote.data['kind'], 'pdf');
    expectNoLocalFields(remote);
    expect(
      await store(db.documents, remote),
      document.copyWith(pushedAt: Value(updated)),
    );
  });

  test('lapide di un documento: i campi che mancano restano assenti', () async {
    final tombstone = RemoteRow(
      collection: SyncCollection.documents,
      tripId: 't1',
      id: 'd1',
      data: {
        'id': 'd1',
        'tripId': 't1',
        'shared': false,
        'deletedAt': deleted,
        'updatedAt': updated,
        'createdAt': created,
        'addedBy': 'u2',
      },
    );

    final companion = RowCodec.documentFromRemote(tombstone);

    expect(companion.title.present, isFalse);
    expect(companion.kind.present, isFalse);
    expect(companion.fileName.present, isFalse);
    expect(companion.itemId.present, isFalse);
    expect(companion.checklistItemId.present, isFalse);
    expect(companion.expiresAt.present, isFalse);
    expect(companion.deletedAt, Value<DateTime?>(deleted));
    expect(companion.pushedAt, Value<DateTime?>(updated));

    // Applicata a un documento che c'è già: cambiano solo i campi arrivati.
    await db
        .into(db.documents)
        .insert(
          DocumentsCompanion.insert(
            id: const Value('d1'),
            tripId: 't1',
            title: 'Biglietto',
            kind: DocumentKind.pdf,
            fileName: 'd1.pdf',
            shared: const Value(true),
          ),
        );
    await (db.update(
      db.documents,
    )..where((d) => d.id.equals('d1'))).write(companion);
    final row = await db.select(db.documents).getSingle();
    expect(row.title, 'Biglietto');
    expect(row.fileName, 'd1.pdf');
    expect(row.shared, isFalse);
    expect(row.deletedAt, deleted);
    expect(row.updatedAt, updated);
    expect(row.pushedAt, updated);
  });

  test('un campo presente e null svuota la colonna già piena', () async {
    await db
        .into(db.checklistItems)
        .insert(
          ChecklistItemsCompanion.insert(
            id: const Value('k1'),
            tripId: 't1',
            categoryId: 'c1',
            title: 'Passaporto',
            dueDate: Value(day),
            deletedAt: Value(deleted),
          ),
        );
    final companion = RowCodec.checklistItemFromRemote(
      RemoteRow(
        collection: SyncCollection.checklistItems,
        tripId: 't1',
        id: 'k1',
        data: {'updatedAt': updated, 'dueDate': null, 'deletedAt': null},
      ),
    );

    await (db.update(
      db.checklistItems,
    )..where((i) => i.id.equals('k1'))).write(companion);

    final row = await db.select(db.checklistItems).getSingle();
    expect(row.dueDate, isNull);
    expect(row.deletedAt, isNull);
    expect(row.title, 'Passaporto');
  });

  test('dati del cloud non leggibili: FormatException con raccolta e id', () {
    final bad = <String, Map<String, Object?>>{
      'enum sconosciuto': {'updatedAt': updated, 'category': 'boh'},
      'updatedAt mancante': {},
      'tipo sbagliato': {'updatedAt': updated, 'amountMinor': '12'},
      'data non valida': {'updatedAt': updated, 'date': 'ieri'},
    };
    for (final MapEntry(key: reason, value: data) in bad.entries) {
      expect(
        () => RowCodec.fromRemote(
          RemoteRow(
            collection: SyncCollection.expenses,
            tripId: 't1',
            id: 'e1',
            data: data,
          ),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('expenses/e1'),
          ),
        ),
        reason: reason,
      );
    }
  });

  test('le date in data sono UTC', () {
    final local = DateTime(2027, 1, 1, 12);
    final member = Member(
      id: 'u1',
      createdAt: local,
      updatedAt: local,
      tripId: 't1',
      uid: 'u1',
      displayName: 'Davide',
      role: MemberRole.participant,
    );

    final date = RowCodec.toRemote(member).data['updatedAt']! as DateTime;

    expect(date.isUtc, isTrue);
    expect(date.isAtSameMomentAs(local), isTrue);
  });

  test('una riga non sincronizzata non si codifica', () {
    final setting = AppSetting(key: 'k', value: 'v');
    expect(() => RowCodec.toRemote(setting), throwsArgumentError);
  });
}
