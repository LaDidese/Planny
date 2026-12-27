import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/sync/sync_engine.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../l10n/app_localizations.dart';

/// Il segno discreto di un viaggio condiviso (nell'elenco e in Altro):
/// l'icona "persone" e come va la sincronizzazione, su una riga.
///
/// La riga c'è sempre per un viaggio condiviso e cambia solo il testo
/// ("Condiviso", "In attesa di rete", "In pausa: accedi per
/// sincronizzare", "Alcune modifiche non sono state inviate"): niente
/// salti nel contenuto. Legge solo lo stato locale del sincronizzatore,
/// non aspetta la rete.
class SharedTripStatus extends ConsumerWidget {
  const SharedTripStatus({super.key, this.color, this.detailed = false});

  /// Colore del testo e dell'icona; di base `onSurfaceVariant` (in errore
  /// `error`).
  final Color? color;

  /// Con un errore aggiunge sotto "Controlla data e ora del telefono".
  final bool detailed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final state = ref.watch(syncStatusProvider).value?.state;
    final error = state == SyncState.error;
    final label = switch (state) {
      SyncState.offline => l10n.syncWaitingNetwork,
      SyncState.paused => l10n.syncPaused,
      SyncState.error => l10n.syncError,
      _ => l10n.syncShared,
    };
    final foreground =
        color ?? (error ? colors.error : colors.onSurfaceVariant);
    final style = theme.textTheme.bodyMedium?.copyWith(color: foreground);
    final line = Row(
      key: const ValueKey('shared-trip-status'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.group_outlined, size: 18, color: foreground),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: style)),
      ],
    );
    if (!detailed || !error) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        line,
        Text(
          l10n.syncErrorHint,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
