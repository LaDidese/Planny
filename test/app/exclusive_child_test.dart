import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/exclusive_child.dart';

void main() {
  final shared = GlobalKey();

  Widget page(String name) => ExclusiveChild(
    group: 'test',
    placeholder: Text('vuota $name'),
    child: KeyedSubtree(key: shared, child: Text('pieno $name')),
  );

  Widget app(List<String> pages) => Directionality(
    textDirection: TextDirection.ltr,
    child: Column(
      children: [
        for (final p in pages) KeyedSubtree(key: ValueKey(p), child: page(p)),
      ],
    ),
  );

  testWidgets('la pagina più recente prende il contenuto, poi lo ridà', (
    tester,
  ) async {
    await tester.pumpWidget(app(['A']));
    expect(find.text('pieno A'), findsOneWidget);

    // Arriva B mentre A c'è ancora: niente chiave doppia, B prende il
    // contenuto al fotogramma dopo.
    await tester.pumpWidget(app(['A', 'B']));
    expect(tester.takeException(), isNull);
    expect(find.text('pieno A'), findsOneWidget);
    expect(find.text('vuota B'), findsOneWidget);
    await tester.pump();
    expect(find.text('vuota A'), findsOneWidget);
    expect(find.text('pieno B'), findsOneWidget);

    // A se ne va: B tiene il contenuto.
    await tester.pumpWidget(app(['B']));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('pieno B'), findsOneWidget);

    // Arriva C e poi se ne va prima di B: il contenuto torna a B.
    await tester.pumpWidget(app(['B', 'C']));
    await tester.pump();
    expect(find.text('pieno C'), findsOneWidget);
    await tester.pumpWidget(app(['B']));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('pieno B'), findsOneWidget);
  });
}
