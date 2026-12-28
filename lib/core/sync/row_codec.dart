import 'package:drift/drift.dart';

import '../../features/checklist/data/checklist_tables.dart';
import '../../features/documents/data/documents_table.dart';
import '../../features/expenses/data/expenses_table.dart';
import '../../features/itinerary/data/itinerary_items_table.dart';
import '../../features/members/data/members_table.dart';
import '../database/app_database.dart';
import 'remote_store.dart';

/// Traduce le righe di Drift in righe del cloud e viceversa.
///
/// I nomi dei campi sono i nomi Dart delle colonne, le date [DateTime] UTC,
/// gli enum il loro `name`. I campi che valgono solo su questo telefono
/// (`pushedAt`; per i viaggi anche `archivedAt`, `sharedAt`, `accountUid`,
/// `remoteRemovedAt` e `coverImage`, il percorso di un file: i file non si
/// sincronizzano) non partono.
///
/// In lettura un campo che manca in `data` diventa `Value.absent()` (la
/// "lapide" di un documento non ha titolo né file), uno presente e null
/// svuota la colonna. Ogni riga letta ha `pushedAt = updatedAt`: è già nel
/// cloud, non va rimandata.
///
/// Dati del cloud non leggibili (enum sconosciuto, `updatedAt` mancante, tipo
/// sbagliato) danno [FormatException] con raccolta e ID.
abstract final class RowCodec {
  /// La riga del cloud di [row], che dev'essere di una tabella sincronizzata.
  ///
  /// Non controlla se il documento è comune: spetta al sincronizzatore.
  static RemoteRow toRemote(DataClass row) => switch (row) {
    Trip() => _row(SyncCollection.trips, row.id, row.id, {
      ..._common(row.id, row.createdAt, row.updatedAt, row.deletedAt),
      'title': row.title,
      'destination': row.destination,
      'startDate': row.startDate.toUtc(),
      'endDate': row.endDate.toUtc(),
      'timeZone': row.timeZone,
      'baseCurrency': row.baseCurrency,
    }),
    Member() => _row(SyncCollection.members, row.tripId, row.id, {
      ..._common(row.id, row.createdAt, row.updatedAt, row.deletedAt),
      'tripId': row.tripId,
      'uid': row.uid,
      'displayName': row.displayName,
      'role': row.role.name,
    }),
    Stop() => _row(SyncCollection.stops, row.tripId, row.id, {
      ..._common(row.id, row.createdAt, row.updatedAt, row.deletedAt),
      'tripId': row.tripId,
      'name': row.name,
      'arrivalDate': row.arrivalDate.toUtc(),
      'departureDate': row.departureDate.toUtc(),
      'notes': row.notes,
      'lat': row.lat,
      'lng': row.lng,
    }),
    ItineraryItem() => _row(SyncCollection.itineraryItems, row.tripId, row.id, {
      ..._common(row.id, row.createdAt, row.updatedAt, row.deletedAt),
      'tripId': row.tripId,
      'date': row.date.toUtc(),
      'startMinutes': row.startMinutes,
      'kind': row.kind.name,
      'title': row.title,
      'place': row.place,
      'notes': row.notes,
    }),
    ChecklistCategory() => _row(
      SyncCollection.checklistCategories,
      row.tripId,
      row.id,
      {
        ..._common(row.id, row.createdAt, row.updatedAt, row.deletedAt),
        'tripId': row.tripId,
        'name': row.name,
        'kind': row.kind.name,
        'position': row.position,
        'sortMode': row.sortMode,
      },
    ),
    ChecklistItem() => _row(SyncCollection.checklistItems, row.tripId, row.id, {
      ..._common(row.id, row.createdAt, row.updatedAt, row.deletedAt),
      'tripId': row.tripId,
      'categoryId': row.categoryId,
      'title': row.title,
      'dueDate': row.dueDate?.toUtc(),
      'assigneeId': row.assigneeId,
      'done': row.done,
      'completedAt': row.completedAt?.toUtc(),
      'position': row.position,
    }),
    Expense() => _row(SyncCollection.expenses, row.tripId, row.id, {
      ..._common(row.id, row.createdAt, row.updatedAt, row.deletedAt),
      'tripId': row.tripId,
      'amountMinor': row.amountMinor,
      'currency': row.currency,
      'baseAmountMinor': row.baseAmountMinor,
      'fxRateToBase': row.fxRateToBase,
      'fxRateDate': row.fxRateDate.toUtc(),
      'fxSource': row.fxSource.name,
      'fxProvisional': row.fxProvisional,
      'category': row.category.name,
      'date': row.date.toUtc(),
      'note': row.note,
      'receiptFileName': row.receiptFileName,
      'payerId': row.payerId,
      'kind': row.kind.name,
      'split': row.split,
      'addedBy': row.addedBy,
    }),
    Document() => _row(SyncCollection.documents, row.tripId, row.id, {
      ..._common(row.id, row.createdAt, row.updatedAt, row.deletedAt),
      'tripId': row.tripId,
      'title': row.title,
      'kind': row.kind.name,
      'fileName': row.fileName,
      'itemId': row.itemId,
      'checklistItemId': row.checklistItemId,
      'expiresAt': row.expiresAt?.toUtc(),
      'shared': row.shared,
      'addedBy': row.addedBy,
    }),
    _ => throw ArgumentError.value(row, 'row', 'tabella non sincronizzata'),
  };

