import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/fade_through_branches.dart';

/// Una scheda con un contatore: serve a vedere se il suo stato resta.
class _Counter extends StatefulWidget {
  const _Counter(this.name);
  final String name;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var _n = 0;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => _n++),
    child: Text('${widget.name} $_n'),
  );
}

Widget _app(int index, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: FadeThroughBranches(
      currentIndex: index,
      children: const [_Counter('A'), _Counter('B'), _Counter('C')],
    ),
  ),
);

double _opacity(WidgetTester tester, String text) => tester
    .widget<FadeTransition>(
      find
          .ancestor(
            of: find.textContaining(text, skipOffstage: false),
            matching: find.byType(FadeTransition),
          )
          .first,
    )
    .opacity
    .value;

double _scale(WidgetTester tester, String text) => tester
    .widget<ScaleTransition>(
      find
          .ancestor(
            of: find.textContaining(text, skipOffstage: false),
            matching: find.byType(ScaleTransition),
          )
          .first,
    )
    .scale
    .value;

void main() {
  testWidgets('la scheda uscente sfuma, poi entra la nuova da 0,92', (
    tester,
  ) async {
    await tester.pumpWidget(_app(0));
    expect(find.text('A 0'), findsOneWidget);
    expect(find.text('B 0'), findsNothing); // fuori scena

    await tester.pumpWidget(_app(1));
    // Prima parte (90 ms su 300): A sta sparendo, B non c'è ancora.
    await tester.pump(const Duration(milliseconds: 45));
    expect(find.text('A 0'), findsOneWidget);
    expect(_opacity(tester, 'A'), inExclusiveRange(0, 1));
    expect(_opacity(tester, 'B'), 0);
    // A non si tocca più mentre sparisce.
    expect(find.text('A 0').hitTestable(), findsNothing);

    // Seconda parte: B compare crescendo.
    await tester.pump(const Duration(milliseconds: 105));
    expect(_opacity(tester, 'B'), inExclusiveRange(0, 1));
    expect(_scale(tester, 'B'), inExclusiveRange(0.92, 1));

    await tester.pumpAndSettle();
    expect(find.text('A 0'), findsNothing);
    expect(find.text('B 0').hitTestable(), findsOneWidget);
    expect(_opacity(tester, 'B'), 1);
    expect(_scale(tester, 'B'), 1);
  });

  testWidgets('ogni scheda tiene il suo stato', (tester) async {
    await tester.pumpWidget(_app(0));
    await tester.tap(find.text('A 0'));
    await tester.pump();
    await tester.pumpWidget(_app(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B 0'));
    await tester.pumpWidget(_app(0));
    await tester.pumpAndSettle();
    expect(find.text('A 1'), findsOneWidget);
    await tester.pumpWidget(_app(1));
    await tester.pumpAndSettle();
    expect(find.text('B 1'), findsOneWidget);
  });

  testWidgets('cambio veloce di due schede: resta solo l\'ultima', (
    tester,
  ) async {
    await tester.pumpWidget(_app(0));
    await tester.pumpWidget(_app(1));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(_app(2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('C 0').hitTestable(), findsOneWidget);
    expect(find.text('A 0'), findsNothing);
    expect(find.text('B 0'), findsNothing);
  });

  testWidgets('con "Riduci movimento" solo una dissolvenza breve', (
    tester,
  ) async {
    await tester.pumpWidget(_app(0, reduceMotion: true));
    await tester.pumpWidget(_app(1, reduceMotion: true));
    await tester.pump(const Duration(milliseconds: 40));
    expect(_scale(tester, 'B'), 1);
    expect(_opacity(tester, 'B'), inExclusiveRange(0, 1));
    // Finisce in 100 ms (Durations.short2).
    await tester.pump(const Duration(milliseconds: 70));
    expect(_opacity(tester, 'B'), 1);
    expect(find.text('A 0'), findsNothing);
  });

  testWidgets('i pulsanti delle schede nascoste non disturbano le pagine', (
    tester,
  ) async {
    Widget tab(String name) => Scaffold(
      body: Text(name),
      floatingActionButton: FloatingActionButton(
        onPressed: () {},
        child: const Icon(Icons.add),
      ),
    );
    final navigator = GlobalKey<NavigatorState>();
    Widget app(int index) => MaterialApp(
      navigatorKey: navigator,
      home: FadeThroughBranches(
        currentIndex: index,
        children: [tab('A'), tab('B')],
      ),
    );
    await tester.pumpWidget(app(0));
    await tester.pumpWidget(app(1));
    await tester.pumpAndSettle();
    // Una pagina nuova sopra: Flutter cerca gli "Hero" della pagina sotto.
    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('Pagina')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Pagina'), findsOneWidget);
  });
}
