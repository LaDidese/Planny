import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/sync_engine.dart';
import 'package:tplanner/core/sync/sync_providers.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

import '../../helpers/fake_auth_service.dart';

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
  late FakeAuthService auth;
  late FakeRemoteStore cloud;
  late ProviderContainer container;

  ProviderContainer make({FakeRemoteStore? remote, bool withRemote = true}) {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        authServiceProvider.overrideWithValue(auth),
        if (withRemote) remoteStoreProvider.overrideWithValue(remote ?? cloud),
      ],
    );
    // Tiene vivi i provider come fa l'app.
    c.listen(syncEngineProvider, (_, _) {}, fireImmediately: true);
    return c;
  }

  /// Aspetta che l'account arrivi ai provider.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<String> sharedTrip() async {
    final id = await TripRepository(db).createTrip(
      title: 'Giappone',
      destination: 'Tokyo',
      startDate: DateTime(2027, 4, 1),
      endDate: DateTime(2027, 4, 15),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );
    await (db.update(db.trips)..where((t) => t.id.equals(id))).write(
      TripsCompanion(
        sharedAt: Value(DateTime.now().toUtc()),
        accountUid: const Value('uid-anna'),
      ),
    );
    return id;
  }

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    cloud = FakeRemoteStore();
  });

  tearDown(() async {
    container.dispose();
    await Future<void>.delayed(Duration.zero);
    await db.close();
  });

  test('senza Firebase non c\'è il cloud né il sincronizzatore', () async {
    auth = FakeAuthService(signedIn: anna);
    container = make(withRemote: false);
    await settle();
    expect(container.read(remoteStoreProvider), isNull);
    expect(container.read(syncEngineProvider), isNull);
  });

  test('senza utente nessun sincronizzatore', () async {
    auth = FakeAuthService();
    container = make();
    await settle();
    expect(container.read(syncEngineProvider), isNull);
  });

  test('con un utente c\'è il sincronizzatore del suo account', () async {
    auth = FakeAuthService(signedIn: anna);
    container = make();
    await settle();
    final engine = container.read(syncEngineProvider);
    expect(engine, isNotNull);
    expect(engine!.accountUid, anna.uid);
  });

  test(
    'cambio di account: sincronizzatore nuovo, il vecchio fermato',
    () async {
      auth = FakeAuthService(signedIn: anna)..addAccount(bruno, 'password2');
      container = make();
      await settle();
      final first = container.read(syncEngineProvider)!;
      final firstDone = Completer<void>();
      first.status.listen((_) {}, onDone: firstDone.complete);

      await auth.signOut();
      await settle();
      expect(container.read(syncEngineProvider), isNull);
      // stop() chiude lo stato: il vecchio è fermo.
      await firstDone.future.timeout(const Duration(seconds: 2));

      await auth.signIn(email: bruno.email, password: 'password2');
      await settle();
      final second = container.read(syncEngineProvider)!;
      expect(second, isNot(same(first)));
      expect(second.accountUid, bruno.uid);
    },
  );

  test('da un account all\'altro senza uscire: sincronizzatore nuovo, il '
      'vecchio fermato', () async {
    auth = FakeAuthService(signedIn: anna)..addAccount(bruno, 'password2');
    container = make();
    await settle();
    final first = container.read(syncEngineProvider)!;
    final firstDone = Completer<void>();
    first.status.listen((_) {}, onDone: firstDone.complete);
    final seen = <String?>[];
    container.listen(
      syncEngineProvider,
      (_, engine) => seen.add(engine?.accountUid),
    );

    // Accesso con Bruno mentre Anna è dentro: l'uid passa da A a B.
    await auth.signIn(email: bruno.email, password: 'password2');
    await settle();

    final second = container.read(syncEngineProvider)!;
    expect(second, isNot(same(first)));
    expect(second.accountUid, bruno.uid);
    expect(seen, [bruno.uid], reason: 'mai passato da null');
    await firstDone.future.timeout(const Duration(seconds: 2));
  });

  test('stesso account con il nome cambiato: stesso sincronizzatore', () async {
    auth = FakeAuthService(signedIn: anna);
    container = make();
    await settle();
    final first = container.read(syncEngineProvider);
    await auth.updateName('Anna B.');
    await settle();
    expect(container.read(syncEngineProvider), same(first));
  });

  test('chiudere i provider ferma il sincronizzatore', () async {
    auth = FakeAuthService(signedIn: anna);
    final c = make();
    await settle();
    final engine = c.read(syncEngineProvider)!;
    final done = Completer<void>();
    engine.status.listen((_) {}, onDone: done.complete);
    c.dispose();
    await done.future.timeout(const Duration(seconds: 2));
    container = make();
  });

  group('stato della sincronizzazione', () {
    Future<SyncStatus> statusOf(ProviderContainer c) async {
      c.listen(syncStatusProvider, (_, _) {});
      await settle();
      return c.read(syncStatusProvider.future);
    }

    test('senza account e senza viaggi condivisi: tutto fermo', () async {
      auth = FakeAuthService();
      container = make();
      expect((await statusOf(container)).state, SyncState.idle);
    });

    test('senza account con viaggi condivisi: in pausa', () async {
      auth = FakeAuthService();
      await sharedTrip();
      container = make();
      expect((await statusOf(container)).state, SyncState.paused);
    });

    test('senza Firebase con viaggi condivisi: in pausa', () async {
      auth = FakeAuthService();
      await sharedTrip();
      container = make(withRemote: false);
      expect((await statusOf(container)).state, SyncState.paused);
    });

    test('un viaggio condiviso eliminato non mette in pausa', () async {
      auth = FakeAuthService();
      final id = await sharedTrip();
      await TripRepository(db).deleteTrip(id);
      container = make();
      expect((await statusOf(container)).state, SyncState.idle);
    });

    test('con l\'account: lo stato del sincronizzatore', () async {
      auth = FakeAuthService(signedIn: anna);
      // Con un viaggio condiviso: senza sincronizzatore sarebbe `paused`.
      await sharedTrip();
      container = make();
      final status = await statusOf(container);
      final engine = container.read(syncEngineProvider)!;
      final own = await engine.status.first;
      expect(status.state, own.state);
      expect(status.pendingRows, own.pendingRows);
      expect(status.errorMessage, own.errorMessage);
      expect(status.state, isNot(SyncState.paused));
    });
  });

  test('il sincronizzatore usa TripRemover dell\'app', () async {
    auth = FakeAuthService(signedIn: anna);
    container = make();
    await settle();
    final engine = container.read(syncEngineProvider)!;
    expect(engine.remover, same(container.read(tripRemoverProvider)));
  });
}
