import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/widgets/app_navigation_bar.dart';
import 'package:tplanner/core/widgets/round_back_button.dart';
import 'package:tplanner/features/expenses/ui/expenses_screen.dart';
import 'package:tplanner/features/itinerary/data/itinerary_repository.dart';
import 'package:tplanner/features/itinerary/ui/itinerary_screen.dart';
import 'package:tplanner/features/today/ui/today_screen.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

void main() {
  // Prova "dal vivo" la navigazione dentro un viaggio: è il caso che
  // mostrava la schermata rossa all'apertura dell'app.
  testWidgets('apre un viaggio e passa da una scheda all\'altra', (
    tester,
  ) async {
    // Misura di un iPhone: la finestra di prova di Flutter (800 px) conta
    // già come iPad e mostrerebbe la barra laterale.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());

    // Le operazioni sul database sono vero I/O: vanno fatte con runAsync,
    // fuori dal "tempo finto" che i test dei widget usano.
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
    // Con una tappa: su Oggi il titolo grande è la tappa e la barra in alto
    // mostra il nome del viaggio (senza tappe non lo ripeterebbe).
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

    appRouter.go('/trips/$tripId');
    await _settle(tester);

    // /trips/<id> senza scheda porta a "Oggi".
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/trips/$tripId/today',
    );
    expect(find.byType(AppNavigationBar), findsOneWidget);
    // Il titolo nella barra in alto (l'elenco viaggi resta sotto, nella pila).
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Giappone 2027'),
      ),
      findsOneWidget,
    );
    // Sotto il nome, la destinazione.
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Tokyo')),
      findsOneWidget,
    );

    // Barra in alto della variante B: indietro tondo e nome del viaggio
    // piccolo (16, peso 600, onSurfaceVariant).
    final appBar = find.byType(AppBar).hitTestable();
    expect(
      find.descendant(of: appBar.first, matching: find.byType(RoundBackButton)),
      findsOneWidget,
    );
    expect(find.byType(BackButton), findsNothing);
    final name = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Giappone 2027'),
      ),
    );
    final colors = Theme.of(tester.element(appBar.first)).colorScheme;
    expect(name.text.style?.fontSize, 16);
    expect(name.text.style?.fontWeight, FontWeight.w600);
    expect(name.text.style?.color, colors.onSurfaceVariant);

    // Tocco la scheda "Spese".
    await tester.tap(find.text('Spese'));
    await _settle(tester);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/trips/$tripId/expenses',
    );
    expect(tester.takeException(), isNull);

    // Il pulsante tondo riporta a "I miei viaggi", come la freccia di prima.
    await tester.tap(find.byType(RoundBackButton).hitTestable());
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/trips');

    // Smonto l'app, poi chiudo il database. La chiusura di Drift usa dei
    // timer: la avvio e faccio avanzare l'orologio finto del test finché
    // non ha finito (con runAsync resterebbe in attesa per sempre).
    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  });

  testWidgets('barra del viaggio e Itinerario a 320 px con testo 1,5x', (
    tester,
  ) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    final tripId = (await tester.runAsync(
      () => TripRepository(db).createTrip(
        title: 'Un viaggio dal nome davvero molto lungo',
        destination: 'Una destinazione lunga anche lei',
        startDate: DateTime(2027, 4, 1),
        endDate: DateTime(2027, 4, 3),
        timeZone: 'Asia/Tokyo',
        baseCurrency: 'JPY',
      ),
    ))!;
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const TPlannerApp(),
      ),
    );
    appRouter.go('/trips/$tripId/itinerary');
    await _settle(tester);

    expect(find.byType(RoundBackButton).hitTestable(), findsOneWidget);
    expect(find.text('Giorno 1'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  });

  testWidgets('eliminando il viaggio dalle Impostazioni si torna all\'elenco', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    final tripId = (await tester.runAsync(
      () => TripRepository(db).createTrip(
        title: 'Viaggio di prova',
        destination: 'Roma',
        startDate: DateTime(2027, 4, 1),
        endDate: DateTime(2027, 4, 3),
        timeZone: 'Europe/Rome',
        baseCurrency: 'EUR',
      ),
    ))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const TPlannerApp(),
      ),
    );
    appRouter.go('/trips/$tripId/more');
    await _settle(tester);
    await tester.tap(find.text('Impostazioni del viaggio'));
    await _settle(tester);
    await tester.tap(find.text('Elimina viaggio'));
    await _settle(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Elimina'),
      ),
    );

    // Fotogramma per fotogramma: "Viaggio non trovato" non compare mai.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Viaggio non trovato'), findsNothing);
    }
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/trips');
    expect(find.text('Viaggio eliminato'), findsOneWidget);
    expect(find.text('Viaggio di prova'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  });

  testWidgets('cambiando scheda ognuna tiene la sua pagina aperta', (
    tester,
  ) async {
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
    appRouter.go('/trips/$tripId/itinerary');
    await _settle(tester);

    // Cambio veloce: Spese, Oggi, di nuovo Itinerario.
    await tester.tap(find.text('Spese'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Oggi'));
    await _settle(tester);
    await tester.tap(find.text('Itinerario'));
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/trips/$tripId/itinerary',
    );
    // Le schede già aperte restano montate (fuori scena), con il loro stato.
    expect(find.byType(ExpensesScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(TodayScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(ExpensesScreen), findsNothing);
    expect(find.byType(ItineraryScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  });

  testWidgets('il viaggio nasce dalla card in evidenza e ci torna', (
    tester,
  ) async {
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
    appRouter.go('/trips');
    await _settle(tester);
    const full = Rect.fromLTWH(0, 0, 390, 844);
    final card = find.byKey(const ValueKey('featured-trip-card'));
    final cardRect = tester.getRect(card);
    final box = find.byKey(const ValueKey('container-transform'));

    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    // A metà: più grande della card, più piccolo dello schermo.
    final mid = tester.getRect(box);
    expect(mid.width, greaterThanOrEqualTo(cardRect.width));
    expect(mid.height, inExclusiveRange(cardRect.height, full.height));
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/trips/$tripId/today',
    );
    expect(tester.getRect(box), full);

    // Cambiando scheda la pagina non rinasce dalla card.
    await tester.tap(find.text('Spese'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getRect(box), full);
    await _settle(tester);
    await tester.pumpAndSettle();

    // Indietro: si richiude verso la card.
    await tester.tap(find.byType(RoundBackButton).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.getRect(box).height, lessThan(full.height * 0.6));
    await tester.pumpAndSettle();
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/trips');

    // Riaperto subito: nessun errore.
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/trips/$tripId/today',
    );

    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  });

  testWidgets('su iPad il viaggio nasce da una riga e riempie la finestra', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    final repo = TripRepository(db);
    await tester.runAsync(
      () => repo.createTrip(
        title: 'Giappone 2027',
        destination: 'Tokyo',
        startDate: DateTime(2027, 4, 1),
        endDate: DateTime(2027, 4, 15),
        timeZone: 'Asia/Tokyo',
        baseCurrency: 'JPY',
      ),
    );
    // Il secondo viaggio non è in evidenza: sta fra le righe.
    final rowTripId = (await tester.runAsync(
      () => repo.createTrip(
        title: 'Corea 2028',
        destination: 'Seul',
        startDate: DateTime(2028, 5, 1),
        endDate: DateTime(2028, 5, 10),
        timeZone: 'Asia/Seoul',
        baseCurrency: 'KRW',
      ),
    ))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const TPlannerApp(),
      ),
    );
    appRouter.go('/trips');
    await _settle(tester);
    final row = find.text('Corea 2028');
    final rowTop = tester.getTopLeft(row).dy;
    final box = find.byKey(const ValueKey('container-transform'));

    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    // Al primo fotogramma è ancora sulla riga.
    expect(tester.getRect(box).top, closeTo(rowTop, 40));
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(tester.getRect(box), const Rect.fromLTWH(0, 0, 1024, 768));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/trips/$rowTripId/today',
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  });

  testWidgets('riaprire il viaggio mentre si sta ancora chiudendo', (
    tester,
  ) async {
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
    appRouter.go('/trips');
    await _settle(tester);
    final card = find.byKey(const ValueKey('featured-trip-card'));
    await tester.tap(card);
    await _settle(tester);
    await tester.pumpAndSettle();

    // Indietro, e a metà della chiusura di nuovo sulla card.
    await tester.tap(find.byType(RoundBackButton).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // Il riquadro che si restringe copre la card e prende il tocco: si
    // riapre come farebbe un link, o un'altra riga dell'elenco.
    appRouter.go('/trips/$tripId/today');
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/trips/$tripId/today',
    );
    expect(find.byType(TodayScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  });
}

/// Lascia girare il database (I/O vero) e poi ridisegna lo schermo.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 50));
  }
}
