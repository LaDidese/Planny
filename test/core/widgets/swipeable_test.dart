import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/core/widgets/swipeable.dart';

import '../../helpers/themed_app.dart';

const _archive = SwipeAction(
  color: Colors.teal,
  iconColor: Colors.white,
  icon: Icons.archive_outlined,
);

Widget _row(String title) => Swipeable(
  key: ValueKey(title),
  start: _archive,
  confirmDismiss: (_) async => false,
  child: ListTile(title: Text(title)),
);

void main() {
  /// Trascina [title] di 120 a destra senza lasciare.
  Future<TestGesture> dragHalf(WidgetTester tester, String title) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.text(title)),
    );
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(100, 0));
    await tester.pump();
    return gesture;
  }

  /// Il riquadro che scorre: il Material dentro il Dismissible.
  Finder movingTile(String title) => find.descendant(
    of: find.byType(Dismissible),
    matching: find.ancestor(
      of: find.text(title),
      matching: find.byType(Material),
    ),
  );

  for (final (count, index) in [(1, 0), (3, 0), (3, 1), (3, 2)]) {
    testWidgets('blocco di $count, riga $index: scorre tutto il riquadro', (
      tester,
    ) async {
      final titles = [for (var i = 0; i < count; i++) 'Riga $i'];
      await tester.pumpWidget(
        themedApp(
          Padding(
            padding: const EdgeInsets.all(AppSpacing.block),
            child: ListBlock(children: [for (final t in titles) _row(t)]),
          ),
        ),
      );
      final title = titles[index];
      final before = tester.getTopLeft(movingTile(title).first);

      final gesture = await dragHalf(tester, title);

      // Il riquadro bianco si è spostato con il testo.
      final tile = movingTile(title).first;
      final after = tester.getTopLeft(tile);
      expect(after.dx - before.dx, greaterThan(50));
      final material = tester.widget<Material>(tile);
      final context = tester.element(tile);
      expect(material.color, ListBlock.colorOf(context));
      expect(
        (material.shape! as RoundedRectangleBorder).borderRadius,
        ListBlock.borderRadiusFor(index, count),
      );
      // Sotto, lo sfondo dell'azione: lo ritaglia il Material del blocco
      // con i suoi angoli, una volta sola (nessun ClipRRect in più, che
      // lascerebbe un alone del colore del blocco agli angoli).
      final dismissible = find.ancestor(
        of: find.text(title),
        matching: find.byType(Dismissible),
      );
      expect(
        find.ancestor(of: dismissible, matching: find.byType(ClipRRect)),
        findsNothing,
      );
      final block = tester.widget<Material>(
        find.ancestor(of: dismissible, matching: find.byType(Material)).first,
      );
      expect(block.clipBehavior, Clip.antiAlias);
      expect(
        (block.shape! as RoundedRectangleBorder).borderRadius,
        ListBlock.borderRadiusFor(index, count),
      );
      expect(find.byIcon(Icons.archive_outlined), findsOneWidget);

      await gesture.up();
      await tester.pumpAndSettle();
    });
  }

  testWidgets('fuori da un blocco usa il raggio dato e non aggiunge sfondi', (
    tester,
  ) async {
    await tester.pumpWidget(
      themedApp(
        Swipeable(
          key: const ValueKey('card'),
          start: _archive,
          borderRadius: BorderRadius.circular(AppShapes.extraLarge),
          confirmDismiss: (_) async => false,
          child: const Material(
            color: Colors.indigo,
            child: SizedBox(height: 100, child: Text('Card')),
          ),
        ),
      ),
    );
    final gesture = await dragHalf(tester, 'Card');

    final clip = tester.widget<ClipRRect>(find.byType(ClipRRect).first);
    expect(clip.borderRadius, BorderRadius.circular(AppShapes.extraLarge));
    // Nessun Material in più: si muove la card così com'è.
    expect(
      find.descendant(
        of: find.byType(Dismissible),
        matching: find.byType(Material),
      ),
      findsOneWidget,
    );
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('fuori da un blocco e senza angoli non ritaglia', (tester) async {
    await tester.pumpWidget(
      themedApp(
        Swipeable(
          key: const ValueKey('r'),
          start: _archive,
          child: const SizedBox(height: 60, child: Text('Riga')),
        ),
      ),
    );
    expect(find.byType(ClipRRect), findsNothing);
  });

  testWidgets('con la sola azione verso sinistra funziona', (tester) async {
    await tester.pumpWidget(
      themedApp(
        Swipeable(
          key: const ValueKey('r'),
          end: const SwipeAction(
            color: Colors.red,
            iconColor: Colors.white,
            icon: Icons.delete_outline,
          ),
          confirmDismiss: (_) async => false,
          child: const SizedBox(height: 60, child: Text('Riga')),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Riga')),
    );
    await gesture.moveBy(const Offset(-20, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-100, 0));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('se l\'azione non toglie la riga, la riga torna al suo posto', (
    tester,
  ) async {
    var confirmed = 0;
    var dismissed = 0;
    await tester.pumpWidget(
      themedApp(
        Padding(
          padding: const EdgeInsets.all(AppSpacing.block),
          child: ListBlock(
            children: [
              Swipeable(
                key: const ValueKey('v'),
                start: _archive,
                // Come la spunta della checklist: cambia lo stato e basta.
                confirmDismiss: (_) async {
                  confirmed++;
                  return false;
                },
                onDismissed: (_) => dismissed++,
                child: const ListTile(title: Text('Voce')),
              ),
            ],
          ),
        ),
      ),
    );
    final before = tester.getTopLeft(find.text('Voce'));
    await tester.fling(find.text('Voce'), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(confirmed, 1);
    expect(dismissed, 0);
    expect(tester.getTopLeft(find.text('Voce')), before);
    expect(tester.takeException(), isNull);
  });

  for (final (name, dx, icon) in [
    ('verso destra', 120.0, Icons.archive_outlined),
    ('verso sinistra', -120.0, Icons.delete_outline),
  ]) {
    testWidgets('card: il colore sta sotto tutta la card ($name)', (
      tester,
    ) async {
      await tester.pumpWidget(
        themedApp(
          Padding(
            padding: const EdgeInsets.all(16),
            child: Swipeable(
              key: const ValueKey('card'),
              start: _archive,
              end: const SwipeAction(
                color: Colors.red,
                iconColor: Colors.white,
                icon: Icons.delete_outline,
              ),
              borderRadius: BorderRadius.circular(AppShapes.extraLarge),
              confirmDismiss: (_) async => false,
              child: const Material(
                color: Colors.indigo,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(
                    Radius.circular(AppShapes.extraLarge),
                  ),
                ),
                child: SizedBox(height: 120, child: Text('Card')),
              ),
            ),
          ),
        ),
      );
      final whole = tester.getRect(find.byType(Swipeable));
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Card')),
      );
      await gesture.moveBy(Offset(dx.sign * 20, 0));
      await tester.pump();
      await gesture.moveBy(Offset(dx - dx.sign * 20, 0));
      await tester.pump();

      // Lo sfondo copre tutta la card, anche sotto gli angoli tondi che
      // scorrono (Dismissible colorerebbe solo la striscia scoperta).
      final background = find.byKey(const ValueKey('swipe-background'));
      expect(tester.getRect(background), whole);
      expect(
        find.descendant(of: background, matching: find.byIcon(icon)),
        findsOneWidget,
      );

      await gesture.up();
      await tester.pumpAndSettle();
      // A riposo niente sfondo sotto la card.
      expect(background, findsNothing);
    });
  }
}
