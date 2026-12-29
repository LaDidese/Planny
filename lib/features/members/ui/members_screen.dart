import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/auth/auth_providers.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/database/app_database.dart';
import '../../../core/widgets/content_width.dart';
import '../../../core/widgets/list_block.dart';
import '../../../core/widgets/page_title.dart';
import '../../../core/widgets/round_back_button.dart';
import '../../../l10n/app_localizations.dart';
import '../../account/ui/account_screen.dart';
import '../../trips/data/trip_providers.dart';
import '../data/member_providers.dart';
import '../data/members_table.dart';
import '../data/sharing_service.dart';
import 'sharing_actions.dart';

/// Pagina "Membri" di un viaggio condiviso: il codice di invito (solo per
/// l'organizzatore) e l'elenco dei membri, letto dal database del telefono.
class MembersScreen extends ConsumerStatefulWidget {
  const MembersScreen({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  /// Il messaggio "Hai tolto … Nuovo codice" ancora aperto: riguarda questa
  /// pagina, quindi uscendo si chiude (il messaggio è dell'app intera).
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _removedMessage;

  void _onRemovedMessage(
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason> controller,
  ) {
    if (!mounted) {
      // La pagina è già stata chiusa mentre si toglieva il membro.
      _closeLater(controller);
      return;
    }
    _removedMessage = controller;
    controller.closed.then((_) {
      if (_removedMessage == controller) _removedMessage = null;
    });
  }

  ScaffoldMessengerState? _messenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  /// Chiude [controller] appena l'albero dei widget si può cambiare (non
  /// durante dispose), se il messaggio e l'app ci sono ancora.
  void _closeLater(
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason> controller,
  ) {
    final messenger = _messenger;
    scheduleMicrotask(() {
      if (messenger != null && messenger.mounted) controller.close();
    });
  }

  @override
  void dispose() {
    final open = _removedMessage;
    if (open != null) _closeLater(open);
    super.dispose();
  }

  String get tripId => widget.tripId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider).value;
    final members = ref.watch(membersProvider(tripId)).value ?? const [];
    final busy = ref.watch(sharingBusyProvider).contains(tripId);
    // Lo tiene pronto (con il sincronizzatore) per i pulsanti.
    ref.watch(sharingServiceProvider);
    final isOrganizer = members.any(
      (m) => m.uid == user?.uid && m.role == MemberRole.organizer,
    );
    // "Esci dal viaggio" per chi non è l'organizzatore (come in Impostazioni
    // del viaggio): finché non si sa il ruolo la riga c'è ma è spenta.
    final trip = ref.watch(tripProvider(tripId)).value;
    final roles = ref.watch(participantTripIdsProvider).value;
    final participant = roles?.contains(tripId) ?? false;
    final showLeave = participant || roles == null;

    return Scaffold(
      appBar: AppBar(leading: const RoundBackButton()),
      body: ContentInsets(
        // Su iPad nella colonna da 840 ([side] ai lati).
        builder: (context, side) => ListView(
          padding: EdgeInsets.fromLTRB(side, 0, side, AppSpacing.fabClearance),
          children: [
            PageTitle(l10n.membersTitle),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.block),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Posto sempre riservato alla barra di avanzamento: quando
                  // compare e sparisce, il resto non si muove.
                  SizedBox(
                    height: 4,
                    child: busy ? const LinearProgressIndicator() : null,
                  ),
                  const SizedBox(height: 8),
                  if (user != null && isOrganizer) ...[
                    _InviteCard(tripId: tripId, user: user, busy: busy),
                    const SizedBox(height: AppSpacing.cardGap),
                  ],
                  if (members.isNotEmpty)
                    ListBlock(
                      children: [
                        for (final member in members)
                          _MemberTile(
                            member: member,
                            removable:
                                isOrganizer &&
                                member.role != MemberRole.organizer,
                            busy: busy,
                            onRemovedMessage: _onRemovedMessage,
                          ),
                      ],
                    ),
                  // In fondo: se sparisce (era l'organizzatore) niente si
                  // sposta.
                  if (showLeave) ...[
                    const SizedBox(height: AppSpacing.cardGap),
                    ListBlock(
                      children: [
                        LeaveTripTile(
                          trip: trip,
                          enabled: participant && !busy,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Il codice grande con scadenza, "Copia" e "Nuovo codice".
class _InviteCard extends ConsumerWidget {
  const _InviteCard({
    required this.tripId,
    required this.user,
    required this.busy,
  });

  final String tripId;
  final AppUser user;
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Il codice attivo dal cloud (un altro telefono può averlo cambiato).
    ref.watch(inviteRefreshProvider(tripId));
    final invite = ref.watch(inviteProvider(tripId)).value;
    final expired = invite != null && !invite.expiresAt.isAfter(DateTime.now());
    final active = expired ? null : invite;
    final onCard = colors.onSecondaryContainer;
    final body = theme.textTheme.bodyMedium?.copyWith(color: onCard);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.secondaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppShapes.extraLarge),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppShapes.inset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.inviteCodeTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(color: onCard),
            ),
            const SizedBox(height: 8),
            if (active != null) ...[
              // Sempre su una riga: se non ci sta si rimpicciolisce.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  active.code,
                  key: const Key('inviteCode'),
                  // VoiceOver lo legge lettera per lettera.
                  semanticsLabel: active.code.split('').join(' '),
                  style: theme.textTheme.displaySmall?.copyWith(
                    color: onCard,
                    letterSpacing: 4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.inviteValidUntil(
                  DateFormat.MMMd(Localizations.localeOf(context).toString())
                      .format(active.expiresAt.toLocal()),
                ),
                textAlign: TextAlign.center,
                style: body,
              ),
            ] else
              Text(
                expired ? l10n.inviteExpired : l10n.inviteNone,
                textAlign: TextAlign.center,
                style: body,
              ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (active != null)
                  FilledButton.icon(
                    onPressed: () => _copy(context, active),
                    icon: const Icon(Icons.copy_outlined),
                    label: Text(l10n.inviteCopy),
                  ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: onCard),
                  onPressed: busy ? null : () => _newCode(context, ref),
                  child: Text(l10n.inviteNew),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _copy(BuildContext context, Invite invite) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: invite.code));
    showSharingMessage(messenger, l10n.inviteCopied);
  }

  Future<void> _newCode(BuildContext context, WidgetRef ref) => newInviteCode(
    ref,
    ScaffoldMessenger.of(context),
    AppLocalizations.of(context),
    tripId,
  )();
}

/// "Nuovo codice": crea un codice e cancella quello di prima (dalla scheda
/// del codice o dal messaggio dopo "Togli"). Prende subito da [ref] quello
/// che serve: l'azione resta valida anche quando il widget non c'è più (la
/// riga del membro tolto).
Future<void> Function() newInviteCode(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  String tripId,
) {
  final service = ref.read(sharingServiceProvider);
  final busy = ref.read(sharingBusyProvider.notifier);
  final auth = ref.read(authServiceProvider);
  return () async {
    final user = auth.currentUser;
    if (user == null) {
      showSharingMessage(messenger, l10n.shareNeedsAccount);
      return;
    }
    await runSharing(
      busy,
      messenger,
      l10n,
      tripId,
      () => service.newInvite(tripId, user),
    );
  };
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile({
    required this.member,
    required this.removable,
    required this.busy,
    required this.onRemovedMessage,
  });

  final Member member;
  final bool removable;
  final bool busy;
  final void Function(
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason> controller,
  )
  onRemovedMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      minTileHeight: 64,
      leading: AccountInitial(name: member.displayName),
      title: Text(member.displayName),
      subtitle: member.role == MemberRole.organizer
          ? Text(l10n.memberOrganizer)
          : null,
      trailing: removable
          ? IconButton(
              icon: const Icon(Icons.person_remove_outlined),
              tooltip: l10n.memberRemoveTooltip(member.displayName),
              onPressed: busy ? null : () => _remove(context, ref),
            )
          : null,
    );
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(sharingServiceProvider);
    final busy = ref.read(sharingBusyProvider.notifier);
    // C'è già: la pagina Membri lo tiene d'occhio.
    final trip = ref.read(tripProvider(member.tripId)).value;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        // Con il testo grande il contenuto scorre.
        scrollable: true,
        title: Text(l10n.memberRemoveTitle(member.displayName)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.memberRemoveBody),
            if (trip != null)
              OpenBalanceNotice(
                trip: trip,
                uid: member.uid,
                name: member.displayName,
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.formCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.memberRemove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final newCode = newInviteCode(ref, messenger, l10n, member.tripId);
    final removed = await runSharing(
      busy,
      messenger,
      l10n,
      member.tripId,
      () => service.removeMember(member.tripId, member.uid),
    );
    if (!removed) return;
    // Il codice di prima vale ancora: chi è stato tolto potrebbe rientrare.
    // Il messaggio resta finché non si sceglie (o si chiude).
    messenger.hideCurrentSnackBar();
    onRemovedMessage(
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.memberRemovedNewCode(member.displayName)),
          showCloseIcon: true,
          action: SnackBarAction(label: l10n.inviteNew, onPressed: newCode),
        ),
      ),
    );
  }
}
