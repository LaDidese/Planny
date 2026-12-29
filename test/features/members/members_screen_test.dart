import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/router.dart';
import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/sync/fake_remote_store.dart';
import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/sync_providers.dart';
import 'package:tplanner/features/account/ui/account_screen.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expense_split.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/members/data/member_providers.dart';
import 'package:tplanner/features/members/data/members_table.dart';
import 'package:tplanner/features/members/ui/members_screen.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';
import 'package:tplanner/features/trips/ui/trip_more_screen.dart';
import 'package:tplanner/l10n/app_localizations.dart';

import '../../helpers/fake_auth_service.dart';
import '../../helpers/settle.dart';

const _anna = AppUser(uid: 'ua', email: 'anna@esempio.it', displayName: 'Anna');

void main() {
  late AppDatabase db;
  late FakeRemoteStore cloud;
  late FakeAuthService auth;
  late String tripId;
  final clipboard = <String>[];

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    cloud = FakeRemoteStore();
    clipboard.clear();
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });

  Future<void> open(
    WidgetTester tester, {
    AppUser? user = _anna,
    double textScale = 1,
    List<Object> overrides = const [],
    String currency = 'JPY',
  }) async {
    auth = FakeAuthService(signedIn: user);
    db = AppDatabase(NativeDatabase.memory());
    tripId = (await tester.runAsync(
      () => TripRepository(db).createTrip(
        title: 'Giappone 2027',
        destination: 'Tokyo',
        startDate: DateTime(2027, 4, 1),
        endDate: DateTime(2027, 4, 15),
        timeZone: 'Asia/Tokyo',
        baseCurrency: currency,
      ),
    ))!;
    final router = GoRouter(
      initialLocation: '/trips/$tripId/more',
      routes: [
        GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
        GoRoute(
          path: '/trips',
          builder: (_, _) => const Scaffold(body: Text('I miei viaggi')),
        ),
        GoRoute(
          path: '/trips/:tripId/more',
          builder: (_, s) => Scaffold(
            body: TripMoreScreen(tripId: s.pathParameters['tripId']!),
          ),
        ),
        GoRoute(
          path: '/trips/:tripId/members',
          builder: (_, s) => MembersScreen(tripId: s.pathParameters['tripId']!),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authServiceProvider.overrideWithValue(auth),
          remoteStoreProvider.overrideWithValue(cloud),
          ...overrides.cast(),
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

  /// Fa passare il ritardo del sincronizzatore e chiude tutto.
  Future<void> close(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await closeDatabase(tester, db.close);
  }

  Future<void> share(WidgetTester tester) async {
    // Su uno schermo piccolo la voce va prima raggiunta scorrendo.
    await tester.scrollUntilVisible(find.text('Condividi viaggio'), 100);
    await tester.pump();
    await tap(tester, find.text('Condividi viaggio'));
    await tap(tester, find.widgetWithText(TextButton, 'Condividi'));
  }

  String shownCode(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('inviteCode'))).data!;

  Future<void> addBruno(WidgetTester tester, {String name = 'Bruno'}) async {
    final now = DateTime.now().toUtc();
    await tester.runAsync(() async {
      await cloud.write([
        RemoteRow(
          collection: SyncCollection.members,
          tripId: tripId,
          id: 'ub',
          data: {
            'id': 'ub',
            'tripId': tripId,
            'uid': 'ub',
            'displayName': name,
            'role': 'participant',
            'createdAt': now,
            'updatedAt': now,
            'deletedAt': null,
          },
        ),
      ]);
    });
    await settle(tester);
  }

  testWidgets('conferma, poi Membri con codice grande e scadenza', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.text('Condividi viaggio'));

    expect(find.text('Condividi «Giappone 2027»?'), findsOneWidget);
    expect(
      find.text(
        'Il viaggio andrà online e chi ha il codice potrà vederlo e '
        'modificarlo. I documenti personali restano solo su questo telefono.',
      ),
      findsOneWidget,
    );
    await tap(tester, find.widgetWithText(TextButton, 'Condividi'));

    expect(find.byType(MembersScreen), findsOneWidget);
    expect(find.text('Anna'), findsOneWidget);
    expect(find.text('Organizzatore'), findsOneWidget);
    final code = shownCode(tester);
    expect(code, hasLength(8));
    final invite = (await tester.runAsync(() => cloud.readInvite(code)))!;
    final date = DateFormat.MMMd('it').format(invite.expiresAt.toLocal());
    expect(find.text('Vale fino al $date'), findsOneWidget);
    await close(tester);
  });

  testWidgets('la barra di avanzamento non sposta la scheda del codice', (
    tester,
  ) async {
    await open(tester);
    await share(tester);
    final card = find.byType(Card);
    final before = tester.getTopLeft(card);
    final busy = ProviderScope.containerOf(
      tester.element(find.byType(MembersScreen)),
    ).read(sharingBusyProvider.notifier);
    final done = Completer<void>();
    unawaited(busy.run(tripId, () => done.future));
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.getTopLeft(card), before);

    done.complete();
    await settle(tester);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.getTopLeft(card), before);
    await close(tester);
  });

  testWidgets('Annulla non condivide', (tester) async {
    await open(tester);
    await tap(tester, find.text('Condividi viaggio'));
    await tap(tester, find.text('Annulla'));

    expect(find.byType(MembersScreen), findsNothing);
    expect(cloud.writes, isEmpty);
    await close(tester);
  });

  testWidgets('condiviso: in Altro c\'è "Membri"', (tester) async {
    await open(tester);
    await share(tester);
    await tap(tester, find.byIcon(Icons.arrow_back));

    expect(find.text('Condividi viaggio'), findsNothing);
    await tap(tester, find.widgetWithText(ListTile, 'Membri'));
    expect(find.byType(MembersScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('Copia mette il codice negli appunti', (tester) async {
    await open(tester);
    await share(tester);

    await tap(tester, find.text('Copia'));

    expect(clipboard, [shownCode(tester)]);
    expect(find.text('Codice copiato'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Nuovo codice cambia il codice', (tester) async {
    await open(tester);
    await share(tester);
    final old = shownCode(tester);

    await tap(tester, find.text('Nuovo codice'));

    expect(shownCode(tester), isNot(old));
    expect(await tester.runAsync(() => cloud.readInvite(old)), isNull);
    await close(tester);
  });

  testWidgets('aprendo Membri il codice arriva dal cloud (altro telefono '
      'dello stesso organizzatore)', (tester) async {
    await open(tester);
    await share(tester);
    final code = shownCode(tester);
    await tap(tester, find.byIcon(Icons.arrow_back));
    // Come su un telefono che non ha mai creato il codice.
    await tester.runAsync(() => db.delete(db.appSettings).go());
    await settle(tester);

    await tap(tester, find.widgetWithText(ListTile, 'Membri'));

    expect(shownCode(tester), code);
    await close(tester);
  });

  testWidgets('togliere un membro chiede conferma', (tester) async {
    await open(tester);
    await share(tester);
    await addBruno(tester);
    expect(find.text('Bruno'), findsOneWidget);

    await tap(tester, find.byTooltip('Togli Bruno'));
    expect(find.text('Togliere Bruno?'), findsOneWidget);
    await tap(tester, find.text('Annulla'));
    expect(find.text('Bruno'), findsOneWidget);

    await tap(tester, find.byTooltip('Togli Bruno'));
    await tap(tester, find.widgetWithText(FilledButton, 'Togli'));

    expect(find.text('Bruno'), findsNothing);
    final ids = (await tester.runAsync(() => cloud.watchTrip(tripId).first))!
        .map((r) => r.id);
    expect(ids, isNot(contains('ub')));
    await close(tester);
  });

  testWidgets('dopo "Togli" il messaggio offre un nuovo codice', (
    tester,
  ) async {
    await open(tester);
    await share(tester);
    await addBruno(tester);
    final old = shownCode(tester);

    await tap(tester, find.byTooltip('Togli Bruno'));
    await tap(tester, find.widgetWithText(FilledButton, 'Togli'));

    expect(
      find.text('Hai tolto Bruno. Con un nuovo codice non potrà rientrare'),
      findsOneWidget,
    );
    await tap(tester, find.widgetWithText(SnackBarAction, 'Nuovo codice'));

    expect(shownCode(tester), isNot(old));
    expect(await tester.runAsync(() => cloud.readInvite(old)), isNull);
    expect(
      find.text('Hai tolto Bruno. Con un nuovo codice non potrà rientrare'),
      findsNothing,
    );
    await close(tester);
  });

  testWidgets('uscendo da Membri il messaggio "Nuovo codice" sparisce', (
    tester,
  ) async {
    await open(tester);
    await share(tester);
    await addBruno(tester);
    await tap(tester, find.byTooltip('Togli Bruno'));
    await tap(tester, find.widgetWithText(FilledButton, 'Togli'));
    expect(find.widgetWithText(SnackBarAction, 'Nuovo codice'), findsOneWidget);

    await tap(tester, find.byIcon(Icons.arrow_back));
    // Il tempo dell'animazione di chiusura del messaggio.
    await settle(tester);

    expect(find.byType(MembersScreen), findsNothing);
    expect(find.widgetWithText(SnackBarAction, 'Nuovo codice'), findsNothing);
    await close(tester);
  });

  testWidgets('un partecipante vede i membri ma nessuna azione', (
    tester,
  ) async {
    await open(tester);
    await share(tester);
    await addBruno(tester);
    // Il telefono diventa quello di un partecipante.
    await tester.runAsync(
      () => (db.update(db.members)..where((m) => m.id.equals('ua'))).write(
        const MembersCompanion(role: Value(MemberRole.participant)),
      ),
    );
    await settle(tester);

    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Nuovo codice'), findsNothing);
    expect(find.text('Copia'), findsNothing);
    expect(find.byTooltip('Togli Bruno'), findsNothing);
    await close(tester);
  });

  Future<void> becomeParticipant(WidgetTester tester) async {
    await tester.runAsync(
      () => (db.update(db.members)..where((m) => m.id.equals('ua'))).write(
        const MembersCompanion(role: Value(MemberRole.participant)),
      ),
    );
    await settle(tester);
  }

  testWidgets("un partecipante esce dal viaggio dalla pagina Membri", (
    tester,
  ) async {
    await open(tester);
    await share(tester);
    await addBruno(tester);
    await becomeParticipant(tester);

    final leave = find.widgetWithText(ListTile, 'Esci dal viaggio');
    await tester.scrollUntilVisible(leave, 100);
    expect(tester.widget<ListTile>(leave).enabled, isTrue);
    await tap(tester, leave);
    expect(find.text('Uscire da «Giappone 2027»?'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Esci'));

    expect(find.text('I miei viaggi'), findsOneWidget);
    expect(find.text('Sei uscito dal viaggio'), findsOneWidget);
    final trip = await tester.runAsync(
      () =>
          (db.select(db.trips)..where((t) => t.id.equals(tripId))).getSingle(),
    );
    expect(trip!.remoteRemovedAt, isNotNull);
    final ids = (await tester.runAsync(() => cloud.watchTrip(tripId).first))!
        .map((r) => r.id);
    expect(ids, isNot(contains('ua')));
    await close(tester);
  });

  testWidgets("l'organizzatore non ha \"Esci dal viaggio\"", (tester) async {
    await open(tester);
    await share(tester);

    expect(find.text('Esci dal viaggio'), findsNothing);
    await close(tester);
  });

  testWidgets('"Esci dal viaggio" è spento finché non si sa il ruolo', (
    tester,
  ) async {
    await open(
      tester,
      overrides: [
        participantTripIdsProvider.overrideWith((ref) => const Stream.empty()),
      ],
    );
    await share(tester);
    await becomeParticipant(tester);

    final leave = find.widgetWithText(ListTile, 'Esci dal viaggio');
    await tester.scrollUntilVisible(leave, 100);
    expect(tester.widget<ListTile>(leave).enabled, isFalse);
    await close(tester);
  });

  /// Il secondo membro ha pagato 60,00 € divisi a metà con Anna.
  /// Con [payerId] 'ua' paga Anna, e il saldo si rovescia.
  Future<void> addExpense(
    WidgetTester tester, {
    String name = 'Bruno',
    String payerId = 'ub',
  }) async {
    await tester.runAsync(
      () => ExpenseRepository(db).createExpense(
        tripId: tripId,
        amountMinor: 6000,
        currency: 'EUR',
        baseAmountMinor: 6000,
        fxRateToBase: 1,
        fxRateDate: DateTime(2027, 4, 2),
        fxSource: FxSource.identity,
        category: ExpenseCategory.food,
        date: DateTime(2027, 4, 2),
        payerId: payerId,
        split: ExpenseSplit(
          payerName: payerId == 'ua' ? 'Anna' : name,
          mode: SplitMode.equal,
          members: [
            const SplitMember(id: 'ua', name: 'Anna'),
            SplitMember(id: 'ub', name: name),
          ],
        ),
      ),
    );
    await settle(tester);
  }

  /// La riga del saldo aperto, di chiunque sia.
  final openBalance = find.textContaining(
    RegExp('(deve|devi) ancora', caseSensitive: false),
  );

  testWidgets('Esci dal viaggio con un debito: la conferma dice Devi ancora '
      '30,00 € al gruppo e si può uscire', (tester) async {
    await open(tester, currency: 'EUR');
    await share(tester);
    await addBruno(tester);
    await addExpense(tester);
    await becomeParticipant(tester);

    final leave = find.widgetWithText(ListTile, 'Esci dal viaggio');
    await tester.scrollUntilVisible(leave, 100);
    await tap(tester, leave);

    expect(find.text('Devi ancora 30,00\u00a0€ al gruppo'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Esci'));

    expect(find.text('Sei uscito dal viaggio'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Togli Marco in credito: la conferma dice Il gruppo deve ancora '
      '30,00 € a Marco e si può togliere', (tester) async {
    await open(tester, currency: 'EUR');
    await share(tester);
    await addBruno(tester, name: 'Marco');
    await addExpense(tester, name: 'Marco');

    await tap(tester, find.byTooltip('Togli Marco'));

    expect(
      find.text('Il gruppo deve ancora 30,00\u00a0€ a Marco'),
      findsOneWidget,
    );
    await tap(tester, find.widgetWithText(FilledButton, 'Togli'));

    expect(find.byTooltip('Togli Marco'), findsNothing);
    await close(tester);
  });

  testWidgets('Esci dal viaggio in credito: Il gruppo ti deve ancora', (
    tester,
  ) async {
    await open(tester, currency: 'EUR');
    await share(tester);
    await addBruno(tester);
    await addExpense(tester, payerId: 'ua');
    await becomeParticipant(tester);

    final leave = find.widgetWithText(ListTile, 'Esci dal viaggio');
    await tester.scrollUntilVisible(leave, 100);
    await tap(tester, leave);

    expect(find.text('Il gruppo ti deve ancora 30,00\u00a0€'), findsOneWidget);
    await tap(tester, find.text('Annulla'));
    await close(tester);
  });

  testWidgets('Togli Marco in debito: Marco deve ancora al gruppo', (
    tester,
  ) async {
    await open(tester, currency: 'EUR');
    await share(tester);
    await addBruno(tester, name: 'Marco');
    await addExpense(tester, name: 'Marco', payerId: 'ua');

    await tap(tester, find.byTooltip('Togli Marco'));

    expect(
      find.text('Marco deve ancora 30,00\u00a0€ al gruppo'),
      findsOneWidget,
    );
    await tap(tester, find.text('Annulla'));
    await close(tester);
  });

  testWidgets('saldo 0: nessuna riga in più', (tester) async {
    await open(tester, currency: 'EUR');
    await share(tester);
    await addBruno(tester);

    await tap(tester, find.byTooltip('Togli Bruno'));
    expect(find.text('Togliere Bruno?'), findsOneWidget);
    expect(openBalance, findsNothing);
    await tap(tester, find.text('Annulla'));

    await becomeParticipant(tester);
    final leave = find.widgetWithText(ListTile, 'Esci dal viaggio');
    await tester.scrollUntilVisible(leave, 100);
    await tap(tester, leave);
    expect(find.text('Uscire da «Giappone 2027»?'), findsOneWidget);
    expect(openBalance, findsNothing);
    await tap(tester, find.text('Annulla'));
    await close(tester);
  });

  testWidgets('senza account porta ad Account con il messaggio', (
    tester,
  ) async {
    await open(tester, user: null);

    await tap(tester, find.text('Condividi viaggio'));

    expect(find.byType(AccountScreen), findsOneWidget);
    expect(find.text('Per condividere serve un account'), findsOneWidget);
    expect(cloud.writes, isEmpty);
    await close(tester);
  });

  testWidgets('senza rete lo dice; poi "Nuovo codice" completa', (
    tester,
  ) async {
    await open(tester);
    cloud.online = false;
    await share(tester);

    expect(find.byType(MembersScreen), findsOneWidget);
    expect(find.text('Nessuna connessione: riprova più tardi'), findsOneWidget);
    expect(find.text('Nessun codice attivo'), findsOneWidget);
    expect(find.text('Copia'), findsNothing);

    cloud.online = true;
    await tap(tester, find.text('Nuovo codice'));

    expect(shownCode(tester), hasLength(8));
    await close(tester);
  });

  testWidgets('senza nome chiede "Come ti chiami?" e lo salva', (tester) async {
    await open(
      tester,
      user: const AppUser(uid: 'ua', email: 'a@e.it', displayName: ''),
    );
    await tap(tester, find.text('Condividi viaggio'));
    expect(find.text('Come ti chiami?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Anna');
    await tester.pump();
    await tap(tester, find.text('Salva'));
    await tap(tester, find.widgetWithText(TextButton, 'Condividi'));

    expect(auth.currentUser!.displayName, 'Anna');
    expect(find.text('Anna'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a 320 px con testo 2x niente esce dallo schermo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await open(tester, textScale: 2);
    await share(tester);
    await addBruno(tester);

    expect(tester.takeException(), isNull);
    await close(tester);
  });

  test('l\'app ha la rotta /trips/:tripId/members', () {
    final match = appRouter.configuration.findMatch(
      Uri.parse('/trips/abc/members'),
    );
    expect(match.isError, isFalse);
    expect(match.last.matchedLocation, '/trips/abc/members');
  });
}
