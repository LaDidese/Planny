import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/utils/dates.dart';
import 'package:tplanner/features/documents/data/documents_table.dart';
import 'package:tplanner/features/members/data/members_table.dart';

/// I trigger di `updated_at`: ogni modifica locale deve risultare più recente,
/// anche se chi scrive si dimentica di aggiornare la data.
void main() {
  final old = DateTime.utc(2026);
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  /// Ora attuale senza i microsecondi: il trigger scrive i millisecondi.
  DateTime beforeCommand() => DateTime.fromMillisecondsSinceEpoch(
    nowUtc().millisecondsSinceEpoch,
    isUtc: true,
  );

  group('stops', () {
    setUp(() async {
      await db
          .into(db.stops)
          .insert(
            StopsCompanion.insert(
              id: const Value('s'),
              tripId: 't',
              name: 'Tokyo',
              arrivalDate: DateTime.utc(2027, 4, 1),
              departureDate: DateTime.utc(2027, 4, 3),
              updatedAt: Value(old),
            ),
          );
    });

    Future<void> write(StopsCompanion changes) =>
        (db.update(db.stops)..where((s) => s.id.equals('s'))).write(changes);

    Future<Stop> read() => db.select(db.stops).getSingle();

    test('update senza updatedAt: lo porta ad adesso', () async {
      final before = beforeCommand();
      await write(const StopsCompanion(name: Value('Kyoto')));
      final stop = await read();
      expect(stop.name, 'Kyoto');
      expect(stop.updatedAt.isBefore(before), isFalse);
      expect(stop.updatedAt.isUtc, isTrue);
    });

    test('update del solo pushedAt: updatedAt non cambia', () async {
      await write(StopsCompanion(pushedAt: Value(nowUtc())));
      expect((await read()).updatedAt, old);
    });

    test('update con updatedAt esplicito: resta quello', () async {
      final chosen = DateTime.utc(2026, 6, 1);
      await write(
        StopsCompanion(name: const Value('Nara'), updatedAt: Value(chosen)),
      );
      expect((await read()).updatedAt, chosen);
    });
  });

  group('trips', () {
    setUp(() async {
      await db
          .into(db.trips)
          .insert(
            TripsCompanion.insert(
              id: const Value('t'),
              title: 'Giappone',
              destination: 'Tokyo',
              startDate: DateTime.utc(2027, 4, 1),
              endDate: DateTime.utc(2027, 4, 15),
              timeZone: 'Asia/Tokyo',
              baseCurrency: 'JPY',
              updatedAt: Value(old),
            ),
          );
    });

    Future<void> write(TripsCompanion changes) =>
        (db.update(db.trips)..where((t) => t.id.equals('t'))).write(changes);

    Future<Trip> read() => db.select(db.trips).getSingle();

    test('colonne solo locali: updatedAt non cambia', () async {
      final now = nowUtc();
      await write(TripsCompanion(archivedAt: Value(now)));
      await write(TripsCompanion(sharedAt: Value(now)));
      await write(const TripsCompanion(accountUid: Value('uid')));
      await write(TripsCompanion(remoteRemovedAt: Value(now)));
      await write(const TripsCompanion(coverImage: Value('c.jpg')));
      await write(TripsCompanion(pushedAt: Value(now)));
      expect((await read()).updatedAt, old);
    });

    test('una colonna del cloud senza updatedAt: lo porta ad adesso', () async {
      final before = beforeCommand();
      await write(const TripsCompanion(title: Value('Giappone 2027')));
      expect((await read()).updatedAt.isBefore(before), isFalse);
    });

    test('cancellazione senza updatedAt: lo porta ad adesso', () async {
      final before = beforeCommand();
      await write(TripsCompanion(deletedAt: Value(nowUtc())));
      expect((await read()).updatedAt.isBefore(before), isFalse);
    });
  });

  group('documents', () {
    setUp(() async {
      await db
          .into(db.documents)
          .insert(
            DocumentsCompanion.insert(
              id: const Value('d'),
              tripId: 't',
              title: 'Biglietto',
              kind: DocumentKind.pdf,
              fileName: 'd.pdf',
              updatedAt: Value(old),
            ),
          );
    });

    Future<void> write(DocumentsCompanion changes) => (db.update(
      db.documents,
    )..where((d) => d.id.equals('d'))).write(changes);

    Future<Document> read() => db.select(db.documents).getSingle();

    test('un documento nasce personale', () async {
      expect((await read()).shared, isFalse);
    });

    test('update senza updatedAt: lo porta ad adesso', () async {
      final before = beforeCommand();
      await write(const DocumentsCompanion(shared: Value(true)));
      expect((await read()).updatedAt.isBefore(before), isFalse);
    });

    test('update del solo pushedAt: updatedAt non cambia', () async {
      await write(DocumentsCompanion(pushedAt: Value(nowUtc())));
      expect((await read()).updatedAt, old);
    });

    test('update con updatedAt esplicito: resta quello', () async {
      final chosen = DateTime.utc(2026, 6, 1);
      await write(
        DocumentsCompanion(
          title: const Value('Volo'),
          updatedAt: Value(chosen),
        ),
      );
      expect((await read()).updatedAt, chosen);
    });
  });

  test(
    'members: la stessa persona in due viaggi, righe indipendenti',
    () async {
      for (final tripId in ['t1', 't2']) {
        await db
            .into(db.members)
            .insert(
              MembersCompanion.insert(
                id: const Value('uid1'),
                tripId: tripId,
                uid: 'uid1',
                displayName: 'Davide',
                role: MemberRole.organizer,
                updatedAt: Value(old),
              ),
            );
      }

      // La modifica di una riga non tocca la data dell'altro viaggio.
      await (db.update(db.members)..where((m) => m.tripId.equals('t1'))).write(
        const MembersCompanion(displayName: Value('Dado')),
      );

      final rows = {
        for (final m in await db.select(db.members).get()) m.tripId: m,
      };
      expect(rows, hasLength(2));
      expect(rows['t1']!.updatedAt.isAfter(old), isTrue);
      expect(rows['t2']!.updatedAt, old);
    },
  );

  test('c\'è un trigger per ogni tabella sincronizzata', () async {
    final rows = await db
        .customSelect(
          "SELECT tbl_name FROM sqlite_master WHERE type = 'trigger'",
        )
        .get();
    expect(rows.map((r) => r.read<String>('tbl_name')).toSet(), {
      'trips',
      'members',
      'stops',
      'itinerary_items',
      'checklist_categories',
      'checklist_items',
      'expenses',
      'documents',
    });
  });
}
