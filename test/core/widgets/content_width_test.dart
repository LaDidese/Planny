import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/widgets/content_width.dart';

import '../../helpers/themed_app.dart';

/// Finestra di prova larga [width] (pixel logici, densità 1).
void _window(WidgetTester tester, double width, [double height = 1366]) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('sideInset: margine per centrare 840 px', () {
    expect(AppLayout.sideInset(390), 0);
    expect(AppLayout.sideInset(840), 0);
    expect(AppLayout.sideInset(1024), 92);
    expect(AppLayout.sideInset(944), 52);
  });

  for (final (width, wide) in [(599.0, false), (600.0, true), (744.0, true)]) {
    testWidgets('isWide a $width px: $wide', (tester) async {
      _window(tester, width);
      late bool result;
      await tester.pumpWidget(
        themedApp(
          Builder(
            builder: (context) {
              result = AppLayout.isWide(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(result, wide);
    });
  }

  const box = Key('box');

  testWidgets('ContentWidth: 840 centrato su iPad, intero su telefono', (
    tester,
  ) async {
    _window(tester, 1024);
    await tester.pumpWidget(
      themedApp(const ContentWidth(child: SizedBox(key: box, height: 100))),
    );
    final rect = tester.getRect(find.byKey(box));
    expect(rect.width, 840);
    expect(rect.left, 92);
    expect(rect.top, 0);

    _window(tester, 390);
    await tester.pumpWidget(
      themedApp(const ContentWidth(child: SizedBox(key: box, height: 100))),
    );
    expect(tester.getRect(find.byKey(box)).width, 390);
  });

  for (final (width, side) in [(1024.0, 92.0), (390.0, 0.0)]) {
    testWidgets('ContentInsets a $width px passa $side', (tester) async {
      _window(tester, width);
      late double got;
      await tester.pumpWidget(
        themedApp(
          ContentInsets(
            builder: (context, s) {
              got = s;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(got, side);
    });
  }

  testWidgets('nessuno sfondo: i lati restano del colore della schermata', (
    tester,
  ) async {
    _window(tester, 1024);
    await tester.pumpWidget(
      themedApp(
        Column(
          children: [
            const ContentWidth(child: SizedBox(height: 10)),
            Expanded(
              child: ContentInsets(builder: (context, s) => const SizedBox()),
            ),
          ],
        ),
        brightness: Brightness.dark,
      ),
    );
    for (final type in [ContentWidth, ContentInsets]) {
      for (final paint in [ColoredBox, DecoratedBox, Material]) {
        expect(
          find.descendant(of: find.byType(type), matching: find.byType(paint)),
          findsNothing,
          reason: '$type contiene $paint',
        );
      }
    }
  });
}
