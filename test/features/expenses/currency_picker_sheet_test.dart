import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/features/expenses/ui/currency_picker_sheet.dart';

import '../../helpers/localized_app.dart';

void main() {
  String? picked;

  Future<void> openPicker(WidgetTester tester) async {
    picked = null;
    await tester.pumpWidget(
      localizedApp(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                picked = await showCurrencyPicker(
                  context,
                  tripCurrency: 'JPY',
                  used: const ['EUR', 'JPY'],
                  selected: 'JPY',
                );
              },
              child: const Text('Apri'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Apri'));
    await tester.pumpAndSettle();
  }

  Finder tile(String code) =>
      find.ancestor(of: find.text(code), matching: find.byType(ListTile));

  testWidgets('la valuta del viaggio è la prima, poi le usate', (tester) async {
    await openPicker(tester);

    final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect((tiles[0].leading! as Text).data, 'JPY');
    expect((tiles[1].leading! as Text).data, 'EUR');
  });

  testWidgets('cercando "yen" compare JPY; il tocco la restituisce', (
    tester,
  ) async {
    await openPicker(tester);
    await tester.enterText(find.byType(TextField), 'yen');
    await tester.pumpAndSettle();

    expect(find.text('Yen giapponese'), findsOneWidget);
    expect(find.text('Euro'), findsNothing);
    await tester.tap(tile('JPY'));
    await tester.pumpAndSettle();
    expect(picked, 'JPY');
  });

  testWidgets('cercando per codice; VND dice "cambio di mercato"', (
    tester,
  ) async {
    await openPicker(tester);
    await tester.enterText(find.byType(TextField), 'vnd');
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: tile('VND'),
        matching: find.text('cambio di mercato'),
      ),
      findsOneWidget,
    );
    // Le valute della BCE non hanno la scritta.
    await tester.enterText(find.byType(TextField), 'usd');
    await tester.pumpAndSettle();
    expect(find.text('cambio di mercato'), findsNothing);
  });
}
