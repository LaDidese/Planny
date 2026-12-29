import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';

import 'package:tplanner/features/expenses/data/expense_split.dart';
import 'package:tplanner/features/expenses/ui/split_sheet.dart';

import '../../helpers/localized_app.dart';

void main() {
  SplitPerson person(SplitDraft draft, String id) =>
      draft.people.firstWhere((p) => p.id == id);

  testWidgets('foglio: un solo margine di 20 e la riga "Restano" sempre '
      'riservata, così "Fatto" non salta', (tester) async {
    final draft = SplitDraft.everyone(['ua', 'um'])..mode = SplitMode.amounts;
    addTearDown(draft.dispose);
    await tester.pumpWidget(
      localizedApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSplitSheet(
                context,
                draft: draft,
                nameOf: (id) => id,
                amountMinor: 1000,
                currency: 'EUR',
                baseAmountMinor: 1000,
                baseCurrency: 'EUR',
                payerId: 'ua',
              ),
              child: const Text('apri'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('apri'));
    await tester.pumpAndSettle();

    final done = find.widgetWithText(FilledButton, 'Fatto');
    final unbalanced = tester.getRect(done);
    final gap = find.textContaining('Restano');
    final sheet = tester.getRect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(ListView),
      ),
    );
    expect(tester.getRect(gap).left - sheet.left, AppShapes.inset);
    expect(tester.getRect(find.text('Diviso tra')).left - sheet.left, 20);
    expect(unbalanced.left - sheet.left, 20);
    expect(sheet.right - unbalanced.right, 20);
    for (final tile in tester.widgetList<CheckboxListTile>(
      find.byType(CheckboxListTile),
    )) {
      expect(
        tile.contentPadding,
        const EdgeInsets.symmetric(horizontal: AppShapes.inset),
      );
    }

    person(draft, 'ua').amount.text = '7';
    person(draft, 'um').amount.text = '3';
    await tester.pumpAndSettle();
    expect(gap, findsNothing);
    expect(tester.getRect(done), unbalanced);
  });

  test('everyone: tutti spuntati, in parti uguali, una quota a testa', () {
    final draft = SplitDraft.everyone(['ua', 'um']);
    addTearDown(draft.dispose);

    expect(draft.mode, SplitMode.equal);
    expect(draft.checked.map((p) => p.id), ['ua', 'um']);
    expect(draft.everyone, isTrue);
    expect(draft.touched, isFalse);
    expect(draft.people.every((p) => p.shares == 1), isTrue);
  });

  test('fromSplit: attivi nell’ordine dato, poi gli ex membri spuntati', () {
    const split = ExpenseSplit(
      payerName: 'Anna',
      mode: SplitMode.amounts,
      members: [
        SplitMember(id: 'ua', name: 'Anna', amountMinor: 1250),
        SplitMember(id: 'ul', name: 'Luca', amountMinor: 750),
      ],
    );
    final draft = SplitDraft.fromSplit(
      split,
      activeIds: ['ua', 'um'],
      currency: 'EUR',
    );
    addTearDown(draft.dispose);

    expect(draft.people.map((p) => p.id), ['ua', 'um', 'ul']);
    expect(person(draft, 'um').checked, isFalse);
    expect(person(draft, 'ul').ex, isTrue);
    expect(person(draft, 'ul').checked, isTrue);
    expect(person(draft, 'ua').amount.text, '12,50');
    expect(draft.everyone, isFalse);
    expect(draft.isComplete(2000, 'EUR'), isTrue);
  });

  test('toggle: l’ultimo spuntato resta, un ex membro tolto esce', () {
    const split = ExpenseSplit(
      payerName: 'Anna',
      mode: SplitMode.equal,
      members: [
        SplitMember(id: 'ua', name: 'Anna'),
        SplitMember(id: 'ul', name: 'Luca'),
      ],
    );
    final draft = SplitDraft.fromSplit(
      split,
      activeIds: ['ua'],
      currency: 'EUR',
    );
    addTearDown(draft.dispose);

    draft.toggle(person(draft, 'ul'));
    expect(draft.people.map((p) => p.id), ['ua']);
    expect(draft.touched, isTrue);

    draft.toggle(person(draft, 'ua'));
    expect(person(draft, 'ua').checked, isTrue, reason: 'almeno uno');
  });

  test('importi diversi: si salva solo con la somma esatta e non zero', () {
    final draft = SplitDraft.everyone(['ua', 'um'])..mode = SplitMode.amounts;
    addTearDown(draft.dispose);

    person(draft, 'ua').amount.text = '7';
    person(draft, 'um').amount.text = '2';
    expect(draft.isComplete(1000, 'EUR'), isFalse);
    expect(draft.amountsGap(1000, 'EUR'), 100);

    person(draft, 'um').amount.text = '3';
    expect(draft.isComplete(1000, 'EUR'), isTrue);
    expect(draft.amountsGap(1200, 'EUR'), 200);
    expect(draft.isComplete(1200, 'EUR'), isFalse);

    person(draft, 'um').amount.text = '4';
    expect(draft.amountsGap(1000, 'EUR'), -100);

    // Un importo che la valuta non ammette (yen senza decimali).
    person(draft, 'um').amount.text = '3,5';
    expect(draft.amountsGap(1000, 'JPY'), isNull);
    expect(draft.isComplete(1000, 'JPY'), isFalse);

    person(draft, 'ua').amount.text = '';
    person(draft, 'um').amount.text = '0';
    expect(draft.isComplete(0, 'EUR'), isFalse, reason: 'importo zero');
  });

  test('toSplit: un campo vuoto vale zero, nomi da nameOf', () {
    final draft = SplitDraft.everyone(['ua', 'um'])..mode = SplitMode.amounts;
    addTearDown(draft.dispose);
    person(draft, 'ua').amount.text = '10';

    final split = draft.toSplit(
      payerName: 'Anna',
      nameOf: (id) => id == 'ua' ? 'Anna' : 'Marco',
      currency: 'EUR',
    );
    expect(
      split,
      const ExpenseSplit(
        payerName: 'Anna',
        mode: SplitMode.amounts,
        members: [
          SplitMember(id: 'ua', name: 'Anna', amountMinor: 1000),
          SplitMember(id: 'um', name: 'Marco', amountMinor: 0),
        ],
      ),
    );
  });

  test('quote: per difetto, il centesimo che avanza a chi ha pagato', () {
    final draft = SplitDraft.everyone(['ud', 'um'])..mode = SplitMode.shares;
    addTearDown(draft.dispose);
    draft.setShares(person(draft, 'ud'), 2);
    draft.setShares(person(draft, 'um'), 0);
    expect(person(draft, 'um').shares, 1, reason: 'minimo 1');

    expect(draft.sharesPreview(baseAmountMinor: 10000, payerId: 'ua'), {
      'ud': 6666,
      'um': 3333,
      'ua': 1,
    });
    expect(draft.sharesPreview(baseAmountMinor: 10000, payerId: 'ud'), {
      'ud': 6667,
      'um': 3333,
    });
  });
}
