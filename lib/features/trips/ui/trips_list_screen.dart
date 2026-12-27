import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/utils/clock.dart';
import 'package:tplanner/core/utils/dates.dart';
import 'package:tplanner/core/widgets/icon_square.dart';
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/app/container_transform.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/core/widgets/swipeable.dart';
import 'package:tplanner/core/widgets/pill_label.dart';
import 'package:tplanner/features/account/ui/account_button.dart';
import 'package:tplanner/core/sync/removed_trip_notices.dart';
import 'package:tplanner/features/members/data/member_providers.dart';
import 'package:tplanner/features/members/ui/join_trip_sheet.dart';
import 'package:tplanner/features/members/ui/shared_trip_status.dart';
import 'package:tplanner/features/members/ui/sharing_actions.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_timing.dart';
import 'package:tplanner/features/trips/ui/trip_actions.dart';
import 'package:tplanner/features/trips/ui/trip_dates_text.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Schermata iniziale: "I miei viaggi".
///
/// Il primo viaggio in corso o in arrivo è una card grande "in evidenza"
/// (`primary`); gli altri stanno in blocchi di lista, divisi tra "In arrivo"
/// e "Passati"; in fondo gli "Archiviati", chiusi. Ogni viaggio si fa
/// scorrere: verso destra si archivia, verso sinistra si elimina.
class TripsListScreen extends ConsumerStatefulWidget {
  const TripsListScreen({super.key});

  @override
  ConsumerState<TripsListScreen> createState() => _TripsListScreenState();
}

class _TripsListScreenState extends ConsumerState<TripsListScreen> {
  /// Righe appena fatte scorrere via, nascoste finché il database non
  /// aggiorna l'elenco (una riga scorsa via non può tornare sullo schermo
  /// così com'era). La chiave è "id:archiviato", come in [_swipeKey]: un
  /// viaggio archiviato ricompare subito negli Archiviati.
  final _hidden = <String>{};

  static String _swipeKey(Trip t) => '${t.id}:${t.archivedAt != null}';

  /// Avvisi già messi in coda (finché il database non li cancella).
  final _shownNotices = <String>{};

  @override
  void initState() {
    super.initState();
    // "Non fai più parte di «…»": una volta per viaggio, appena si apre
    // l'elenco (o appena succede, se è già aperto).
    ref.listenManual(
      removedTripNoticesProvider,
      (_, next) => _showNotices(next.value ?? const []),
      fireImmediately: true,
    );
  }

