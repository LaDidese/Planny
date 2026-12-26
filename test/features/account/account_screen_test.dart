import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/account/ui/account_screen.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/ui/trips_list_screen.dart';
import 'package:tplanner/l10n/app_localizations.dart';

import '../../helpers/fake_auth_service.dart';
import '../../helpers/settle.dart';

const _davide = AppUser(
  uid: 'u1',
  email: 'davide@esempio.it',
  displayName: 'davide',
);

void main() {
  late AppDatabase db;

  /// I miei viaggi → Account, come nell'app.
  Future<void> open(
    WidgetTester tester,
    AuthService auth, {
    String start = '/account',
  }) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    final router = GoRouter(
      initialLocation: start,
      routes: [
        GoRoute(path: '/trips', builder: (_, _) => const TripsListScreen()),
        GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authServiceProvider.overrideWithValue(auth),
        ],
        child: MaterialApp.router(
          locale: const Locale('it'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> fill(WidgetTester tester, String label, String text) async {
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  Future<void> tapButton(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.widgetWithText(FilledButton, label));
    await tester.tap(find.widgetWithText(FilledButton, label));
    await settle(tester);
  }

  testWidgets('I miei viaggi: il pulsante Account apre la pagina', (
    tester,
  ) async {
    await open(tester, FakeAuthService(), start: '/trips');

    await tester.tap(find.byTooltip('Account'));
    await settle(tester);

    expect(find.widgetWithText(FilledButton, 'Accedi'), findsOneWidget);
    await closeDatabase(tester, db.close);
  });

  testWidgets('con l\'accesso il pulsante mostra l\'iniziale', (tester) async {
    await open(tester, FakeAuthService(signedIn: _davide), start: '/trips');

    expect(
      find.descendant(of: find.byTooltip('Account'), matching: find.text('D')),
      findsOneWidget,
    );
    await closeDatabase(tester, db.close);
  });

  testWidgets('accedi: giusto mostra nome ed email', (tester) async {
    final auth = FakeAuthService()..addAccount(_davide, 'password1');
    await open(tester, auth);

    await fill(tester, 'Email', 'davide@esempio.it');
    await fill(tester, 'Password', 'password1');
    await tapButton(tester, 'Accedi');

    expect(find.text('davide'), findsOneWidget);
    expect(find.text('davide@esempio.it'), findsOneWidget);
    await closeDatabase(tester, db.close);
  });

  testWidgets('accedi sbagliato: messaggio, campi ancora compilati', (
    tester,
  ) async {
    final auth = FakeAuthService()..addAccount(_davide, 'password1');
    await open(tester, auth);

    await fill(tester, 'Email', 'davide@esempio.it');
    await fill(tester, 'Password', 'sbagliata');
    await tapButton(tester, 'Accedi');

    expect(find.text('Email o password non corretti'), findsOneWidget);
    expect(find.text('davide@esempio.it'), findsOneWidget);
    expect(auth.currentUser, isNull);
    await closeDatabase(tester, db.close);
  });

  testWidgets('registrati: password corta ferma il modulo', (tester) async {
    final auth = FakeAuthService();
    await open(tester, auth);
    await tester.tap(find.text('Non hai un account? Registrati'));
    await settle(tester);

    await fill(tester, 'Nome', 'Davide');
    await fill(tester, 'Email', 'davide@esempio.it');
    await fill(tester, 'Password', '1234567');
    await tapButton(tester, 'Crea account');

    expect(find.text('La password deve avere almeno 8 caratteri'), findsOne);
    expect(auth.calls, isEmpty);
    await closeDatabase(tester, db.close);
  });

  testWidgets('registrati: account con quel nome', (tester) async {
    final auth = FakeAuthService();
    await open(tester, auth);
    await tester.tap(find.text('Non hai un account? Registrati'));
    await settle(tester);
    expect(find.text('Come ti vedranno gli altri'), findsOneWidget);

    await fill(tester, 'Nome', 'Davide');
    await fill(tester, 'Email', 'davide@esempio.it');
    await fill(tester, 'Password', '12345678');
    await tapButton(tester, 'Crea account');

    expect(auth.currentUser?.displayName, 'Davide');
    expect(find.text('Davide'), findsOneWidget);
    await closeDatabase(tester, db.close);
  });

  testWidgets('senza rete: "Nessuna connessione"', (tester) async {
    final auth = FakeAuthService()..failNext(AuthError.network);
    await open(tester, auth);

    await fill(tester, 'Email', 'davide@esempio.it');
    await fill(tester, 'Password', 'password1');
    await tapButton(tester, 'Accedi');

    expect(find.text('Nessuna connessione: riprova più tardi'), findsOneWidget);
    expect(find.text('davide@esempio.it'), findsOneWidget);
    await closeDatabase(tester, db.close);
  });

  testWidgets('password dimenticata: messaggio anche se l\'email non esiste', (
    tester,
  ) async {
    final auth = FakeAuthService();
    await open(tester, auth);
    await fill(tester, 'Email', 'nessuno@esempio.it');

    await tester.tap(find.text('Password dimenticata?'));
    await settle(tester);
    // L'email scritta è già nel dialogo.
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('nessuno@esempio.it'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Invia'));
    await settle(tester);

    expect(auth.calls, ['sendPasswordReset']);
    expect(
      find.text("Ti abbiamo mandato un'email per reimpostare la password"),
      findsOneWidget,
    );
    await closeDatabase(tester, db.close);
  });

  testWidgets('doppio tocco su Accedi: una sola richiesta', (tester) async {
    final auth = FakeAuthService()
      ..addAccount(_davide, 'password1')
      ..delay = const Duration(milliseconds: 300);
    await open(tester, auth);

    await fill(tester, 'Email', 'davide@esempio.it');
    await fill(tester, 'Password', 'password1');
    final button = find.widgetWithText(FilledButton, 'Accedi');
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button, warnIfMissed: false);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await settle(tester);

    expect(auth.calls, ['signIn']);
    await closeDatabase(tester, db.close);
  });

  testWidgets('senza Firebase: "Account non disponibile"', (tester) async {
    await open(tester, const UnavailableAuthService());

    expect(
      find.text("Account non disponibile su questa versione dell'app"),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsNothing);
    await closeDatabase(tester, db.close);
  });

  group('con l\'accesso', () {
    Finder inDialog(String text) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(text),
    );

    Future<FakeAuthService> signedIn(WidgetTester tester) async {
      final auth = FakeAuthService(signedIn: _davide);
      await open(tester, auth);
      return auth;
    }

    testWidgets('modifica nome', (tester) async {
      final auth = await signedIn(tester);

      await tester.tap(find.text('Modifica nome'));
      await settle(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Davide D.',
      );
      await tester.tap(inDialog('Salva'));
      await settle(tester);

      expect(auth.currentUser?.displayName, 'Davide D.');
      expect(find.text('Davide D.'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('esci: Annulla resta dentro, Esci torna ad Accedi', (
      tester,
    ) async {
      final auth = await signedIn(tester);

      await tester.tap(find.text('Esci'));
      await settle(tester);
      expect(find.text("Uscire dall'account?"), findsOneWidget);
      expect(inDialog('I viaggi restano su questo telefono.'), findsOneWidget);
      await tester.tap(inDialog('Annulla'));
      await settle(tester);
      expect(auth.currentUser, isNotNull);

      await tester.tap(find.text('Esci'));
      await settle(tester);
      await tester.tap(inDialog('Esci'));
      await settle(tester);
      expect(auth.currentUser, isNull);
      expect(find.widgetWithText(FilledButton, 'Accedi'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });

    testWidgets('elimina con password sbagliata: errore, account resta', (
      tester,
    ) async {
      final auth = await signedIn(tester);

      await tester.tap(find.text('Elimina account'));
      await settle(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'sbagliata',
      );
      await tester.pump();
      await tester.tap(inDialog('Elimina'));
      await settle(tester);

      expect(find.text('Email o password non corretti'), findsOneWidget);
      expect(auth.hasAccount('davide@esempio.it'), isTrue);
      expect(auth.currentUser, isNotNull);
      await closeDatabase(tester, db.close);
    });

    testWidgets('elimina con la password giusta: torna ad Accedi', (
      tester,
    ) async {
      final auth = await signedIn(tester);

      await tester.tap(find.text('Elimina account'));
      await settle(tester);
      expect(inDialog('I viaggi restano su questo telefono.'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'password1',
      );
      await tester.pump();
      await tester.tap(inDialog('Elimina'));
      await settle(tester);

      expect(auth.hasAccount('davide@esempio.it'), isFalse);
      expect(auth.currentUser, isNull);
      expect(find.widgetWithText(FilledButton, 'Accedi'), findsOneWidget);
      await closeDatabase(tester, db.close);
    });
  });

  testWidgets('registrati, nome non salvato: "Aggiungi il tuo nome"', (
    tester,
  ) async {
    final auth = FakeAuthService()..failNameAfterRegister = true;
    await open(tester, auth);
    await tester.tap(find.text('Non hai un account? Registrati'));
    await settle(tester);

    await fill(tester, 'Nome', 'Davide');
    await fill(tester, 'Email', 'davide@esempio.it');
    await fill(tester, 'Password', '12345678');
    await tapButton(tester, 'Crea account');

    // L'account c'è: niente errore, ma si chiede il nome.
    expect(auth.currentUser?.displayName, '');
    expect(find.text('Aggiungi il tuo nome'), findsOneWidget);
    await tester.tap(find.text('Aggiungi il tuo nome'));
    await settle(tester);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Davide',
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Salva'),
      ),
    );
    await settle(tester);
    expect(auth.currentUser?.displayName, 'Davide');
    await closeDatabase(tester, db.close);
  });
}
