import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/widgets/app_navigation_bar.dart';
import 'package:tplanner/features/itinerary/data/itinerary_repository.dart';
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
}

/// Apre l'app vera, con un viaggio e una tappa, sulla scheda [tab].
Future<AppDatabase> _openTrip(WidgetTester tester, String tab) async {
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
  await tester.runAsync(
    () => ItineraryRepository(db).createStop(
      tripId: tripId,
      name: 'Shinjuku',
      arrivalDate: DateTime(2027, 4, 1),
      departureDate: DateTime(2027, 4, 15),
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
      child: const TPlannerApp(),
    ),
  );
  appRouter.go('/trips/$tripId/$tab');
  await _settle(tester);
  return db;
}

Future<void> _close(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  final closing = db.close();
  await tester.pump(const Duration(seconds: 1));
  await closing;
}

void main() {
  testWidgets('iPad 1024×1366: barra laterale e niente barra in basso', (
    tester,
  ) async {
    _window(tester, const Size(1024, 1366));
    addTearDown(tester.view.reset);
    final db = await _openTrip(tester, 'itinerary');

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(AppNavigationBar), findsNothing);
    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.selectedIndex, 1);
    expect(rail.labelType, NavigationRailLabelType.all);
    expect(rail.destinations, hasLength(5));

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Checklist'),
      ),
    );
    await _settle(tester);
    expect(find.text('Preparazione viaggio'), findsOneWidget);
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      2,
    );

    await _close(tester, db);
  });

  testWidgets('iPad mini 744×1133: barra laterale', (tester) async {
    _window(tester, const Size(744, 1133));
    addTearDown(tester.view.reset);
    final db = await _openTrip(tester, 'today');
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(AppNavigationBar), findsNothing);
    await _close(tester, db);
  });

  testWidgets('telefono 375×667: barra in basso come prima', (tester) async {
    _window(tester, const Size(375, 667));
    addTearDown(tester.view.reset);
    final db = await _openTrip(tester, 'today');
    expect(find.byType(AppNavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    await _close(tester, db);
  });

  testWidgets('da largo a stretto la scheda resta la stessa', (tester) async {
    _window(tester, const Size(1024, 1366));
    addTearDown(tester.view.reset);
    final db = await _openTrip(tester, 'checklist');
    expect(find.byType(NavigationRail), findsOneWidget);

    // iPad girato o con un'altra app affiancata: la finestra si stringe.
    _window(tester, const Size(375, 667));
    await _settle(tester);
    expect(find.byType(NavigationRail), findsNothing);
    final bar = tester.widget<AppNavigationBar>(find.byType(AppNavigationBar));
    expect(bar.selectedIndex, 2);
    expect(find.text('Preparazione viaggio'), findsOneWidget);

    await _close(tester, db);
  });

  testWidgets('testo 1,5× su iPad: nessun errore', (tester) async {
    _window(tester, const Size(1024, 1366));
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await _openTrip(tester, 'itinerary');
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester, db);
  });
}