  void _showNotices(List<RemovedTripNotice> notices) {
    if (notices.isEmpty || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final db = ref.read(appDatabaseProvider);
    for (final notice in notices) {
      if (!_shownNotices.add(notice.tripId)) continue;
      // In coda: con più viaggi tolti i messaggi arrivano uno dopo l'altro.
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.removedFromTrip(notice.title))),
      );
      clearRemovedTripNotice(db, notice.tripId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // ref.watch: legge il provider e ricostruisce la schermata quando cambia.
    final trips = ref.watch(tripsListProvider);
    // null finché non si sa (prima lettura): nei viaggi condivisi niente
    // scorrimento distruttivo finché non si sa se si elimina o si esce.
    final participant = ref.watch(participantTripIdsProvider).value;
    final now = ref.watch(clockProvider)();

    return Scaffold(
      // AsyncValue ha tre stati: dati pronti, caricamento, errore.
      // Su iPad il contenuto sta in una colonna da 840 ([side] ai lati);
      // l'elenco resta largo quanto lo schermo, così si scorre ovunque.
      body: ContentInsets(
        builder: (context, side) => CustomScrollView(
          slivers: [
            // Titolo grande sotto la barra di stato: scorre con il contenuto.
            SliverSafeArea(
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(side, 8, side, 0),
                  // A destra del titolo "Entra con un codice" e l'account.
                  child: Row(
                    children: [
                      Expanded(child: PageTitle(l10n.tripsTitle)),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: IconButton(
                          tooltip: l10n.joinTitle,
                          onPressed: () => joinTrip(context, ref),
                          icon: const Icon(Icons.group_add_outlined),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(right: 8, bottom: 8),
                        child: AccountButton(),
                      ),
                    ],
                  ),
                ),
              ),
              bottom: false,
            ),
            ...trips.when(
              data: (list) => list.isEmpty
                  ? [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyTrips(
                          message: l10n.tripsEmpty,
                          // Chi è stato invitato parte da qui.
                          action: TextButton.icon(
                            onPressed: () => joinTrip(context, ref),
                            icon: const Icon(Icons.group_add_outlined),
                            label: Text(l10n.joinTitle),
                          ),
                        ),
                      ),
                    ]
                  : _tripSlivers(context, list, now, side, participant),
              loading: () => const [
                SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (error, _) => [
                SliverFillRemaining(
                  child: Center(
                    child: Text(l10n.tripsLoadError(error.toString())),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      // Su iPad dentro la colonna da 840, in basso a destra.
      floatingActionButtonLocation: AppLayout.fabLocation,
      floatingActionButton: Builder(
        // Il contesto del pulsante: da qui nasce il modulo.
        builder: (fabContext) => FloatingActionButton.extended(
          onPressed: () {
            setFabOrigin(fabContext, '/trips/new');
            context.go('/trips/new');
          },
          icon: const Icon(Icons.add),
          label: Text(l10n.tripsNew),
        ),
      ),
    );
  }

  List<Widget> _tripSlivers(
    BuildContext context,
    List<Trip> all,
    DateTime now,
    double side,
    Set<String>? participant,
  ) {
    final l10n = AppLocalizations.of(context);
    // Quando l'elenco nuovo non ha più una riga nascosta, la si dimentica.
    _hidden.retainAll({for (final t in all) _swipeKey(t)});
    final list = [
      for (final t in all)
        if (!_hidden.contains(_swipeKey(t))) t,
    ];
    // Gli archiviati non sono né in evidenza né fra In arrivo e Passati.
    final split = splitTrips([
      for (final t in list)
        if (t.archivedAt == null) t,
    ], now);
    final archived = [
      for (final t in list)
        if (t.archivedAt != null) t,
    ]..sort((a, b) => b.endDate.compareTo(a.endDate));
    final others = split.upcoming.skip(1).toList();
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.block + side,
          0,
          AppSpacing.block + side,
          AppSpacing.fabClearance,
        ),
        sliver: SliverList(
          delegate: SliverChildListDelegate([
            if (split.upcoming.isNotEmpty) ...[
              SectionHeader.inBlock(l10n.tripsUpcoming),
              _swipeable(
                split.upcoming.first,
                participant: participant,
                radius: AppShapes.extraLarge,
                child: _FeaturedTripCard(
                  trip: split.upcoming.first,
                  timing: tripTiming(split.upcoming.first, now),
                ),
              ),
              if (others.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.cardGap),
                ListBlock(
                  children: [
                    for (final t in others)
                      _swipeable(
                        t,
                        participant: participant,
                        child: _TripRow(trip: t),
                      ),
                  ],
                ),
              ],
            ],
            if (split.past.isNotEmpty) ...[
              SectionHeader.inBlock(l10n.tripsPast),
              ListBlock(
                children: [
                  for (final t in split.past)
                    _swipeable(
                      t,
                      participant: participant,
                      child: _TripRow(trip: t, past: true),
                    ),
                ],
              ),
            ],
            if (archived.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.cardGap),
              _ArchivedTrips(
                rows: [
                  for (final t in archived)
                    _swipeable(
                      t,
                      participant: participant,
                      child: _TripRow(trip: t, past: true),
                    ),
                ],
              ),
            ],
          ]),
        ),
      ),
    ];
  }

