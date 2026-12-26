import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/core/widgets/round_back_button.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Pagina "Impostazioni del viaggio" (da Altro): modifica, archivia o
/// ripristina, elimina.
class TripSettingsScreen extends ConsumerWidget {
  const TripSettingsScreen({super.key, required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final archived = ref.watch(tripProvider(tripId)).value?.archivedAt != null;

    return Scaffold(
      appBar: AppBar(leading: const RoundBackButton()),
      body: ContentInsets(
        // Su iPad nella colonna da 840 ([side] ai lati).
        builder: (context, side) => ListView(
          padding: EdgeInsets.fromLTRB(side, 0, side, AppSpacing.fabClearance),
          children: [
            // Titolo grande della pagina (la barra ha solo l'indietro).
            PageTitle(l10n.moreTripSettings),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.block),
              child: ListBlock(
                children: [
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(l10n.tripSettingsEdit),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        context.push('/trips/$tripId/more/settings/edit'),
                  ),
                  ListTile(
                    leading: Icon(
                      archived
                          ? Icons.unarchive_outlined
                          : Icons.archive_outlined,
                    ),
                    title: Text(
                      archived
                          ? l10n.tripSettingsUnarchive
                          : l10n.tripSettingsArchive,
                    ),
                    // Il comportamento arriva nel passo 3.
                    onTap: () {},
                  ),
                  ListTile(
                    leading: Icon(Icons.delete_outline, color: scheme.error),
                    title: Text(
                      l10n.tripSettingsDelete,
                      style: TextStyle(color: scheme.error),
                    ),
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
