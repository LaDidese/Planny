import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

/// Lascia lavorare il database (vero I/O) e ridisegna qualche volta.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void _window(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _ipad = Size(1024, 1366);
const _phone = Size(375, 667);
const _featured = ValueKey('featured-trip-card');

/// Crea un viaggio in arrivo e [past] viaggi passati.
Future<AppDatabase> _withTrips(WidgetTester tester, {int past = 1}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  final repo = TripRepository(db);
  await tester.runAsync(() async {
    await repo.createTrip(
      title: 'Giappone 2030',
      destination: 'Tokyo',
      startDate: DateTime(2030, 4, 1),
      endDate: DateTime(2030, 4, 15),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );
    for (var i = 0; i < past; i++) {
      await repo.createTrip(
        title: 'Passato $i',
        destination: 'Roma',
        startDate: DateTime(2020, 1, 1 + i * 2),
        endDate: DateTime(2020, 1, 2 + i * 2),
        timeZone: 'Europe/Rome',
        baseCurrency: 'EUR',
      );
    }
  });
  return db;
}

Future<void> _pumpApp(WidgetTester tester, AppDatabase db, String path) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
      child: const TPlannerApp(),
    ),
  );
  appRouter.go(path);
  await _settle(tester);
  // Il router è unico per tutti i test: lascia finire l'animazione di
  // passaggio dalla schermata del test precedente.
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _close(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  final closing = db.close();
  await tester.pump(const Duration(seconds: 1));
  await closing;
}

void main() {
  group('I miei viaggi e moduli', () {
    testWidgets('I miei viaggi: card larghe al massimo 840 e centrate', (
      tester,
    ) async {
      _window(tester, _ipad);
      final db = await _withTrips(tester);
      await _pumpApp(tester, db, '/trips');

      final card = tester.getRect(find.byKey(_featured));
      expect(card.width, lessThanOrEqualTo(840));
      expect(card.center.dx, closeTo(512, 1));
      // Il titolo grande sta nella stessa colonna.
      final title = tester.getRect(find.text('I miei viaggi'));
      expect(title.left, greaterThanOrEqualTo(card.left));

      await _close(tester, db);
    });

    testWidgets('I miei viaggi: si scorre anche dal margine vuoto', (
      tester,
    ) async {
      _window(tester, _ipad);
      final db = await _withTrips(tester, past: 25);
      await _pumpApp(tester, db, '/trips');

      final before = tester.getRect(find.byKey(_featured)).top;
      // x = 30: nel margine vuoto a sinistra della colonna (inizia a 92).
      await tester.dragFrom(const Offset(30, 900), const Offset(0, -150));
      await tester.pump();
      expect(tester.getRect(find.byKey(_featured)).top, lessThan(before));

      await _close(tester, db);
    });

    testWidgets('Nuovo viaggio: campi larghi al massimo 840', (tester) async {
      _window(tester, _ipad);
      final db = await _withTrips(tester);
      await _pumpApp(tester, db, '/trips/new');

      final field = tester.getRect(find.byType(TextField).first);
      expect(field.width, lessThanOrEqualTo(840));
      expect(field.center.dx, closeTo(512, 1));

      await _close(tester, db);
    });

    testWidgets('telefono 375×667: I miei viaggi come prima', (tester) async {
      _window(tester, _phone);
      final db = await _withTrips(tester);
      await _pumpApp(tester, db, '/trips');

      expect(tester.getRect(find.byKey(_featured)).left, 12);

      await _close(tester, db);
    });
  });
}
