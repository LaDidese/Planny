import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/core/widgets/round_back_button.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/members/data/member_providers.dart';
import 'package:tplanner/features/members/ui/sharing_actions.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/ui/trip_actions.dart';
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
    final trip = ref.watch(tripProvider(tripId)).value;
    final archived = trip?.archivedAt != null;
    // Nei viaggi condivisi elimina (per tutti) solo l'organizzatore; gli
    // altri escono.
    final roles = ref.watch(participantTripIdsProvider).value;
    final participant = roles?.contains(tripId) ?? false;
    // Finché non si sa il ruolo (viaggio o ruoli non ancora letti), la riga
    // "Elimina viaggio" c'è ma è spenta: un partecipante non deve
    // eliminare, e la pagina non salta quando arriva la risposta.
    final roleKnown = trip != null && (trip.sharedAt == null || roles != null);
    if (participant) {
      // Tenuti pronti (account e sincronizzatore) per "Esci dal viaggio".
      ref.watch(currentUserProvider);
      ref.watch(sharingServiceProvider);
    }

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
                  if (participant)
                    ListTile(
                      leading: Icon(Icons.logout, color: scheme.error),
                      title: Text(
                        l10n.leaveTrip,
                        style: TextStyle(color: scheme.error),
                      ),
                      onTap: trip == null
                          ? null
                          : () => _leave(context, ref, trip),
                    )
                  else
                    ListTile(
                      // Spenta: i colori "disattivato" del tema.
                      leading: Icon(
                        Icons.delete_outline,
                        color: roleKnown ? scheme.error : null,
                      ),
                      title: Text(
                        l10n.tripSettingsDelete,
                        style: roleKnown
                            ? TextStyle(color: scheme.error)
                            : null,
                      ),
                      enabled: roleKnown,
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
    showTripArchivedSnackBar(messenger, l10n, repo, tripId);
  }

  /// Ripristina e resta nella pagina.
  Future<void> _unarchive(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(tripRepositoryProvider).setArchived(tripId, archived: false);
    showTripSnackBar(messenger, l10n.tripUnarchived);
  }

  /// Chiede conferma, torna all'elenco ed esce dal viaggio. Se non si può
  /// (senza rete), il viaggio resta nell'elenco e il messaggio lo dice.
  Future<void> _leave(BuildContext context, WidgetRef ref, Trip trip) async {
    final l10n = AppLocalizations.of(context);
    if (!await confirmLeaveTrip(context, trip) || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // Come per eliminare: prima si lascia il viaggio.
    GoRouter.of(context).go('/trips');
    await leaveTrip(ref, messenger, l10n, trip);
  }

  /// Chiede conferma (dicendo cosa sparisce), poi elimina viaggio e file.
  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    if (!await confirmDeleteTrip(context, ref, tripId) || !context.mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final remover = ref.read(tripRemoverProvider);
    // Prima si lascia il viaggio: le sue pagine non devono restare aperte
    // su un viaggio che non c'è più ("Viaggio non trovato").
    GoRouter.of(context).go('/trips');
    await remover.remove(tripId);
    showTripSnackBar(messenger, l10n.tripDeleted);
  }
}
