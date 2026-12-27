import 'package:drift/drift.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/members/data/members_table.dart';

/// Segna il viaggio come condiviso: questo telefono è di Anna (`ua`),
/// l'altro membro è Marco (`um`).
Future<void> shareTrip(AppDatabase db, String tripId) async {
  await (db.update(db.trips)..where((t) => t.id.equals(tripId))).write(
    TripsCompanion(
      sharedAt: Value(DateTime.utc(2027, 5, 1)),
      accountUid: const Value('ua'),
    ),
  );
  await addMember(db, tripId, 'ua', 'Anna', MemberRole.organizer);
  await addMember(db, tripId, 'um', 'Marco', MemberRole.participant);
}

Future<void> addMember(
  AppDatabase db,
  String tripId,
  String uid,
  String name,
  MemberRole role,
) => db
    .into(db.members)
    .insert(
      MembersCompanion.insert(
        id: Value(uid),
        tripId: tripId,
        uid: uid,
        displayName: name,
        role: role,
      ),
    );
