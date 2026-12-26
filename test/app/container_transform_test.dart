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
}
