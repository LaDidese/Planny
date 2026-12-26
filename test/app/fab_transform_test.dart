import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/expenses/ui/expense_form_screen.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';
import 'package:tplanner/features/trips/ui/trip_form_screen.dart';

final _box = find.byKey(const ValueKey('container-transform'));

/// Il pulsante "Nuovo…" visibile.
final _fab = find.byType(FloatingActionButton).hitTestable();

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

/// App vera su un database in memoria con un viaggio; restituisce l'id.
Future<(AppDatabase, String)> _start(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  final tripId = (await tester.runAsync(
    () => TripRepository(db).createTrip(
      title: 'Giappone 2027',
      destination: 'Tokyo',
      startDate: DateTime(2027, 4, 1),
      endDate: DateTime(2027, 4, 15),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    ),
  ))!;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
      child: const TPlannerApp(),
    ),
  );
  return (db, tripId);
}

Future<void> _close(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  final closing = db.close();
  await tester.pump(const Duration(seconds: 1));
  await closing;
}

void main() {
  testWidgets('"Nuovo viaggio" nasce dal pulsante e ci torna', (tester) async {
    final (db, _) = await _start(tester);
    appRouter.go('/trips');
    await _settle(tester);
    final fabRect = tester.getRect(_fab);

    await tester.tap(_fab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // All'inizio il riquadro è vicino al pulsante.
    final start = tester.getRect(_box);
    expect(start.width, lessThan(390));
    expect(start.bottom, closeTo(fabRect.bottom, 80));
    await _settle(tester);
    expect(find.byType(TripFormScreen), findsOneWidget);
    expect(tester.getRect(_box), const Rect.fromLTWH(0, 0, 390, 844));

    // Chiuso con la X: si torna all'elenco senza errori.
    await tester.tap(find.byTooltip('Chiudi').hitTestable());
    await _settle(tester);
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/trips');
    expect(tester.takeException(), isNull);
    await _close(tester, db);
  });

  testWidgets('lo stesso modulo aperto senza pulsante resta com\'era', (
    tester,
  ) async {
    final (db, _) = await _start(tester);
    appRouter.go('/trips');
    await _settle(tester);
    appRouter.go('/trips/new');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(_box, findsNothing);
    await _settle(tester);
    expect(find.byType(TripFormScreen), findsOneWidget);
    await _close(tester, db);
  });

  testWidgets('"Nuova spesa" nasce dal pulsante dentro un viaggio', (
    tester,
  ) async {
    final (db, tripId) = await _start(tester);
    appRouter.go('/trips/$tripId/expenses');
    await _settle(tester);
    expect(_box, findsNothing); // aperto da link: niente riquadro

    await tester.tap(_fab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final mid = tester.getRect(_box);
    expect(mid.height, inExclusiveRange(64, 844));
    await _settle(tester);
    // push: l'indirizzo resta quello della scheda, il modulo è sopra.
    expect(find.byType(ExpenseFormScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester, db);
  });

  testWidgets('con "Riduci movimento" il modulo entra sfumando', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final (db, _) = await _start(tester);
    appRouter.go('/trips');
    await _settle(tester);
    await tester.tap(_fab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_box, findsNothing);
    await _settle(tester);
    expect(find.byType(TripFormScreen), findsOneWidget);
    await _close(tester, db);
  });
}
