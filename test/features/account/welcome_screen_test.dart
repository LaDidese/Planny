import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/router.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/settings/settings_repository.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';

import '../../helpers/fake_auth_service.dart';

const _davide = AppUser(
  uid: 'u1',
  email: 'davide@esempio.it',
  displayName: 'Davide',
);

void main() {
  late AppDatabase db;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
  });

  /// Aspetta database e animazioni (I/O vero con runAsync).
  Future<void> settleApp(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> pumpApp(
    WidgetTester tester,
    AuthService auth, {
    List<Override> extra = const [],
  }) async {
    appRouter.go('/trips');
    await tester.pumpWidget(
      ProviderScope(
        // Una chiave nuova: "riavvia" l'app anche nello stesso test.
        key: UniqueKey(),
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authServiceProvider.overrideWithValue(auth),
          ...extra,
        ],
        child: const TPlannerApp(),
      ),
    );
    await settleApp(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  }

  Finder welcome() => find.text('Continua come ospite');

  testWidgets('prima apertura: schermata iniziale, non I miei viaggi', (
    tester,
  ) async {
    await pumpApp(tester, FakeAuthService());

    expect(find.text('Planny'), findsOneWidget);
    expect(welcome(), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Accedi'), findsOneWidget);
    expect(find.text('Crea account'), findsOneWidget);
    expect(find.text('I miei viaggi'), findsNothing);
    await close(tester);
  });

  testWidgets('ospite: I miei viaggi, e al riavvio non ricompare', (
    tester,
  ) async {
    await pumpApp(tester, FakeAuthService());

    await tester.tap(welcome());
    await settleApp(tester);
    expect(find.text('I miei viaggi'), findsOneWidget);
    expect(welcome(), findsNothing);

    await pumpApp(tester, FakeAuthService());
    expect(find.text('I miei viaggi'), findsOneWidget);
    expect(welcome(), findsNothing);
    await close(tester);
  });

  testWidgets('Accedi: modulo, accesso, poi I miei viaggi', (tester) async {
    final auth = FakeAuthService()..addAccount(_davide, 'password1');
    await pumpApp(tester, auth);

    await tester.tap(find.widgetWithText(FilledButton, 'Accedi'));
    await settleApp(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'davide@esempio.it',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'password1',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Accedi'));
    await settleApp(tester);

    expect(find.text('I miei viaggi'), findsOneWidget);
    expect(welcome(), findsNothing);
    // Ricordata: uscire dall'account non la fa tornare.
    expect(
      await tester.runAsync(
        () => SettingsRepository(db).watchWelcomeDone().first,
      ),
      isTrue,
    );
    await close(tester);
  });

  testWidgets('Crea account apre la registrazione', (tester) async {
    await pumpApp(tester, FakeAuthService());

    await tester.tap(find.text('Crea account'));
    await settleApp(tester);

    expect(find.widgetWithText(TextFormField, 'Nome'), findsOneWidget);
    await close(tester);
  });

  testWidgets('già dentro: niente schermata iniziale', (tester) async {
    await pumpApp(tester, FakeAuthService(signedIn: _davide));

    expect(find.text('I miei viaggi'), findsOneWidget);
    expect(welcome(), findsNothing);
    await close(tester);
  });

  testWidgets('senza Firebase: niente schermata iniziale', (tester) async {
    await pumpApp(tester, const UnavailableAuthService());

    expect(find.text('I miei viaggi'), findsOneWidget);
    expect(welcome(), findsNothing);
    await close(tester);
  });

  testWidgets('se la scelta non si legge, l\'app si apre lo stesso', (
    tester,
  ) async {
    await pumpApp(
      tester,
      FakeAuthService(),
      extra: [
        welcomeDoneProvider.overrideWith(
          (ref) => Stream<bool>.error(StateError('database')),
        ),
      ],
    );

    expect(find.text('I miei viaggi'), findsOneWidget);
    await close(tester);
  });
}
