import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/settings/settings_repository.dart';

void main() {
  test('la schermata iniziale si ricorda come vista', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = SettingsRepository(db);

    expect(await repo.watchWelcomeDone().first, isFalse);
    await repo.setWelcomeDone();
    expect(await repo.watchWelcomeDone().first, isTrue);
    // Due volte non dà errore.
    await repo.setWelcomeDone();
    expect(await repo.watchWelcomeDone().first, isTrue);
    await db.close();
  });
}
