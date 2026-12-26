import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/features/checklist/ui/checklist_drag.dart';

import '../../helpers/themed_app.dart';

ChecklistItem _item(String id) => ChecklistItem(
  id: id,
  createdAt: DateTime.utc(2027),
  updatedAt: DateTime.utc(2027),
  tripId: 't',
  categoryId: 'c',
  title: id,
  done: false,
  position: 0,
);

void main() {
  testWidgets('la voce trascinata ha gli angoli della sua riga', (
    tester,
  ) async {
    await tester.pumpWidget(
      themedApp(
        Padding(
          padding: const EdgeInsets.all(AppSpacing.block),
          child: ListBlock(
            children: [
              for (final id in ['a', 'b', 'c'])
                ChecklistDraggableItem(
                  item: _item(id),
                  child: ListTile(title: Text('Voce $id')),
                ),
            ],
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Voce b')),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();

    // La copia che segue il dito: il Material sollevato.
    final lifted = tester
        .widgetList<Material>(find.byType(Material))
        .where((m) => m.elevation > 0)
        .single;
    expect(lifted.borderRadius, ListBlock.borderRadiusFor(1, 3));

    await gesture.up();
    await tester.pumpAndSettle();
  });

  test('i fogli dal basso ritagliano il contenuto con i loro angoli', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(theme.bottomSheetTheme.clipBehavior, Clip.antiAlias);
    }
  });
}
