import 'dart:math' as math;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/features/itinerary/data/itinerary_items_table.dart';
import 'package:tplanner/features/itinerary/data/itinerary_repository.dart';
import 'package:tplanner/features/itinerary/ui/itinerary_screen.dart';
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

/// La superficie visibile del messaggio in basso, senza i margini.
final _snackBarSurface = find
    .descendant(of: find.byType(SnackBar), matching: find.byType(Material))
    .first;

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

/// Un viaggio di 14 giorni con una tappa e due voci il primo giorno.
Future<(AppDatabase, String)> _withTrip(WidgetTester tester) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  late String tripId;
  await tester.runAsync(() async {
    tripId = await TripRepository(db).createTrip(
      title: 'Giappone 2030',
      destination: 'Tokyo',
      startDate: DateTime(2030, 4, 1),
      endDate: DateTime(2030, 4, 14),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );
    final itinerary = ItineraryRepository(db);
    await itinerary.createStop(
      tripId: tripId,
      name: 'Shinjuku',
      arrivalDate: DateTime(2030, 4, 1),
      departureDate: DateTime(2030, 4, 14),
    );
    for (final title in ['Tempio', 'Museo']) {
      await itinerary.createItem(
        tripId: tripId,
        date: DateTime.utc(2030, 4, 1),
        kind: ItemKind.activity,
        title: title,
      );
    }
  });
  return (db, tripId);
}

/// Centro orizzontale dello spazio della schermata che contiene [finder]
/// (con la barra laterale è lo schermo meno la barra).
double _areaCenter(WidgetTester tester, Finder finder) {
  final scaffold = tester.getRect(
    find.ancestor(of: finder, matching: find.byType(Scaffold)).first,
  );
  // Le schede senza un loro Scaffold stanno in quello della cornice, che
  // comprende la barra laterale: lo spazio comincia dove finisce la barra.
  final rail = find.byType(NavigationRail).hitTestable();
  final left = rail.evaluate().isEmpty
      ? scaffold.left
      : math.max(scaffold.left, tester.getRect(rail).right);
  return (left + scaffold.right) / 2;
}

/// [finder] sta nella colonna da 840 della sua schermata.
void _expectInColumn(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final center = _areaCenter(tester, finder);
  expect(rect.width, lessThanOrEqualTo(840));
  expect(rect.left, greaterThanOrEqualTo(center - 420 - 0.5));
  expect(rect.right, lessThanOrEqualTo(center + 420 + 0.5));
}

/// Il pulsante principale sta dentro la colonna, in basso a destra.
void _expectFabInColumn(WidgetTester tester) {
  // Solo quello visibile: sotto la schermata ci sono le pagine precedenti
  // (I miei viaggi con il suo pulsante).
  final fab = find.byType(FloatingActionButton).hitTestable();
  final rect = tester.getRect(fab);
  expect(rect.right, lessThanOrEqualTo(_areaCenter(tester, fab) + 420 + 0.5));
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
      _expectFabInColumn(tester);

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

  group('schede del viaggio', () {
    testWidgets('Itinerario: card del giorno e barra nella stessa colonna', (
      tester,
    ) async {
      _window(tester, _ipad);
      final (db, id) = await _withTrip(tester);
      await _pumpApp(tester, db, '/trips/$id/itinerary');

      final day = find.byType(DayCard).first;
      _expectInColumn(tester, day);
      expect(
        tester.getRect(day).center.dx,
        closeTo(_areaCenter(tester, day), 1),
      );
      // La prima icona della barra in alto parte dalla stessa colonna.
      final firstTool = tester.getRect(find.byIcon(Icons.public));
      expect(
        firstTool.left,
        greaterThanOrEqualTo(_areaCenter(tester, day) - 420),
      );
      _expectFabInColumn(tester);

      await _close(tester, db);
    });

    testWidgets('Itinerario: si scorre dal margine vuoto', (tester) async {
      _window(tester, _ipad);
      final (db, id) = await _withTrip(tester);
      await _pumpApp(tester, db, '/trips/$id/itinerary');

      final day = find.byType(DayCard).first;
      final before = tester.getRect(day).top;
      final rail = tester.getRect(find.byType(NavigationRail));
      await tester.dragFrom(
        Offset(rail.right + 20, 900),
        const Offset(0, -150),
      );
      await tester.pump();
      expect(tester.getRect(day).top, lessThan(before));

      await _close(tester, db);
    });

    for (final (name, path, target) in [
      ('Oggi', 'today', null),
      ('Checklist', 'checklist', 'Preparazione viaggio'),
      ('Spese', 'expenses', null),
      ('Altro', 'more', null),
      ('Tappe', 'itinerary/stops', 'Shinjuku'),
      ('Documenti', 'more/documents', null),
      ('Giorno', 'itinerary/days/2030-04-01', 'Tempio'),
    ]) {
      testWidgets('$name: contenuto nella colonna da 840', (tester) async {
        _window(tester, _ipad);
        final (db, id) = await _withTrip(tester);
        await _pumpApp(tester, db, '/trips/$id/$path');

        // Il titolo grande, o la riga (o l'intestazione) che contiene
        // [target]: elementi larghi quanto la colonna.
        final finder = target == null
            ? find.byType(PageTitle).last
            : find
                  .ancestor(
                    of: find.text(target).last,
                    matching: find.byWidgetPredicate(
                      (w) => w is ListTile || w is SectionHeader,
                    ),
                  )
                  .first;
        _expectInColumn(tester, finder);
        if (find
            .byType(FloatingActionButton)
            .hitTestable()
            .evaluate()
            .isNotEmpty) {
          _expectFabInColumn(tester);
        }

        await _close(tester, db);
      });
    }

    testWidgets('iPad: il messaggio in basso non copre la barra laterale', (
      tester,
    ) async {
      _window(tester, _ipad);
      final (db, id) = await _withTrip(tester);
      await _pumpApp(tester, db, '/trips/$id/itinerary');

      ScaffoldMessenger.of(tester.element(find.byType(DayCard).first))
          .showSnackBar(const SnackBar(content: Text('Fatto')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final bar = tester.getRect(_snackBarSurface);
      final rail = tester.getRect(find.byType(NavigationRail));
      expect(bar.width, lessThanOrEqualTo(AppLayout.maxSnackBarWidth));
      expect(bar.left, greaterThanOrEqualTo(rail.right));

      await _close(tester, db);
    });

    testWidgets('telefono: il messaggio in basso largo come prima', (
      tester,
    ) async {
      _window(tester, _phone);
      final (db, id) = await _withTrip(tester);
      await _pumpApp(tester, db, '/trips/$id/itinerary');

      ScaffoldMessenger.of(tester.element(find.byType(DayCard).first))
          .showSnackBar(const SnackBar(content: Text('Fatto')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Margini standard di Flutter (15 per lato).
      expect(tester.getRect(_snackBarSurface).width, 375 - 30);

      await _close(tester, db);
    });

    testWidgets('telefono 375×667: Itinerario come prima', (tester) async {
      _window(tester, _phone);
      final (db, id) = await _withTrip(tester);
      await _pumpApp(tester, db, '/trips/$id/itinerary');

      expect(tester.getRect(find.byType(DayCard).first).left, 12);
      // Il pulsante a 16 dal bordo destro, come sempre.
      expect(tester.getRect(find.byType(FloatingActionButton)).right, 375 - 16);

      await _close(tester, db);
    });
  });
}