  /// La riga Drift di [remote], per la tabella della sua raccolta.
  static Insertable<DataClass> fromRemote(RemoteRow remote) =>
      switch (remote.collection) {
        SyncCollection.trips => tripFromRemote(remote),
        SyncCollection.members => memberFromRemote(remote),
        SyncCollection.stops => stopFromRemote(remote),
        SyncCollection.itineraryItems => itineraryItemFromRemote(remote),
        SyncCollection.checklistCategories => checklistCategoryFromRemote(
          remote,
        ),
        SyncCollection.checklistItems => checklistItemFromRemote(remote),
        SyncCollection.expenses => expenseFromRemote(remote),
        SyncCollection.documents => documentFromRemote(remote),
      };

  static TripsCompanion tripFromRemote(RemoteRow remote) => _guard(remote, () {
    final data = remote.data;
    final updatedAt = _updatedAt(remote);
    return TripsCompanion(
      id: Value(remote.id),
      createdAt: _date(data, 'createdAt'),
      updatedAt: Value(updatedAt),
      deletedAt: _dateOrNull(data, 'deletedAt'),
      pushedAt: Value(updatedAt),
      title: _field(data, 'title'),
      destination: _field(data, 'destination'),
      startDate: _date(data, 'startDate'),
      endDate: _date(data, 'endDate'),
      timeZone: _field(data, 'timeZone'),
      baseCurrency: _field(data, 'baseCurrency'),
    );
  });

  static MembersCompanion memberFromRemote(RemoteRow remote) =>
      _guard(remote, () {
        final data = remote.data;
        final updatedAt = _updatedAt(remote);
        return MembersCompanion(
          id: Value(remote.id),
          createdAt: _date(data, 'createdAt'),
          updatedAt: Value(updatedAt),
          deletedAt: _dateOrNull(data, 'deletedAt'),
          pushedAt: Value(updatedAt),
          tripId: Value(remote.tripId),
          uid: _field(data, 'uid'),
          displayName: _field(data, 'displayName'),
          role: _enum(data, 'role', MemberRole.values),
        );
      });

