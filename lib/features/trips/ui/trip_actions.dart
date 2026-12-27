import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/features/checklist/ui/checklist_done_bar.dart'
    show checklistUndoDuration;
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';
import 'package:tplanner/l10n/app_localizations.dart';

// Azioni su un viaggio usate sia da Impostazioni del viaggio sia
// dall'elenco "I miei viaggi" (scorrimento della riga).

/// "Viaggio archiviato" con Annulla. Come la barra con Annulla della
/// checklist: 4 secondi, poi sparisce (con un'azione resterebbe finché non
/// la si tocca), e sostituisce il messaggio di prima.
void showTripArchivedSnackBar(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  TripRepository repo,
  String tripId,
) {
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

/// Un messaggio semplice, al posto di quello di prima.
void showTripSnackBar(ScaffoldMessengerState messenger, String text) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Dialogo "Eliminare il viaggio?" con cosa sparisce: vero se confermato.
Future<bool> confirmDeleteTrip(
  BuildContext context,
  WidgetRef ref,
  String tripId,
) async {
  final repo = ref.read(tripRepositoryProvider);
  final contents = await repo.contents(tripId);
  final shared = (await repo.watchTrip(tripId).first)?.sharedAt != null;
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => DeleteTripDialog(contents: contents, shared: shared),
  );
  return ok ?? false;
}

/// Dialogo di conferma dell'eliminazione.
class DeleteTripDialog extends StatelessWidget {
  const DeleteTripDialog({
    super.key,
    required this.contents,
    this.shared = false,
  });

  final TripContents contents;

  /// Viaggio condiviso (lo elimina l'organizzatore): sparisce per tutti.
  final bool shared;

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
          if (shared) l10n.tripDeleteShared,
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
