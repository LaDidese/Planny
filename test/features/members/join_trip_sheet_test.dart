import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/sync_providers.dart';
import 'package:tplanner/features/account/ui/account_screen.dart';
import 'package:tplanner/features/members/ui/join_trip_sheet.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/ui/trips_list_screen.dart';
import 'package:tplanner/l10n/app_localizations.dart';

import '../../helpers/fake_auth_service.dart';
import '../../helpers/settle.dart';

const _bruno = AppUser(uid: 'ub', email: 'bruno@e.it', displayName: 'Bruno');
const _code = 'ABCD2345';
const _tripId = 'viaggio-di-anna';

void main() {
  late AppDatabase db;
  late FakeRemoteStore cloud;
  late FakeAuthService auth;

  /// Il viaggio di Anna nel cloud, con un invito che scade fra [validFor].
  Future<void> seed({Duration validFor = const Duration(days: 7)}) async {
    final now = DateTime.now().toUtc();
    final common = {'createdAt': now, 'updatedAt': now, 'deletedAt': null};
    await cloud.write([
      RemoteRow(
        collection: SyncCollection.trips,
        tripId: _tripId,
        id: _tripId,
        data: {
          ...common,
          'id': _tripId,
          'title': 'Giappone 2027',
          'destination': 'Tokyo',
          'startDate': DateTime.utc(2027, 4, 1),
          'endDate': DateTime.utc(2027, 4, 15),
          'timeZone': 'Asia/Tokyo',
          'baseCurrency': 'JPY',
        },
      ),
      RemoteRow(
        collection: SyncCollection.members,
        tripId: _tripId,
        id: 'ua',
        data: {
          ...common,
          'id': 'ua',
          'tripId': _tripId,
          'uid': 'ua',
          'displayName': 'Anna',
          'role': 'organizer',
        },
      ),
    ]);
    await cloud.createInvite(
      code: _code,
      tripId: _tripId,
      createdBy: 'ua',
      expiresAt: now.add(validFor),
    );
  }

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    cloud = FakeRemoteStore();
  });

  Future<void> open(
    WidgetTester tester, {
    AppUser? user = _bruno,
    double textScale = 1,
    Duration validFor = const Duration(days: 7),
  }) async {
    auth = FakeAuthService(signedIn: user);
    db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() => seed(validFor: validFor));
    final router = GoRouter(
      initialLocation: '/trips',
      routes: [
        GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
        GoRoute(path: '/trips', builder: (_, _) => const TripsListScreen()),
        GoRoute(
          path: '/trips/:tripId/today',
          builder: (_, s) =>
              Scaffold(body: Text('Oggi di ${s.pathParameters['tripId']}')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authServiceProvider.overrideWithValue(auth),
          remoteStoreProvider.overrideWithValue(cloud),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.light,
          locale: const Locale('it'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: child!,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 20));
    await settle(tester);
    await closeDatabase(tester, db.close);
  }

  final headerAction = find.byTooltip('Entra con un codice');
  final field = find.descendant(
    of: find.byType(JoinTripSheet),
    matching: find.byType(TextField),
  );
  final submit = find.byKey(const Key('joinSubmit'));
  bool enabled(WidgetTester tester) =>
      tester.widget<FilledButton>(submit).onPressed != null;

  Future<void> type(WidgetTester tester, String code) async {
    await tester.enterText(field, code);
    await tester.pump();
  }

  Future<void> join(WidgetTester tester, [String code = _code]) async {
    await tap(tester, headerAction);
    await type(tester, code);
    await tap(tester, submit);
  }

  testWidgets('codice valido: si entra e si apre su Oggi', (tester) async {
    await open(tester);
    await join(tester);

    expect(find.text('Oggi di $_tripId'), findsOneWidget);
    expect(find.byType(JoinTripSheet), findsNothing);
    final trips = (await tester.runAsync(() => db.select(db.trips).get()))!;
    expect(trips.single.title, 'Giappone 2027');
    await close(tester);
  });

  testWidgets('elenco vuoto: c\'è anche il pulsante con la scritta', (
    tester,
  ) async {
    await open(tester);

    await tap(tester, find.widgetWithText(TextButton, 'Entra con un codice'));

    expect(find.byType(JoinTripSheet), findsOneWidget);
    await close(tester);
  });

  testWidgets('il campo: maiuscole, e "Entra" solo con 8 caratteri validi', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, headerAction);
    final text = tester.widget<TextField>(field);
    expect(text.autofocus, isTrue);
    expect(text.textCapitalization, TextCapitalization.characters);
    expect(enabled(tester), isFalse);

    await type(tester, 'abcd234');
    expect(enabled(tester), isFalse);
    expect(tester.widget<TextField>(field).controller!.text, 'ABCD234');
    await type(tester, 'abcd-2345');
    expect(enabled(tester), isTrue);
    // Otto caratteri ma con uno che nei codici non c'è.
    await type(tester, 'ABCD2340');
    expect(enabled(tester), isFalse);
    expect(find.text('Codice non valido o scaduto'), findsOneWidget);
    await close(tester);
  });

  testWidgets('codice inesistente', (tester) async {
    await open(tester);
    await join(tester, 'ZZZZZZZZ');

    expect(find.text('Codice non valido o scaduto'), findsOneWidget);
    expect(find.byType(JoinTripSheet), findsOneWidget);
    // Cambiando il codice l'errore sparisce.
    await type(tester, _code);
    await settle(tester);
    expect(find.text('Codice non valido o scaduto'), findsNothing);
    await close(tester);
  });

  testWidgets('codice scaduto', (tester) async {
    await open(tester, validFor: const Duration(minutes: -1));
    await join(tester);

    expect(find.text('Codice non valido o scaduto'), findsOneWidget);
    await close(tester);
  });

  testWidgets('già membro', (tester) async {
    await open(tester);
    await join(tester);
    GoRouter.of(tester.element(find.text('Oggi di $_tripId'))).go('/trips');
    await settle(tester);

    await join(tester);

    expect(find.text('Sei già in questo viaggio'), findsOneWidget);
    await close(tester);
  });

  // Prima di Task 8 il viaggio del primo account restava e l'ingresso dava
  // "Questo viaggio è già sul telefono con un altro account" (il caso resta
  // provato in join_service_test). Ora, accedendo con un altro account, i
  // viaggi condivisi del primo spariscono: il secondo entra da capo.
  testWidgets('un altro account sul telefono: il viaggio del primo sparisce '
      'e il secondo entra', (tester) async {
    await open(tester);
    await join(tester);
    GoRouter.of(tester.element(find.text('Oggi di $_tripId'))).go('/trips');
    await settle(tester);
    // Sullo stesso telefono entra un'altra persona.
    await tester.runAsync(() async {
      await auth.signOut();
      auth.addAccount(
        const AppUser(uid: 'uc', email: 'c@e.it', displayName: 'Carla'),
        'password1',
      );
      await auth.signIn(email: 'c@e.it', password: 'password1');
    });
    await settle(tester);
    cloud.writes.clear();

    final before = await tester.runAsync(
      () =>
          (db.select(db.trips)..where((t) => t.id.equals(_tripId))).getSingle(),
    );
    expect(before!.deletedAt, isNotNull);
    expect(before.remoteRemovedAt, isNotNull);

    await join(tester);

    expect(find.text('Oggi di $_tripId'), findsOneWidget);
    final after = await tester.runAsync(
      () =>
          (db.select(db.trips)..where((t) => t.id.equals(_tripId))).getSingle(),
    );
    expect(after!.accountUid, 'uc');
    expect(after.deletedAt, isNull);
    await close(tester);
  });

  testWidgets('senza rete; tornata la rete si entra', (tester) async {
    await open(tester);
    cloud.online = false;
    await join(tester);

    expect(find.text('Serve la rete per entrare'), findsOneWidget);

    cloud.online = true;
    await tap(tester, submit);
    expect(find.text('Oggi di $_tripId'), findsOneWidget);
    await close(tester);
  });

  testWidgets('senza nome chiede prima "Come ti chiami?"', (tester) async {
    await open(
      tester,
      user: const AppUser(uid: 'ub', email: 'b@e.it', displayName: ''),
    );
    cloud.writes.clear();
    await join(tester);

    expect(find.text('Come ti chiami?'), findsOneWidget);
    expect(cloud.writes, isEmpty);
    await tester.enterText(find.byType(TextField).last, 'Bruno');
    await tester.pump();
    await tap(tester, find.text('Salva'));

    expect(auth.currentUser!.displayName, 'Bruno');
    expect(cloud.writes.single.single.data['displayName'], 'Bruno');
    expect(find.text('Oggi di $_tripId'), findsOneWidget);
    await close(tester);
  });

  testWidgets('senza nome e "Annulla": non si entra', (tester) async {
    await open(
      tester,
      user: const AppUser(uid: 'ub', email: 'b@e.it', displayName: ''),
    );
    cloud.writes.clear();
    await join(tester);
    await tap(tester, find.text('Annulla'));

    expect(cloud.writes, isEmpty);
    expect(find.byType(JoinTripSheet), findsOneWidget);
    expect(enabled(tester), isTrue);
    await close(tester);
  });

  testWidgets('senza account porta ad Account con il messaggio', (
    tester,
  ) async {
    await open(tester, user: null);

    await tap(tester, headerAction);

    expect(find.byType(AccountScreen), findsOneWidget);
    expect(find.text('Per entrare in un viaggio serve un account'), findsOne);
    expect(find.byType(JoinTripSheet), findsNothing);
    await close(tester);
  });

  testWidgets('mentre entra: indicatore nel pulsante, che non si sposta', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, headerAction);
    await type(tester, _code);
    final before = tester.getRect(submit);

    await tester.tap(submit);
    await tester.pump();

    expect(
      find.descendant(
        of: submit,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(enabled(tester), isFalse);
    expect(tester.getRect(submit), before);
    await settle(tester);
    await close(tester);
  });

  testWidgets('a 320 px con testo 2x niente esce dallo schermo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await open(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    await tap(tester, headerAction);
    await type(tester, 'ZZZZZZZZ');
    // Il foglio scorre fino a "Entra".
    await tester.ensureVisible(submit);
    await settle(tester);
    await tap(tester, submit);

    expect(tester.takeException(), isNull);
    expect(find.text('Codice non valido o scaduto'), findsOneWidget);
    await close(tester);
  });
}
