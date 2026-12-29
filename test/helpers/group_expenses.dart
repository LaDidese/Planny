import 'package:drift/drift.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expense_split.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

import 'shared_trip.dart';

/// I nomi delle persone dei test di gruppo, per id.
const groupNames = {'ud': 'Davide', 'ug': 'Giulia', 'um': 'Marco'};

/// Un viaggio in euro dal 1 al 14 aprile 2030, condiviso: questo telefono è
/// di Davide (`ud`, organizzatore); gli altri membri sono [others] (di
/// default Marco `um` e Giulia `ug`). Restituisce l'id del viaggio.
Future<String> createGroupTrip(
  AppDatabase db, {
  List<String> others = const ['um', 'ug'],
}) async {
  final tripId = await TripRepository(db).createTrip(
    title: 'Lisbona',
    destination: 'Lisbona',
    startDate: DateTime(2030, 4, 1),
    endDate: DateTime(2030, 4, 14),
    timeZone: 'Europe/Lisbon',
    baseCurrency: 'EUR',
  );
  await (db.update(db.trips)..where((t) => t.id.equals(tripId))).write(
    TripsCompanion(
      sharedAt: Value(DateTime.utc(2030, 3, 1)),
      accountUid: const Value('ud'),
    ),
  );
  await addMember(db, tripId, 'ud', 'Davide', MemberRole.organizer);
  for (final id in others) {
    await addMember(db, tripId, id, groupNames[id]!, MemberRole.participant);
  }
  return tripId;
}

/// Una spesa in euro pagata da [payerId] (null: nessuno), divisa in parti
/// uguali tra [between] o, con [amounts], con un importo a testa.
Future<String> addGroupExpense(
  AppDatabase db,
  String tripId, {
  required int amountMinor,
  required String? payerId,
  List<String> between = const [],
  Map<String, int>? amounts,
  String? note,
  DateTime? date,
}) {
  final ids = amounts?.keys.toList() ?? between;
  final split = payerId == null
      ? null
      : ExpenseSplit(
          payerName: groupNames[payerId]!,
          mode: amounts == null ? SplitMode.equal : SplitMode.amounts,
          members: [
            for (final id in ids)
              SplitMember(
                id: id,
                name: groupNames[id]!,
                amountMinor: amounts?[id],
              ),
          ],
        );
  final day = date ?? DateTime(2030, 4, 2);
  return ExpenseRepository(db).createExpense(
    tripId: tripId,
    amountMinor: amountMinor,
    currency: 'EUR',
    baseAmountMinor: amountMinor,
    fxRateToBase: 1,
    fxRateDate: day,
    fxSource: FxSource.identity,
    category: ExpenseCategory.food,
    date: day,
    note: note,
    payerId: payerId,
    split: split,
    addedBy: 'ud',
  );
}

/// Un rimborso in euro: [fromId] dà [amountMinor] a [toId].
Future<String> addGroupSettlement(
  AppDatabase db,
  String tripId, {
  required String fromId,
  required String toId,
  required int amountMinor,
  DateTime? date,
}) => ExpenseRepository(db).createSettlement(
  tripId: tripId,
  fromId: fromId,
  fromName: groupNames[fromId]!,
  toId: toId,
  toName: groupNames[toId]!,
  amountMinor: amountMinor,
  currency: 'EUR',
  date: date ?? DateTime(2030, 4, 2),
  addedBy: 'ud',
);

/// Davide ha pagato 42,10 €: 30,00 per Marco e 12,10 per Giulia. Saldi:
/// Davide +42,10, Marco −30,00, Giulia −12,10.
Future<String> addDinnerForOthers(AppDatabase db, String tripId) =>
    addGroupExpense(
      db,
      tripId,
      amountMinor: 4210,
      payerId: 'ud',
      amounts: {'um': 3000, 'ug': 1210},
      note: 'Cena',
    );
