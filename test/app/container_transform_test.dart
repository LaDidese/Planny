import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/container_transform.dart';

const _origin = TransitionOrigin(
  rect: Rect.fromLTWH(20, 100, 200, 80),
  radius: BorderRadius.all(Radius.circular(28)),
  color: Colors.indigo,
);

Widget _app(GoRouter router, {bool reduceMotion = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduceMotion),
  child: MaterialApp.router(routerConfig: router),
);

GoRouter _router({bool reduceMotion = false}) => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const Scaffold(body: Text('Elenco')),
      routes: [
        GoRoute(
          path: 'p',
          pageBuilder: (context, state) => containerTransformPage<void>(
            key: state.pageKey,
            origin: TransitionOrigins.forPage(state.pageKey, 'k'),
            reduceMotion: reduceMotion,
            child: const Scaffold(body: Text('Pagina')),
          ),
        ),
      ],
    ),
  ],
);

final _box = find.byKey(const ValueKey('container-transform'));

void main() {
  test('il riquadro registrato si prende una volta sola', () {
    TransitionOrigins.set('x', _origin);
    expect(TransitionOrigins.take('x'), same(_origin));
    expect(TransitionOrigins.take('x'), isNull);
  });

  testWidgets('la pagina nasce dal riquadro e ci torna', (tester) async {
    final router = _router();
    await tester.pumpWidget(_app(router));
    TransitionOrigins.set('k', _origin);
    router.go('/p');
    await tester.pump();
    await tester.pump(Durations.long2 ~/ 2);

    final full =
        Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
    var rect = tester.getRect(_box);
    expect(rect.width, inExclusiveRange(200, full.width));
    expect(rect.top, inExclusiveRange(0, 100));
    final clip = tester.widget<ClipRRect>(
      find.descendant(of: _box, matching: find.byType(ClipRRect)).first,
    );
    final radius = (clip.borderRadius as BorderRadius).topLeft.x;
    expect(radius, inExclusiveRange(0, 28));

    await tester.pumpAndSettle();
    expect(tester.getRect(_box), full);
    expect(find.text('Pagina'), findsOneWidget);

    // Indietro: si richiude verso lo stesso riquadro.
    router.pop();
    await tester.pump();
    await tester.pump(Durations.long2 * 0.9);
    rect = tester.getRect(_box);
    expect(rect.width, lessThan(full.width * 0.5));
    expect(rect.center.dy, closeTo(_origin.rect.center.dy, 60));
    await tester.pumpAndSettle();
    expect(find.text('Elenco'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('senza riquadro (link diretto) solo una dissolvenza', (
    tester,
  ) async {
    final router = _router();
    await tester.pumpWidget(_app(router));
    router.go('/p');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_box, findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Pagina'), findsOneWidget);
  });

  testWidgets('con "Riduci movimento" solo una dissolvenza', (tester) async {
    final router = _router(reduceMotion: true);
    await tester.pumpWidget(_app(router, reduceMotion: true));
    TransitionOrigins.set('k', _origin);
    router.go('/p');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_box, findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Pagina'), findsOneWidget);
  });

  test('una pagina che si chiude non cancella il riquadro di quella nuova', () {
    const pageKey = ValueKey('/trips/x');
    const other = TransitionOrigin(
      rect: Rect.fromLTWH(0, 300, 300, 72),
      radius: BorderRadius.all(Radius.circular(4)),
      color: Colors.white,
    );
    TransitionOrigins.set('z', _origin);
    expect(TransitionOrigins.forPage(pageKey, 'z'), same(_origin));
    // Una pagina nuova con la stessa chiave nasce da un altro riquadro...
    TransitionOrigins.set('z', other);
    expect(TransitionOrigins.forPage(pageKey, 'z'), same(other));
    // ...e la vecchia, finendo di chiudersi, dimentica solo il suo.
    TransitionOrigins.forget(pageKey, _origin);
    expect(TransitionOrigins.forPage(pageKey, 'z'), same(other));
    TransitionOrigins.forget(pageKey, other);
    expect(TransitionOrigins.forPage(pageKey, 'z'), isNull);
  });

  group('chiudendo segue il riquadro dove sta adesso', () {
    final top = ValueNotifier<double>(100);
    final shown = ValueNotifier<bool>(true);
    setUp(() {
      top.value = 100;
      shown.value = true;
    });

    GoRouter router() => GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: shown,
              builder: (context, isShown, _) => ValueListenableBuilder<double>(
                valueListenable: top,
                builder: (context, y, _) => Stack(
                  children: [
                    if (isShown)
                      Positioned(
                        left: 20,
                        top: y,
                        width: 200,
                        height: 80,
                        child: Builder(
                          builder: (cardContext) => GestureDetector(
                            onTap: () {
                              TransitionOrigins.set(
                                'k',
                                originOf(
                                  cardContext,
                                  radius: BorderRadius.circular(28),
                                  color: Colors.indigo,
                                ),
                              );
                              GoRouter.of(context).go('/p');
                            },
                            child: const ColoredBox(
                              color: Colors.indigo,
                              child: Text('Card'),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          routes: [
            GoRoute(
              path: 'p',
              pageBuilder: (context, state) => containerTransformPage<void>(
                key: state.pageKey,
                origin: TransitionOrigins.forPage(state.pageKey, 'k'),
                child: const Scaffold(body: Text('Pagina')),
              ),
            ),
          ],
        ),
      ],
    );

    testWidgets('la card si è spostata: si richiude nel posto nuovo', (
      tester,
    ) async {
      final r = router();
      await tester.pumpWidget(_app(r));
      await tester.tap(find.text('Card'));
      await tester.pumpAndSettle();
      top.value = 400;
      await tester.pump();
      r.pop();
      await tester.pump();
      await tester.pump(Durations.long2 * 0.95);
      expect(tester.getRect(_box).center.dy, closeTo(440, 60));
      await tester.pumpAndSettle();
    });

    testWidgets('la card non c\'è più: la pagina sfuma a tutto schermo', (
      tester,
    ) async {
      final r = router();
      await tester.pumpWidget(_app(r));
      await tester.tap(find.text('Card'));
      await tester.pumpAndSettle();
      shown.value = false;
      await tester.pump();
      r.pop();
      await tester.pump();
      await tester.pump(Durations.long2 * 0.7);
      final full =
          Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(tester.getRect(_box), full);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
