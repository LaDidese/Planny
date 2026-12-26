import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/features/checklist/ui/checklist_done_bar.dart'
    show checklistUndoDuration;
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/core/widgets/round_back_button.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';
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
                    onTap: () => archived
                        ? _unarchive(context, ref)
                        : _archive(context, ref),
                  ),
                  ListTile(
                    leading: Icon(Icons.delete_outline, color: scheme.error),
                    title: Text(
                      l10n.tripSettingsDelete,
                      style: TextStyle(color: scheme.error),
                    ),
                    onTap: () => _delete(context, ref),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Archivia, torna all'elenco e offre "Annulla".
  Future<void> _archive(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(tripRepositoryProvider);
    // Lo ScaffoldMessenger è dell'app intera: resta anche cambiando pagina.
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    await repo.setArchived(tripId, archived: true);
    router.go('/trips');
    // Come la barra con Annulla della checklist: 4 secondi, poi sparisce
    // (con un'azione resterebbe finché non la si tocca).
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.tripArchived),
          duration: checklistUndoDuration,
          persist: false,
          action: SnackBarAction(
            label: l10n.formCancel,
            onPressed: () => repo.setArchived(tripId, archived: false),
          ),
        ),
      );
  }

  /// Ripristina e resta nella pagina.
  Future<void> _unarchive(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(tripRepositoryProvider).setArchived(tripId, archived: false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.tripUnarchived)));
  }

  /// Chiede conferma (dicendo cosa sparisce), poi elimina viaggio e file.
  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final contents = await ref.read(tripRepositoryProvider).contents(tripId);
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => _DeleteTripDialog(contents: contents),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final remover = ref.read(tripRemoverProvider);
    // Prima si lascia il viaggio: le sue pagine non devono restare aperte
    // su un viaggio che non c'è più ("Viaggio non trovato").
    GoRouter.of(context).go('/trips');
    await remover.remove(tripId);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.tripDeleted)));
  }
}

/// Dialogo di conferma dell'eliminazione.
class _DeleteTripDialog extends StatelessWidget {
  const _DeleteTripDialog({required this.contents});

  final TripContents contents;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final parts = [
      if (contents.items > 0) l10n.tripOutsideItems(contents.items),
      if (contents.expenses > 0) l10n.tripOutsideExpenses(contents.expenses),
      if (contents.documents > 0) l10n.tripDocumentsCount(contents.documents),
    ];
    // Per il verbo: "si cancella" con una cosa sola, "si cancellano" con di più.
    final total = contents.items + contents.expenses + contents.documents;
    final list = switch (parts.length) {
      0 => '',
      1 => parts.single,
      _ =>
        '${parts.sublist(0, parts.length - 1).join(', ')} '
            '${l10n.listAnd} ${parts.last}',
    };
    return AlertDialog(
      title: Text(l10n.tripDeleteTitle),
      content: Text(
        [
          if (list.isNotEmpty)
            contents.receipts > 0
                ? l10n.tripDeleteContentsReceipts(total, list)
                : l10n.tripDeleteContents(total, list),
          l10n.tripDeleteWarning,
        ].join(' '),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.formCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.formDelete),
        ),
      ],
    );
  }
}
