import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/removed_trip_notices.dart';
import 'package:tplanner/core/sync/sync_engine.dart';
import 'package:tplanner/core/sync/sync_providers.dart';
import 'package:tplanner/core/utils/clock.dart';
import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/documents/data/document_providers.dart';
import 'package:tplanner/features/expenses/data/expense_providers.dart';
import 'package:tplanner/features/members/data/member_providers.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';
import 'package:tplanner/features/trips/ui/trip_more_screen.dart';
import 'package:tplanner/features/trips/ui/trip_settings_screen.dart';
import 'package:tplanner/features/trips/ui/trips_list_screen.dart';
import 'package:tplanner/l10n/app_localizations.dart';

import '../../helpers/fake_auth_service.dart';
import '../../helpers/settle.dart';

const _bruno = AppUser(
  uid: 'ub',
  email: 'bruno@esempio.it',
  displayName: 'Bruno',
);

/// Viaggi condivisi nell'elenco, in Altro e in Impostazioni del viaggio.
void main() {
  late AppDatabase db;
  late Directory tmp;
  final status = find.byKey(const ValueKey('shared-trip-status'));

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    tmp = await Directory.systemTemp.createTemp('tplanner_shared_list_');
  });

  tearDown(() => tmp.delete(recursive: true));

  Future<String> newTrip(
    WidgetTester tester,
    String title, {
    DateTime? start,
    String? sharedWith,
    MemberRole role = MemberRole.organizer,
  }) async => (await tester.runAsync(() async {
    final from = start ?? DateTime(2027, 4, 1);
    final id = await TripRepository(db).createTrip(
      title: title,
      destination: 'Tokyo',
      startDate: from,
      endDate: from.add(const Duration(days: 10)),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );
    if (sharedWith != null) {
      await (db.update(db.trips)..where((t) => t.id.equals(id))).write(
        TripsCompanion(
          sharedAt: Value(DateTime.now().toUtc()),
          accountUid: Value(sharedWith),
        ),
      );
      await db
          .into(db.members)
          .insert(
            MembersCompanion.insert(
              id: Value(sharedWith),
              tripId: id,
              uid: sharedWith,
              displayName: 'Io',
              role: role,
            ),
          );
    }
    return id;
  }))!;

  Future<void> pump(
    WidgetTester tester, {
    String location = '/trips',
    SyncState? state,
    List<Override> overrides = const [],
  }) async {
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(path: '/trips', builder: (_, _) => const TripsListScreen()),
        GoRoute(
          path: '/trips/:tripId/more',
          builder: (_, s) => Scaffold(
            body: TripMoreScreen(tripId: s.pathParameters['tripId']!),
          ),
          routes: [
            GoRoute(
              path: 'settings',
              builder: (_, s) =>
                  TripSettingsScreen(tripId: s.pathParameters['tripId']!),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 10)),
          documentFileStoreProvider.overrideWithValue(
            DocumentFileStore(() async => tmp),
          ),
          receiptFileStoreProvider.overrideWithValue(
            DocumentFileStore(() async => tmp, folder: 'receipts'),
          ),
          if (state != null)
            syncStatusProvider.overrideWith(
              (ref) => Stream.value(SyncStatus(state: state)),
            ),
          ...overrides,
        ],
        child: MaterialApp.router(
          locale: const Locale('it'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
  }

  group('elenco', () {
    testWidgets('i viaggi condivisi hanno l\'icona "persone", gli altri no', (
      tester,
    ) async {
      await newTrip(tester, 'In evidenza', sharedWith: 'ua');
      await newTrip(
        tester,
        'Riga',
        start: DateTime(2027, 6, 1),
        sharedWith: 'ua',
      );
      await newTrip(tester, 'Solo qui', start: DateTime(2027, 8, 1));

      await pump(tester, state: SyncState.idle);

      expect(status, findsNWidgets(2));
      expect(find.text('Condiviso'), findsNWidgets(2));
      expect(
        find.descendant(
          of: status,
          matching: find.byIcon(Icons.group_outlined),
        ),
        findsNWidgets(2),
      );
      await closeDatabase(tester, db.close);
    });

    for (final (state, text) in [
      (SyncState.offline, 'In attesa di rete'),
      (SyncState.paused, 'In pausa: accedi per sincronizzare'),
      (SyncState.error, 'Alcune modifiche non sono state inviate'),
    ]) {
      testWidgets('stato ${state.name}: «$text»', (tester) async {
        await newTrip(tester, 'In evidenza', sharedWith: 'ua');
        await newTrip(
          tester,
          'Riga',
          start: DateTime(2027, 6, 1),
          sharedWith: 'ua',
        );

        await pump(tester, state: state);

        expect(find.text(text), findsNWidgets(2));
        await closeDatabase(tester, db.close);
      });
    }

    testWidgets('senza account e con un viaggio condiviso: In pausa', (
      tester,
    ) async {
      // Lo stato vero (nessun account): `syncStatusProvider` dà paused.
      await newTrip(tester, 'Giappone', sharedWith: 'ua');

      await pump(tester);

      expect(find.text('In pausa: accedi per sincronizzare'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('«Non fai più parte di…» una volta sola', (tester) async {
      await newTrip(tester, 'Altro viaggio');
      await tester.runAsync(
        () => addRemovedTripNotice(db, 'trip-gone', 'Giappone 2027'),
      );

      await pump(tester);
      expect(find.text('Non fai più parte di «Giappone 2027»'), findsOneWidget);
      expect(
        await tester.runAsync(() => watchRemovedTripNotices(db).first),
        isEmpty,
      );

      // Riaperto l'elenco: niente più messaggio.
      await tester.pumpWidget(const SizedBox());
      await pump(tester);
      expect(find.text('Non fai più parte di «Giappone 2027»'), findsNothing);
      await closeDatabase(tester, db.close);
    });
  });

  group('Impostazioni del viaggio', () {
    testWidgets('il partecipante non vede "Elimina viaggio" ma "Esci dal '
        'viaggio"', (tester) async {
      final id = await newTrip(
        tester,
        'Giappone',
        sharedWith: 'ub',
        role: MemberRole.participant,
      );

      await pump(tester, location: '/trips/$id/more/settings');

      expect(find.text('Elimina viaggio'), findsNothing);
      expect(find.text('Esci dal viaggio'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('l\'organizzatore elimina, per tutti', (tester) async {
      final id = await newTrip(tester, 'Giappone', sharedWith: 'ua');

      await pump(tester, location: '/trips/$id/more/settings');
      expect(find.text('Esci dal viaggio'), findsNothing);
      await tester.tap(find.text('Elimina viaggio'));
      await settle(tester);

      expect(
        find.textContaining('Il viaggio sparisce anche per gli altri membri.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Elimina'));
      await settle(tester);
      // Funziona anche senza rete: il viaggio sparisce subito qui e la
      // riga con deletedAt parte quando c'è la rete.
      final trip = await tester.runAsync(
        () => TripRepository(db).watchTrip(id).first,
      );
      expect(trip, isNull);
      await closeDatabase(tester, db.close);
    });

    testWidgets('un viaggio non condiviso: "Elimina viaggio" come prima', (
      tester,
    ) async {
      final id = await newTrip(tester, 'Solo qui');

      await pump(tester, location: '/trips/$id/more/settings');

      expect(find.text('Elimina viaggio'), findsOneWidget);
      expect(find.text('Esci dal viaggio'), findsNothing);
      await closeDatabase(tester, db.close);
    });

    testWidgets('il partecipante esce: il viaggio sparisce dall\'elenco', (
      tester,
    ) async {
      final id = await newTrip(
        tester,
        'Giappone',
        sharedWith: _bruno.uid,
        role: MemberRole.participant,
      );
      final cloud = FakeRemoteStore();
      await tester.runAsync(
        () => cloud.write([
          RemoteRow(
            collection: SyncCollection.members,
            tripId: id,
            id: _bruno.uid,
            data: {'id': _bruno.uid, 'uid': _bruno.uid, 'tripId': id},
          ),
        ]),
      );

      await pump(
        tester,
        location: '/trips/$id/more/settings',
        overrides: [
          authServiceProvider.overrideWithValue(
            FakeAuthService(signedIn: _bruno),
          ),
          remoteStoreProvider.overrideWithValue(cloud),
        ],
      );
      await tester.tap(find.text('Esci dal viaggio'));
      await settle(tester);
      expect(find.text('Uscire da «Giappone»?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Esci'));
      await settle(tester);
      await settle(tester);

      expect(find.text('Sei uscito dal viaggio'), findsOneWidget);
      expect(find.text('Giappone'), findsNothing);
      expect(
        await tester.runAsync(() => cloud.watchMyTripIds(_bruno.uid).first),
        isEmpty,
      );
      await closeDatabase(tester, db.close);
    });

    testWidgets('senza rete il partecipante resta nel viaggio', (tester) async {
      final id = await newTrip(
        tester,
        'Giappone',
        sharedWith: _bruno.uid,
        role: MemberRole.participant,
      );
      final cloud = FakeRemoteStore()..online = false;

      await pump(
        tester,
        location: '/trips/$id/more/settings',
        overrides: [
          authServiceProvider.overrideWithValue(
            FakeAuthService(signedIn: _bruno),
          ),
          remoteStoreProvider.overrideWithValue(cloud),
        ],
      );
      await tester.tap(find.text('Esci dal viaggio'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Esci'));
      await settle(tester);

      expect(find.text('Serve la rete per uscire dal viaggio'), findsOneWidget);
      expect(find.text('Giappone'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });
  });

  group('ruolo non ancora letto', () {
    // I ruoli non arrivano mai: come i primi istanti dopo l'apertura.
    final pendingRoles = participantTripIdsProvider.overrideWith(
      (ref) => Stream<Set<String>>.multi((_) {}),
    );

    testWidgets('Impostazioni: "Elimina viaggio" c\'è ma è spenta', (
      tester,
    ) async {
      final id = await newTrip(
        tester,
        'Giappone',
        sharedWith: 'ub',
        role: MemberRole.participant,
      );

      await pump(
        tester,
        location: '/trips/$id/more/settings',
        overrides: [pendingRoles],
      );

      final tile = tester.widget<ListTile>(
        find.widgetWithText(ListTile, 'Elimina viaggio'),
      );
      expect(tile.enabled, isFalse);
      await tester.tap(find.text('Elimina viaggio'));
      await settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        await tester.runAsync(() => TripRepository(db).watchTrip(id).first),
        isNotNull,
      );
      await closeDatabase(tester, db.close);
    });

    testWidgets('elenco: il viaggio condiviso non si fa scorrere per '
        'eliminare', (tester) async {
      await newTrip(tester, 'Primo', sharedWith: 'ua');
      await newTrip(
        tester,
        'Giappone',
        start: DateTime(2027, 6, 1),
        sharedWith: 'ub',
        role: MemberRole.participant,
      );

      await pump(tester, overrides: [pendingRoles]);
      await tester.drag(find.text('Giappone'), const Offset(-500, 0));
      await settle(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Giappone'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('un viaggio non condiviso si elimina come sempre', (
      tester,
    ) async {
      final id = await newTrip(tester, 'Solo qui');

      await pump(
        tester,
        location: '/trips/$id/more/settings',
        overrides: [pendingRoles],
      );

      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Elimina viaggio'))
            .enabled,
        isTrue,
      );
      await closeDatabase(tester, db.close);
    });
  });

  group('Altro', () {
    testWidgets('errore: il messaggio con "Controlla data e ora del '
        'telefono"', (tester) async {
      final id = await newTrip(tester, 'Giappone', sharedWith: 'ua');

      await pump(tester, location: '/trips/$id/more', state: SyncState.error);

      expect(find.text('Alcune modifiche non sono state inviate'), findsOne);
      expect(find.text('Controlla data e ora del telefono'), findsOneWidget);
      expect(status, findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('senza errore: solo il segno, senza il consiglio', (
      tester,
    ) async {
      final id = await newTrip(tester, 'Giappone', sharedWith: 'ua');

      await pump(tester, location: '/trips/$id/more', state: SyncState.offline);

      expect(find.text('In attesa di rete'), findsOneWidget);
      expect(find.text('Controlla data e ora del telefono'), findsNothing);
      await closeDatabase(tester, db.close);
    });
  });
}