  static StopsCompanion stopFromRemote(RemoteRow remote) => _guard(remote, () {
    final data = remote.data;
    final updatedAt = _updatedAt(remote);
    return StopsCompanion(
      id: Value(remote.id),
      createdAt: _date(data, 'createdAt'),
      updatedAt: Value(updatedAt),
      deletedAt: _dateOrNull(data, 'deletedAt'),
      pushedAt: Value(updatedAt),
      tripId: Value(remote.tripId),
      name: _field(data, 'name'),
      arrivalDate: _date(data, 'arrivalDate'),
      departureDate: _date(data, 'departureDate'),
      notes: _field(data, 'notes'),
      lat: _double(data, 'lat'),
      lng: _double(data, 'lng'),
    );
  });

  static ItineraryItemsCompanion itineraryItemFromRemote(RemoteRow remote) =>
      _guard(remote, () {
        final data = remote.data;
        final updatedAt = _updatedAt(remote);
        return ItineraryItemsCompanion(
          id: Value(remote.id),
          createdAt: _date(data, 'createdAt'),
          updatedAt: Value(updatedAt),
          deletedAt: _dateOrNull(data, 'deletedAt'),
          pushedAt: Value(updatedAt),
          tripId: Value(remote.tripId),
          date: _date(data, 'date'),
          startMinutes: _field(data, 'startMinutes'),
          kind: _enum(data, 'kind', ItemKind.values),
          title: _field(data, 'title'),
          place: _field(data, 'place'),
          notes: _field(data, 'notes'),
        );
      });

  static ChecklistCategoriesCompanion checklistCategoryFromRemote(
    RemoteRow remote,
  ) => _guard(remote, () {
    final data = remote.data;
    final updatedAt = _updatedAt(remote);
    return ChecklistCategoriesCompanion(
      id: Value(remote.id),
      createdAt: _date(data, 'createdAt'),
      updatedAt: Value(updatedAt),
      deletedAt: _dateOrNull(data, 'deletedAt'),
      pushedAt: Value(updatedAt),
      tripId: Value(remote.tripId),
      name: _field(data, 'name'),
      kind: _enum(data, 'kind', ChecklistCategoryKind.values),
      position: _field(data, 'position'),
      sortMode: _field(data, 'sortMode'),
    );
  });

  static ChecklistItemsCompanion checklistItemFromRemote(RemoteRow remote) =>
      _guard(remote, () {
        final data = remote.data;
        final updatedAt = _updatedAt(remote);
        return ChecklistItemsCompanion(
          id: Value(remote.id),
          createdAt: _date(data, 'createdAt'),
          updatedAt: Value(updatedAt),
          deletedAt: _dateOrNull(data, 'deletedAt'),
          pushedAt: Value(updatedAt),
          tripId: Value(remote.tripId),
          categoryId: _field(data, 'categoryId'),
          title: _field(data, 'title'),
          dueDate: _dateOrNull(data, 'dueDate'),
          assigneeId: _field(data, 'assigneeId'),
          done: _field(data, 'done'),
          completedAt: _dateOrNull(data, 'completedAt'),
          position: _field(data, 'position'),
        );
      });

  static ExpensesCompanion expenseFromRemote(RemoteRow remote) =>
      _guard(remote, () {
        final data = remote.data;
        final updatedAt = _updatedAt(remote);
        return ExpensesCompanion(
          id: Value(remote.id),
          createdAt: _date(data, 'createdAt'),
          updatedAt: Value(updatedAt),
          deletedAt: _dateOrNull(data, 'deletedAt'),
          pushedAt: Value(updatedAt),
          tripId: Value(remote.tripId),
          amountMinor: _field(data, 'amountMinor'),
          currency: _field(data, 'currency'),
          baseAmountMinor: _field(data, 'baseAmountMinor'),
          fxRateToBase: _double(data, 'fxRateToBase'),
          fxRateDate: _date(data, 'fxRateDate'),
          fxSource: _enum(data, 'fxSource', FxSource.values),
          fxProvisional: _field(data, 'fxProvisional'),
          category: _enum(data, 'category', ExpenseCategory.values),
          date: _date(data, 'date'),
          note: _field(data, 'note'),
          receiptFileName: _field(data, 'receiptFileName'),
          payerId: _field(data, 'payerId'),
          // Le righe della 0.12 non hanno questi due campi.
          kind: data.containsKey('kind')
              ? _enum(data, 'kind', ExpenseKind.values)
              : const Value(ExpenseKind.expense),
          split: Value(switch (data['split']) {
            final String split => split,
            _ => null,
          }),
          addedBy: _field(data, 'addedBy'),
        );
      });