  /// [child] che si fa scorrere come le chat di WhatsApp: verso destra
  /// archivia (o ripristina, se è archiviato), verso sinistra elimina dopo
  /// la conferma. Le stesse azioni ci sono per VoiceOver.
  ///
  /// Nei viaggi condivisi in cui si è partecipanti, verso sinistra si esce
  /// dal viaggio (eliminarlo per tutti spetta all'organizzatore).
  Widget _swipeable(
    Trip trip, {
    required Widget child,
    required Set<String>? participant,
    double? radius,
  }) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final archived = trip.archivedAt != null;
    final leave = participant?.contains(trip.id) ?? false;
    // Ruolo non ancora letto: un partecipante non deve poter eliminare.
    final roleUnknown = trip.sharedAt != null && participant == null;
    final swipe = Swipeable(
      key: ValueKey(_swipeKey(trip)),
      // Destra: archivia o ripristina (secondary). Sinistra: elimina (error).
      start: SwipeAction(
        color: colors.secondary,
        iconColor: colors.onSecondary,
        icon: archived ? Icons.unarchive_outlined : Icons.archive_outlined,
      ),
      end: roleUnknown
          ? null
          : SwipeAction(
              color: colors.error,
              iconColor: colors.onError,
              icon: leave ? Icons.logout : Icons.delete_outline,
            ),
      // Fuori da un blocco (la card in evidenza): i suoi angoli.
      borderRadius: radius == null
          ? BorderRadius.zero
          : BorderRadius.circular(radius),
      confirmDismiss: (direction) async =>
          direction == DismissDirection.startToEnd ||
          await (leave
              ? confirmLeaveTrip(context, trip)
              : confirmDeleteTrip(context, ref, trip.id)),
      onDismissed: (direction) => direction == DismissDirection.startToEnd
          ? _toggleArchived(trip)
          : leave
          ? _leave(trip)
          : _delete(trip),
      // Dentro il Dismissible lo spazio è "lasco": senza questo la card si
      // stringerebbe al suo contenuto invece di prendere tutta la colonna.
      child: SizedBox(width: double.infinity, child: child),
    );
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(
          label: archived
              ? l10n.tripSettingsUnarchive
              : l10n.tripSettingsArchive,
        ): () =>
            _toggleArchived(trip),
        if (leave)
          CustomSemanticsAction(label: l10n.leaveTrip): () async {
            if (await confirmLeaveTrip(context, trip)) _leave(trip);
          }
        else if (!roleUnknown)
          CustomSemanticsAction(label: l10n.tripSettingsDelete): () async {
            if (await confirmDeleteTrip(context, ref, trip.id)) _delete(trip);
          },
      },
      child: swipe,
    );
  }

  /// Archivia (con Annulla) o ripristina.
  Future<void> _toggleArchived(Trip trip) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(tripRepositoryProvider);
    final archive = trip.archivedAt == null;
    setState(() => _hidden.add(_swipeKey(trip)));
    await repo.setArchived(trip.id, archived: archive);
    if (archive) {
      showTripArchivedSnackBar(messenger, l10n, repo, trip.id);
    } else {
      showTripSnackBar(messenger, l10n.tripUnarchived);
    }
  }

  /// Esce dal viaggio (la conferma è già stata data). Se non si può (senza
  /// rete) la riga torna al suo posto e il messaggio dice perché.
  Future<void> _leave(Trip trip) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final key = _swipeKey(trip);
    setState(() => _hidden.add(key));
    final left = await leaveTrip(ref, messenger, l10n, trip);
    if (!left && mounted) setState(() => _hidden.remove(key));
  }

  /// Elimina viaggio e file (la conferma è già stata data).
  Future<void> _delete(Trip trip) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final remover = ref.read(tripRemoverProvider);
    setState(() => _hidden.add(_swipeKey(trip)));
    await remover.remove(trip.id);
    showTripSnackBar(messenger, l10n.tripDeleted);
  }
}

/// Apre il viaggio: la sua pagina nasce dal riquadro di [context] (la
/// card o la riga), con i suoi angoli e il suo colore.
void _openTrip(
  BuildContext context,
  Trip trip, {
  required BorderRadius radius,
  required Color color,
}) {
  TransitionOrigins.set(
    tripOriginKey(trip.id),
    originOf(context, radius: radius, color: color),
  );
  context.go('/trips/${trip.id}/today');
}

