import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/database/app_database.dart';
import '../../../l10n/app_localizations.dart';

/// Foglio dal basso "Pagato da": i membri attivi ([active]), con il segno su
/// quello scelto ([selected]). Restituisce l'id scelto, o null se si chiude.
/// [title] cambia il titolo (nel rimborso: "Chi dà", "Chi riceve").
///
/// Gli ex membri non ci sono: un ex pagatore resta nella spesa finché non se
/// ne sceglie un altro, ma non si rimette.
Future<String?> showPayerSheet(
  BuildContext context, {
  required List<Member> active,
  required String? selected,
  required String? myId,
  String? title,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      final theme = Theme.of(context);
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppShapes.inset,
              0,
              AppShapes.inset,
              8,
            ),
            child: Text(
              title ?? l10n.expensePayer,
              style: theme.textTheme.titleLarge,
            ),
          ),
          for (final member in active)
            ListTile(
              minTileHeight: 56,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppShapes.inset,
              ),
              title: Text(
                member.id == myId
                    ? l10n.expensePayerYou(member.displayName)
                    : member.displayName,
              ),
              selected: member.id == selected,
              trailing: member.id == selected ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(context).pop(member.id),
            ),
        ],
      );
    },
  );
}
