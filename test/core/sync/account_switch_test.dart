import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/account_switch.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/sync_engine.dart';
import 'package:tplanner/core/sync/sync_providers.dart';
import 'package:tplanner/features/account/ui/account_screen.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

import '../../helpers/fake_auth_service.dart';
import '../../helpers/localized_app.dart';
import '../../helpers/settle.dart';

const anna = AppUser(
  uid: 'uid-anna',
  email: 'anna@example.com',
  displayName: 'Anna',
);
const bruno = AppUser(
  uid: 'uid-bruno',
  email: 'bruno@example.com',
  displayName: 'Bruno',
);

void main() {
  late AppDatabase db;
  late FakeRemoteStore cloud;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    cloud = FakeRemoteStore();
  });

  Future<String> newTrip(String title) => TripRepository(db).createTrip(
    title: title,
    destination: 'Tokyo',
    startDate: DateTime(2027, 4, 1),
    endDate: DateTime(2027, 4, 15),
    timeZone: 'Asia/Tokyo',
    baseCurrency: 'JPY',
  );

  /// Un viaggio condiviso con l'account [user], con il suo membro.
  Future<String> sharedTrip(String title, AppUser user) async {
    final id = await newTrip(title);
    await (db.update(db.trips)..where((t) => t.id.equals(id))).write(
      TripsCompanion(
        sharedAt: Value(DateTime.now().toUtc()),
        accountUid: Value(user.uid),
      ),
    );
    await db
        .into(db.members)
        .insert(
          MembersCompanion.insert(
            id: Value(user.uid),
            tripId: id,
            uid: user.uid,
            displayName: user.displayName,
            role: MemberRole.organizer,
          ),
        );
    return id;
  }

  Future<Trip> trip(String id) =>
      (db.select(db.trips)..where((t) => t.id.equals(id))).getSingle();

  group('AccountSwitch', () {
    tearDown(() => db.close());

    test('removeTripsOfOtherAccounts: spariscono i condivisi degli altri '
        'account, restano i propri e quelli non condivisi', () async {
      final ofAnna = await sharedTrip('Di Anna', anna);
      final ofBruno = await sharedTrip('Di Bruno', bruno);
      final local = await newTrip('Solo qui');

      await AccountSwitch(db).removeTripsOfOtherAccounts(bruno.uid);

      final gone = await trip(ofAnna);
      expect(gone.deletedAt, isNotNull);
      // Segnato tolto: se Anna rientra, il suo sincronizzatore non manda
      // la cancellazione al cloud (sarebbe l'eliminazione per tutti).
      expect(gone.remoteRemovedAt, isNotNull);
      expect((await trip(ofBruno)).deletedAt, isNull);
      expect((await trip(local)).deletedAt, isNull);
    });

    test('avviso: solo con viaggi condivisi di un altro account', () async {
      final service = AccountSwitch(db);
      expect(await service.hasSharedTripsOfOtherAccount(), isFalse);
      await newTrip('Solo qui');
      expect(await service.hasSharedTripsOfOtherAccount(), isFalse);

      await sharedTrip('Di Anna', anna);
      await service.rememberAccount(anna);
      // Rientra Anna (anche con maiuscole e spazi): niente avviso.
      expect(
        await service.hasSharedTripsOfOtherAccount(email: ' Anna@Example.com'),
        isFalse,
      );
      // Un'altra email, o un account nuovo: avviso.
      expect(
        await service.hasSharedTripsOfOtherAccount(email: bruno.email),
        isTrue,
      );
      expect(await service.hasSharedTripsOfOtherAccount(), isTrue);
    });

    test('avviso anche se non si sa di chi è il viaggio', () async {
      await sharedTrip('Di Anna', anna); // account mai ricordato
      expect(
        await AccountSwitch(db).hasSharedTripsOfOtherAccount(email: anna.email),
        isTrue,
      );
    });
  });

  group('con i provider', () {
    late FakeAuthService auth;
    late ProviderContainer container;

    ProviderContainer make() {
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authServiceProvider.overrideWithValue(auth),
          remoteStoreProvider.overrideWithValue(cloud),
        ],
      );
      c.listen(syncEngineProvider, (_, _) {}, fireImmediately: true);
      c.listen(syncStatusProvider, (_, _) {}, fireImmediately: true);
      return c;
    }

    Future<void> settleProviders() => pumpEventQueue(times: 50);

    tearDown(() async {
      container.dispose();
      await pumpEventQueue();
      await db.close();
    });

    test(
      'senza account il viaggio condiviso resta, si modifica ed è in '
      'pausa; rientrando con lo stesso account le modifiche partono',
      () async {
        auth = FakeAuthService()..addAccount(anna, 'password1');
        final id = await sharedTrip('Giappone', anna);
        container = make();
        await settleProviders();

        expect(container.read(syncEngineProvider), isNull);
        expect(
          container.read(syncStatusProvider).value?.state,
          SyncState.paused,
        );
        await TripRepository(db).updateTrip(
          id,
          title: 'Giappone 2027',
          destination: 'Tokyo',
          startDate: DateTime(2027, 4, 1),
          endDate: DateTime(2027, 4, 15),
          timeZone: 'Asia/Tokyo',
          baseCurrency: 'JPY',
        );
        expect((await trip(id)).title, 'Giappone 2027');
        expect(cloud.writes, isEmpty);

        await auth.signIn(email: anna.email, password: 'password1');
        await settleProviders();
        expect(container.read(syncEngineProvider)?.accountUid, anna.uid);
        // Il sincronizzatore riparte e, dopo il suo ritardo, invia.
        await Future<void>.delayed(const Duration(milliseconds: 2300));
        await settleProviders();

        final rows = await cloud.watchTrip(id).first;
        final tripRow = rows.singleWhere(
          (r) => r.collection == SyncCollection.trips,
        );
        expect(tripRow.data['title'], 'Giappone 2027');
        expect((await trip(id)).deletedAt, isNull);
      },
    );

    test('accesso con un altro account: i condivisi del primo spariscono, '
        'quelli non condivisi restano', () async {
      auth = FakeAuthService()
        ..addAccount(anna, 'password1')
        ..addAccount(bruno, 'password2');
      final ofAnna = await sharedTrip('Di Anna', anna);
      final local = await newTrip('Solo qui');
      container = make();
      await settleProviders();

      await auth.signIn(email: bruno.email, password: 'password2');
      await settleProviders();

      expect((await trip(ofAnna)).deletedAt, isNotNull);
      expect((await trip(local)).deletedAt, isNull);
      expect(cloud.writes, isEmpty);
    });

    test(
      'cambio del nome: si aggiorna la propria riga in members e parte',
      () async {
        auth = FakeAuthService(signedIn: anna);
        final id = await sharedTrip('Giappone', anna);
        final other = await sharedTrip('Di Bruno', bruno);
        container = make();
        await settleProviders();

        await auth.updateName('Anna Rossi');
        await settleProviders();

        final own =
            await (db.select(db.members)
                  ..where((m) => m.tripId.equals(id) & m.id.equals(anna.uid)))
                .getSingle();
        expect(own.displayName, 'Anna Rossi');
        expect(
          own.pushedAt == null || own.pushedAt!.isBefore(own.updatedAt),
          isTrue,
          reason: 'da inviare',
        );
        final ofBruno = await (db.select(
          db.members,
        )..where((m) => m.tripId.equals(other))).getSingle();
        expect(ofBruno.displayName, 'Bruno');
        final engine = container.read(syncEngineProvider)!;
        await engine.pushPending();
        final remote = (await cloud.watchTrip(id).first).singleWhere(
          (r) => r.collection == SyncCollection.members,
        );
        expect(remote.data['displayName'], 'Anna Rossi');
      },
    );
  });

  group('avviso prima di accedere', () {
    Future<FakeAuthService> pumpForm(WidgetTester tester) async {
      final auth = FakeAuthService()
        ..addAccount(anna, 'password1')
        ..addAccount(bruno, 'password2');
      await tester.runAsync(() async {
        await sharedTrip('Di Anna', anna);
        await newTrip('Solo qui');
        await AccountSwitch(db).rememberAccount(anna);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authServiceProvider.overrideWithValue(auth),
          ],
          child: localizedApp(const Scaffold(body: AuthForm())),
        ),
      );
      await settle(tester);
      return auth;
    }

    Future<void> fill(
      WidgetTester tester,
      String email,
      String password,
    ) async {
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        email,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        password,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Accedi'));
      await settle(tester);
    }

    const warning =
        'Su questo telefono ci sono viaggi condivisi di un altro account: '
        'accedendo spariranno da qui.';

    testWidgets('con un altro account: avviso; Annulla non accede', (
      tester,
    ) async {
      final auth = await pumpForm(tester);

      await fill(tester, bruno.email, 'password2');

      expect(find.text(warning), findsOneWidget);
      await tester.tap(find.text('Annulla'));
      await settle(tester);
      expect(auth.calls, isNot(contains('signIn')));
      expect(auth.currentUser, isNull);
      await closeDatabase(tester, db.close);
    });

    testWidgets('con un altro account: avviso, poi accede', (tester) async {
      final auth = await pumpForm(tester);

      await fill(tester, bruno.email, 'password2');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Accedi'),
        ),
      );
      await settle(tester);

      expect(auth.currentUser, bruno);
      await closeDatabase(tester, db.close);
    });

    testWidgets('con lo stesso account: nessun avviso', (tester) async {
      final auth = await pumpForm(tester);

      await fill(tester, anna.email, 'password1');

      expect(find.text(warning), findsNothing);
      expect(auth.currentUser, anna);
      await closeDatabase(tester, db.close);
    });
  });
}