  static DocumentsCompanion documentFromRemote(RemoteRow remote) =>
      _guard(remote, () {
        final data = remote.data;
        final updatedAt = _updatedAt(remote);
        return DocumentsCompanion(
          id: Value(remote.id),
          createdAt: _date(data, 'createdAt'),
          updatedAt: Value(updatedAt),
          deletedAt: _dateOrNull(data, 'deletedAt'),
          pushedAt: Value(updatedAt),
          tripId: Value(remote.tripId),
          title: _field(data, 'title'),
          kind: _enum(data, 'kind', DocumentKind.values),
          fileName: _field(data, 'fileName'),
          itemId: _field(data, 'itemId'),
          checklistItemId: _field(data, 'checklistItemId'),
          expiresAt: _dateOrNull(data, 'expiresAt'),
          shared: _field(data, 'shared'),
          addedBy: _field(data, 'addedBy'),
        );
      });

  /// Esegue [decode] e trasforma gli errori sui dati in [FormatException],
  /// così chi sincronizza può saltare la riga guasta e proseguire.
  static T _guard<T>(RemoteRow remote, T Function() decode) {
    try {
      return decode();
    } on TypeError catch (error) {
      throw _unreadable(remote, error);
    } on ArgumentError catch (error) {
      throw _unreadable(remote, error);
    }
  }

  static FormatException _unreadable(RemoteRow remote, Error error) =>
      FormatException(
        'Riga non leggibile: ${remote.collection.name}/${remote.id} '
        '(viaggio ${remote.tripId}): $error',
      );

  static RemoteRow _row(
    SyncCollection collection,
    String tripId,
    String id,
    Map<String, Object?> data,
  ) => RemoteRow(collection: collection, tripId: tripId, id: id, data: data);

  /// I campi di `SyncColumns`, uguali per tutte le tabelle.
  static Map<String, Object?> _common(
    String id,
    DateTime createdAt,
    DateTime updatedAt,
    DateTime? deletedAt,
  ) => {
    'id': id,
    'createdAt': createdAt.toUtc(),
    'updatedAt': updatedAt.toUtc(),
    'deletedAt': deletedAt?.toUtc(),
  };

  /// L'unico campo obbligatorio: senza non si sa quale versione vince.
  static DateTime _updatedAt(RemoteRow remote) =>
      (remote.data['updatedAt']! as DateTime).toUtc();

  static Value<T> _field<T>(Map<String, Object?> data, String key) =>
      data.containsKey(key) ? Value(data[key] as T) : const Value.absent();

  static Value<DateTime> _date(Map<String, Object?> data, String key) =>
      data.containsKey(key)
      ? Value((data[key]! as DateTime).toUtc())
      : const Value.absent();

  static Value<DateTime?> _dateOrNull(Map<String, Object?> data, String key) =>
      data.containsKey(key)
      ? Value((data[key] as DateTime?)?.toUtc())
      : const Value.absent();

  /// Accetta anche un intero (un numero senza decimali).
  static Value<T> _double<T extends double?>(
    Map<String, Object?> data,
    String key,
  ) => data.containsKey(key)
      ? Value((data[key] as num?)?.toDouble() as T)
      : const Value.absent();

  static Value<T> _enum<T extends Enum>(
    Map<String, Object?> data,
    String key,
    List<T> values,
  ) => data.containsKey(key)
      ? Value(values.byName(data[key]! as String))
      : const Value.absent();
}
