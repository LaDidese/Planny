import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/widgets/app_navigation_bar.dart';
import 'package:tplanner/features/itinerary/data/itinerary_repository.dart';
import 'package:tplanner/features/today/ui/today_screen.dart';
import 'package:tplanner/features/trips/ui/trip_shell.dart';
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

  testWidgets('testo 1,5× su iPad mini in orizzontale: nessun errore', (
    tester,
  ) async {
    // Il caso più stretto in altezza per la barra laterale.
    _window(tester, const Size(1133, 744));
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await _openTrip(tester, 'checklist');
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester, db);
  });

  testWidgets('da largo a stretto e ritorno: l\'elenco resta dove era', (
    tester,
  ) async {
    _window(tester, const Size(1024, 1366));
    addTearDown(tester.view.reset);
    final db = await _openTrip(tester, 'itinerary');

    final list = find.byType(Scrollable).first;
    await tester.drag(list, const Offset(0, -300));
    await _settle(tester);
    double offset() => tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    final before = offset();
    expect(before, greaterThan(0));

    _window(tester, const Size(375, 667));
    await _settle(tester);
    _window(tester, const Size(1024, 1366));
    await _settle(tester);
    expect(offset(), before);

    await _close(tester, db);
  });

  testWidgets('iPad: Oggi lascia spazio alla linea di Home in fondo', (
    tester,
  ) async {
    _window(tester, const Size(1024, 1366));
    tester.view.padding = const FakeViewPadding(bottom: 20);
    addTearDown(tester.view.reset);
    final db = await _openTrip(tester, 'today');

    final scroll = tester.widget<SingleChildScrollView>(
      find
          .descendant(
            of: find.byType(TodayScreen),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );
    expect((scroll.padding! as EdgeInsets).bottom, AppSpacing.page + 20);

    await _close(tester, db);
  });

  testWidgets('la barra laterale si protegge solo dal suo lato', (
    tester,
  ) async {
    _window(tester, const Size(1366, 1024));
    tester.view.padding = const FakeViewPadding(left: 30, right: 30);
    addTearDown(tester.view.reset);

    Future<SafeArea> railIn(TextDirection direction) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: direction,
            child: Scaffold(
              body: Row(
                children: [
                  TripRail(
                    destinations: const [
                      AppNavigationDestination(icon: Icons.today, label: 'A'),
                      AppNavigationDestination(icon: Icons.map, label: 'B'),
                    ],
                    selectedIndex: 0,
                    onDestinationSelected: (_) {},
                  ),
                  const Expanded(child: SizedBox()),
                ],
              ),
            ),
          ),
        ),
      );
      return tester.widget<SafeArea>(
        find
            .ancestor(
              of: find.byType(NavigationRail),
              matching: find.byType(SafeArea),
            )
            .first,
      );
    }

    // Da sinistra a destra la barra sta a sinistra: il lato destro va al
    // contenuto.
    final ltr = await railIn(TextDirection.ltr);
    expect((ltr.left, ltr.right), (true, false));

    // Da destra a sinistra la barra sta a destra.
    final rtl = await railIn(TextDirection.rtl);
    expect((rtl.left, rtl.right), (false, true));
  });
}
