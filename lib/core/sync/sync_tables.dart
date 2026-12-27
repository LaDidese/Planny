import 'package:drift/drift.dart';

import '../database/app_database.dart';
import 'remote_store.dart';

/// Le colonne di sincronizzazione di una riga Drift, uguali per le 8
/// tabelle (come leggere i campi comuni di struct diverse in C).
typedef SyncMeta = ({
  SyncCollection collection,
  String tripId,
  String id,
  DateTime updatedAt,
  DateTime? pushedAt,
});

/// Una riga è "da inviare" se non è mai partita o se `updatedAt` è
/// cambiato da quando è partita.
///
/// Si confronta in Dart e con `!=`, non `<`: il trigger SQLite scrive i
/// millisecondi, Dart può tenere i microsecondi, e una modifica nello stesso
/// millisecondo dell'ultimo invio darebbe un `updatedAt` *minore* di
/// `pushedAt`. Il sincronizzatore scrive sempre `pushedAt = updatedAt`
/// esatto, quindi qualunque differenza vuol dire "cambiata".
bool isPending(SyncMeta meta) =>
    meta.pushedAt == null || meta.pushedAt != meta.updatedAt;

/// Valore di `pushedAt` che segna "da rimandare": il cloud ha una versione
/// più vecchia di quella del telefono (vedi `SyncEngine.applyRemote`).
/// Non è null, così un documento personale che era comune resta tale.
final kResendPushedAt = DateTime.utc(1970);

SyncMeta syncMeta(DataClass row) => switch (row) {
  Trip() => (
    collection: SyncCollection.trips,
    tripId: row.id,
    id: row.id,
    updatedAt: row.updatedAt,
    pushedAt: row.pushedAt,
  ),
  Member() => (
    collection: SyncCollection.members,
    tripId: row.tripId,
    id: row.id,
    updatedAt: row.updatedAt,
    pushedAt: row.pushedAt,
  ),
  Stop() => (
    collection: SyncCollection.stops,
    tripId: row.tripId,
    id: row.id,
    updatedAt: row.updatedAt,
    pushedAt: row.pushedAt,
  ),
  ItineraryItem() => (
    collection: SyncCollection.itineraryItems,
    tripId: row.tripId,
    id: row.id,
    updatedAt: row.updatedAt,
    pushedAt: row.pushedAt,
  ),
  ChecklistCategory() => (
    collection: SyncCollection.checklistCategories,
    tripId: row.tripId,
    id: row.id,
    updatedAt: row.updatedAt,
    pushedAt: row.pushedAt,
  ),
  ChecklistItem() => (
    collection: SyncCollection.checklistItems,
    tripId: row.tripId,
    id: row.id,
    updatedAt: row.updatedAt,
    pushedAt: row.pushedAt,
  ),
  Expense() => (
    collection: SyncCollection.expenses,
    tripId: row.tripId,
    id: row.id,
    updatedAt: row.updatedAt,
    pushedAt: row.pushedAt,
  ),
  Document() => (
    collection: SyncCollection.documents,
    tripId: row.tripId,
    id: row.id,
    updatedAt: row.updatedAt,
    pushedAt: row.pushedAt,
  ),
  _ => throw ArgumentError.value(row, 'row', 'tabella non sincronizzata'),
};

/// Accesso generico alle 8 tabelle sincronizzate, per raccolta.
class SyncTables {
  SyncTables(this._db);

  final AppDatabase _db;

  /// Ordine d'invio dentro un viaggio: prima il viaggio e i membri (le
  /// regole del cloud vogliono l'organizzatore insieme al viaggio), poi il
  /// resto; le categorie prima delle voci della checklist.
  static const order = [
    SyncCollection.trips,
    SyncCollection.members,
    SyncCollection.checklistCategories,
    SyncCollection.checklistItems,
    SyncCollection.stops,
    SyncCollection.itineraryItems,
    SyncCollection.expenses,
    SyncCollection.documents,
  ];

  TableInfo<Table, DataClass> table(SyncCollection collection) =>
      switch (collection) {
        SyncCollection.trips => _db.trips,
        SyncCollection.members => _db.members,
        SyncCollection.stops => _db.stops,
        SyncCollection.itineraryItems => _db.itineraryItems,
        SyncCollection.checklistCategories => _db.checklistCategories,
        SyncCollection.checklistItems => _db.checklistItems,
        SyncCollection.expenses => _db.expenses,
        SyncCollection.documents => _db.documents,
      };

  List<TableInfo<Table, DataClass>> get all => [
    for (final collection in order) table(collection),
  ];

  /// Le righe di [collection] del viaggio [tripId].
  Future<List<DataClass>> rowsOf(SyncCollection collection, String tripId) {
    final info = table(collection);
    return (_db.select(
      info,
    )..where((_) => _tripColumn(collection).equals(tripId))).get();
  }

  /// Cancella davvero (non in modo morbido) le righe di [collection] del
  /// viaggio [tripId]: solo per una copia da riscaricare.
  Future<void> deleteTrip(SyncCollection collection, String tripId) {
    final info = table(collection);
    return (_db.delete(
      info,
    )..where((_) => _tripColumn(collection).equals(tripId))).go();
  }

  /// La riga [id] di [collection] nel viaggio [tripId], o null.
  Future<DataClass?> find(SyncCollection collection, String tripId, String id) {
    final info = table(collection);
    return (_db.select(
      info,
    )..where((_) => _key(collection, tripId, id))).getSingleOrNull();
  }

  Future<void> insert(Insertable<DataClass> row, SyncCollection collection) =>
      _db.into(table(collection)).insert(row);

  /// Sostituisce le colonne presenti in [row] (le altre restano).
  Future<void> update(
    SyncCollection collection,
    String tripId,
    String id,
    Insertable<DataClass> row,
  ) => (_db.update(
    table(collection),
  )..where((_) => _key(collection, tripId, id))).write(row);

  /// Scrive solo `pushedAt`: il trigger di `updated_at` non scatta.
  Future<void> markPushed(SyncMeta meta, DateTime pushedAt) {
    final info = table(meta.collection);
    final isTrip = meta.collection == SyncCollection.trips;
    return _db.customUpdate(
      'UPDATE ${info.actualTableName} SET pushed_at = ? WHERE id = ?'
      '${isTrip ? '' : ' AND trip_id = ?'}',
      variables: [
        Variable.withDateTime(pushedAt),
        Variable.withString(meta.id),
        if (!isTrip) Variable.withString(meta.tripId),
      ],
      updates: {info},
      updateKind: UpdateKind.update,
    );
  }

  Expression<bool> _key(SyncCollection collection, String tripId, String id) {
    final info = table(collection);
    final idColumn = info.columnsByName['id']! as GeneratedColumn<String>;
    if (collection == SyncCollection.trips) return idColumn.equals(id);
    return idColumn.equals(id) & _tripColumn(collection).equals(tripId);
  }

  GeneratedColumn<String> _tripColumn(SyncCollection collection) =>
      table(collection).columnsByName[collection == SyncCollection.trips
              ? 'id'
              : 'trip_id']!
          as GeneratedColumn<String>;
}
