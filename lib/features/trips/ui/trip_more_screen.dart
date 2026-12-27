import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/features/members/data/member_providers.dart';
import 'package:tplanner/features/members/ui/shared_trip_status.dart';
import 'package:tplanner/features/members/ui/sharing_actions.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Scheda "Altro": documenti, proposte, condivisione e impostazioni del
/// viaggio. Le proposte arriveranno con i gruppi.
class TripMoreScreen extends ConsumerWidget {
  const TripMoreScreen({super.key, required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final trip = ref.watch(tripProvider(tripId)).value;
    final shared = trip?.sharedAt != null;
    // Tenuti pronti (account e sincronizzatore) per "Condividi viaggio".
    ref.watch(currentUserProvider);
    ref.watch(sharingServiceProvider);
    return ContentInsets(
      // Su iPad nella colonna da 840 ([side] ai lati).
      builder: (context, side) => ListView(
        padding: EdgeInsets.fromLTRB(side, 0, side, AppSpacing.fabClearance),
        children: [
          // Titolo grande della pagina principale "Altro".
          PageTitle(l10n.tabMore),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.block),
            child: ListBlock(
              children: [
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(l10n.moreDocuments),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/trips/$tripId/more/documents'),
                ),
                _comingSoonTile(
                  l10n,
                  Icons.how_to_vote_outlined,
                  l10n.moreProposals,
                ),
                if (shared)
                  ListTile(
                    leading: const Icon(Icons.group_outlined),
                    title: Text(l10n.membersTitle),
                    // Come va la sincronizzazione (sempre una riga, con
                    // l'errore anche il consiglio sotto).
                    subtitle: const SharedTripStatus(detailed: true),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/trips/$tripId/members'),
                  )
                else
                  ListTile(
                    leading: const Icon(Icons.group_add_outlined),
                    title: Text(l10n.shareTrip),
                    onTap: trip == null
                        ? null
                        : () => shareTrip(context, ref, trip),
                  ),
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: Text(l10n.moreTripSettings),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/trips/$tripId/more/settings'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _comingSoonTile(AppLocalizations l10n, IconData icon, String title) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(l10n.comingSoon),
      enabled: false,
    );
  }
}
