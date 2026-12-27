import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/utils/ids.dart';
import 'package:tplanner/features/checklist/data/checklist_repository.dart';
import 'package:tplanner/features/checklist/data/checklist_tables.dart';

void main() {
  const preparation = ChecklistCategoryKind.preparation;
  const during = ChecklistCategoryKind.during;

  test('fixedCategoryId: stabile, diverso per tipo e per viaggio', () {
    final id = fixedCategoryId('t1', preparation);
    // UUID v5 di "t1/preparation": il valore non deve cambiare fra versioni
    // dell'app, altrimenti i telefoni non si troverebbero più.
    expect(
      id,
      const Uuid().v5('b0c1d6e2-5a4f-4c3e-9b7d-2f8e6a1c4d90', 't1/preparation'),
    );
    expect(fixedCategoryId('t1', preparation), id);
    expect(fixedCategoryId('t1', during), isNot(id));
    expect(fixedCategoryId('t2', preparation), isNot(id));
  });

  test('ensureFixedCategories su due telefoni: gli stessi due id', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    Future<List<String>> idsOnNewPhone() async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = ChecklistRepository(db);
      await repo.ensureFixedCategories('t1');
      return [for (final c in await repo.watchCategories('t1').first) c.id];
    }

    final first = await idsOnNewPhone();
    expect(first, [
      fixedCategoryId('t1', preparation),
      fixedCategoryId('t1', during),
    ]);
    expect(await idsOnNewPhone(), first);
  });

  test('ensureFixedCategories su due telefoni: lo stesso createdAt, quello '
      'del viaggio (le regole non lasciano cambiare createdAt)', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final tripCreated = DateTime.utc(2027, 3, 1, 8, 30, 15, 123, 456);

    Future<List<DateTime>> createdOnNewPhone() async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db
          .into(db.trips)
          .insert(
            TripsCompanion.insert(
              id: const Value('t1'),
              createdAt: Value(tripCreated),
              title: 'Giappone',
              destination: 'Tokyo',
              startDate: DateTime.utc(2027, 4, 1),
              endDate: DateTime.utc(2027, 4, 15),
              timeZone: 'Asia/Tokyo',
              baseCurrency: 'JPY',
            ),
          );
      // Un momento dopo, come su un telefono qualsiasi.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final repo = ChecklistRepository(db);
      await repo.ensureFixedCategories('t1');
      return [
        for (final c in await repo.watchCategories('t1').first) c.createdAt,
      ];
    }

    final first = await createdOnNewPhone();
    expect(first, [tripCreated, tripCreated]);
    expect(await createdOnNewPhone(), first);
  });
}