/// La card grande del prossimo viaggio (o di quello in corso).
class _FeaturedTripCard extends StatelessWidget {
  const _FeaturedTripCard({required this.trip, required this.timing});

  final Trip trip;
  final TripTiming timing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = switch (timing.phase) {
      TripPhase.ongoing => l10n.tripStatusOngoing(timing.dayNumber),
      _ when timing.daysUntilStart == 1 => l10n.tripStatusTomorrow,
      _ => l10n.tripStatusInDays(timing.daysUntilStart),
    };
    final details = [
      formatTripDates(context, trip.startDate, trip.endDate),
      l10n.tripLengthDays(tripLengthInDays(trip.startDate, trip.endDate)),
    ].join(' · ');

    return Material(
      key: const ValueKey('featured-trip-card'),
      color: colors.primary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppShapes.extraLarge)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openTrip(
          context,
          trip,
          radius: const BorderRadius.all(Radius.circular(AppShapes.extraLarge)),
          color: colors.primary,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PillLabel(
                status,
                background: colors.primaryContainer,
                foreground: colors.onPrimaryContainer,
              ),
              // Chip → nome: 12; tra le righe di testo: 6.
              const SizedBox(height: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    trip.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: colors.onPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (trip.destination.isNotEmpty)
                    Text(
                      trip.destination,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colors.onPrimary,
                      ),
                    ),
                  Text(
                    details,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onPrimary,
                    ),
                  ),
                  // Condiviso: icona "persone" e stato dell'invio.
                  if (trip.sharedAt != null)
                    SharedTripStatus(color: colors.onPrimary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sezione "Archiviati (N)" in fondo all'elenco: chiusa all'inizio, si
/// apre con un tocco e mostra le righe come i "Passati".
class _ArchivedTrips extends StatefulWidget {
  const _ArchivedTrips({required this.rows});

  /// Una riga per viaggio archiviato.
  final List<Widget> rows;

  @override
  State<_ArchivedTrips> createState() => _ArchivedTripsState();
}

class _ArchivedTripsState extends State<_ArchivedTrips> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return ListBlock(
      children: [
        ListTile(
          leading: Icon(Icons.archive_outlined, color: colors.onSurfaceVariant),
          title: Text(l10n.tripsArchived(widget.rows.length)),
          trailing: Icon(
            _open ? Icons.expand_less : Icons.expand_more,
            color: colors.onSurfaceVariant,
          ),
          onTap: () => setState(() => _open = !_open),
        ),
        if (_open) ...widget.rows,
      ],
    );
  }
}

/// Riga di un viaggio dentro un blocco di lista.
class _TripRow extends StatelessWidget {
  const _TripRow({required this.trip, this.past = false});

  final Trip trip;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Forma e colore del riquadro della riga nel suo blocco.
    final block = ListBlockItemScope.maybeOf(context);
    final subtitle = [
      if (trip.destination.isNotEmpty) trip.destination,
      formatTripDates(context, trip.startDate, trip.endDate),
    ].join(' · ');

    return ListTile(
      minTileHeight: 72,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: IconSquare(
        Icons.luggage_outlined,
        key: const ValueKey('trip-icon-square'),
        background: past
            ? colors.surfaceContainerHighest
            : colors.tertiaryContainer,
        foreground: past ? colors.onSurfaceVariant : colors.onTertiaryContainer,
      ),
      title: Text(trip.title),
      subtitle: trip.sharedAt == null
          ? Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                // Condiviso: icona "persone" e stato dell'invio.
                const SharedTripStatus(),
              ],
            ),
      trailing: Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      onTap: () {
        _openTrip(
          context,
          trip,
          radius: block?.borderRadius ?? BorderRadius.zero,
          color: block?.color ?? ListBlock.colorOf(context),
        );
      },
    );
  }
}

class _EmptyTrips extends StatelessWidget {
  const _EmptyTrips({required this.message, required this.action});

  final String message;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.travel_explore,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            action,
          ],
        ),
      ),
    );
  }
}
