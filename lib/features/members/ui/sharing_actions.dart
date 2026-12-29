import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/database/app_database.dart';
import '../../../core/sync/remote_store.dart';
import '../../../l10n/app_localizations.dart';
import '../../account/ui/account_screen.dart';
import '../../../core/money/money.dart';
import '../../expenses/data/balances.dart';
import '../../expenses/data/expense_providers.dart';
import '../data/member_providers.dart';
import '../data/sharing_service.dart';

/// Messaggio in basso (al posto di quello che c'è).
void showSharingMessage(ScaffoldMessengerState messenger, String text) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Esegue un'operazione di condivisione e, se fallisce, lo dice in basso.
/// Continua anche se la pagina che l'ha avviata viene chiusa. Vero se è
/// riuscita.
Future<bool> runSharing(
  SharingBusy busy,
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  String tripId,
  Future<void> Function() action,
) async {
  try {
    await busy.run(tripId, action);
    return true;
  } on RemoteUnavailable {
    showSharingMessage(messenger, l10n.accountErrorNetwork);
  } on NeedsAccount {
    showSharingMessage(messenger, l10n.shareNeedsAccount);
  } catch (error) {
    debugPrint('Condivisione: $error');
    showSharingMessage(messenger, l10n.accountErrorUnknown);
  }
  return false;
}

/// "Condividi viaggio": account (se manca si va ad Account), nome (se
/// manca si chiede), conferma, poi la pagina Membri mentre si invia.
Future<void> shareTrip(BuildContext context, WidgetRef ref, Trip trip) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final auth = ref.read(authServiceProvider);
  final service = ref.read(sharingServiceProvider);
  final busy = ref.read(sharingBusyProvider.notifier);

  var user = auth.currentUser;
  if (user == null) {
    showSharingMessage(messenger, l10n.shareNeedsAccount);
    router.push('/account');
    return;
  }

  if (user.displayName.trim().isEmpty) {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const YourNameDialog(),
    );
    if (name == null || !context.mounted) return;
    try {
      await auth.updateName(name);
    } on AuthException catch (e) {
      showSharingMessage(messenger, authErrorText(l10n, e.error));
      return;
    }
    user = AppUser(uid: user.uid, email: user.email, displayName: name.trim());
  }
  if (!context.mounted) return;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      // Con il testo grande il contenuto scorre.
      scrollable: true,
      title: Text(l10n.shareConfirmTitle(trip.title)),
      content: Text(l10n.shareConfirmBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.formCancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.shareConfirm),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  final account = user;
  final sharing = runSharing(
    busy,
    messenger,
    l10n,
    trip.id,
    () => service.share(trip.id, account),
  );
  router.push('/trips/${trip.id}/members');
  await sharing;
}

/// "Come ti chiami?": restituisce il nome scritto, o null.
class YourNameDialog extends StatefulWidget {
  const YourNameDialog({super.key});

  @override
  State<YourNameDialog> createState() => _YourNameDialogState();
}

class _YourNameDialogState extends State<YourNameDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      // Con il testo grande il contenuto scorre.
      scrollable: true,
      title: Text(l10n.shareNameTitle),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 50,
        textCapitalization: TextCapitalization.words,
        autofillHints: const [AutofillHints.name],
        decoration: InputDecoration(
          labelText: l10n.accountName,
          helperText: l10n.accountNameHelper,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.formCancel),
        ),
        ListenableBuilder(
          listenable: _name,
          builder: (context, _) => TextButton(
            onPressed: _name.text.trim().isEmpty
                ? null
                : () => Navigator.of(context).pop(_name.text.trim()),
            child: Text(l10n.formSave),
          ),
        ),
      ],
    );
  }
}

/// La riga in più delle conferme di "Esci dal viaggio" e "Togli": il saldo
/// ancora aperto di [uid] nelle spese di [trip], a parole. A saldo zero
/// non occupa posto. Avvisa soltanto: si può uscire o togliere lo stesso.
class OpenBalanceNotice extends ConsumerWidget {
  const OpenBalanceNotice({
    super.key,
    required this.trip,
    required this.uid,
    this.name,
  });

  final Trip trip;

  /// Di chi è il saldo.
  final String? uid;

  /// Il nome di un altro membro; null se il saldo è il proprio.
  final String? name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final expenses = ref.watch(expensesProvider(trip.id)).value ?? const [];
    final balance = balancesOf(expenses)[uid] ?? 0;
    if (balance == 0) return const SizedBox.shrink();
    final amount = formatMoney(balance.abs(), trip.baseCurrency);
    final name = this.name;
    final owes = balance < 0;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        name == null
            ? (owes
                  ? l10n.leaveOwesGroup(amount)
                  : l10n.leaveGroupOwesYou(amount))
            : (owes
                  ? l10n.memberOwesGroup(name, amount)
                  : l10n.groupOwesMember(name, amount)),
      ),
    );
  }
}

/// Dialogo "Uscire da «…»?": vero se confermato.
Future<bool> confirmLeaveTrip(BuildContext context, Trip trip) async {
  final l10n = AppLocalizations.of(context);
  final scheme = Theme.of(context).colorScheme;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      // Con il testo grande il contenuto scorre.
      scrollable: true,
      title: Text(l10n.leaveTripTitle(trip.title)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.leaveTripBody),
          OpenBalanceNotice(trip: trip, uid: trip.accountUid),
        ],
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
          child: Text(l10n.leaveTripConfirm),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Esce dal viaggio (la conferma è già stata data) e lo dice in basso.
/// Serve la rete e l'account del viaggio: senza, il viaggio resta com'è e
/// il messaggio dice perché. Vero se si è usciti.
Future<bool> leaveTrip(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  Trip trip,
) async {
  final user = ref.read(authServiceProvider).currentUser;
  if (user == null) {
    showSharingMessage(messenger, l10n.leaveTripNeedsAccount);
    return false;
  }
  try {
    await ref.read(sharingServiceProvider).leave(trip.id, user);
  } on RemoteUnavailable {
    showSharingMessage(messenger, l10n.leaveTripNeedsNetwork);
    return false;
  } on NeedsAccount {
    showSharingMessage(messenger, l10n.leaveTripNeedsAccount);
    return false;
  } catch (error) {
    debugPrint('Uscita dal viaggio: $error');
    showSharingMessage(messenger, l10n.accountErrorUnknown);
    return false;
  }
  showSharingMessage(messenger, l10n.leaveTripDone);
  return true;
}

/// "Esci dal viaggio": conferma, torna all'elenco (le pagine del viaggio non
/// restano aperte su un viaggio che non c'è più) ed esce. Se non si può
/// (senza rete), il viaggio resta nell'elenco e il messaggio lo dice.
Future<void> confirmAndLeaveTrip(
  BuildContext context,
  WidgetRef ref,
  Trip trip,
) async {
  final l10n = AppLocalizations.of(context);
  if (!await confirmLeaveTrip(context, trip) || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  GoRouter.of(context).go('/trips');
  await leaveTrip(ref, messenger, l10n, trip);
}

/// La riga rossa "Esci dal viaggio" (Impostazioni del viaggio e Membri).
/// Spenta (colori "disattivato" del tema) finché [enabled] è falso, per
/// esempio quando non si sa ancora il ruolo.
class LeaveTripTile extends ConsumerWidget {
  const LeaveTripTile({super.key, required this.trip, this.enabled = true});

  final Trip? trip;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final trip = this.trip;
    final on = enabled && trip != null;
    return ListTile(
      leading: Icon(Icons.logout, color: on ? scheme.error : null),
      title: Text(
        l10n.leaveTrip,
        style: on ? TextStyle(color: scheme.error) : null,
      ),
      enabled: on,
      onTap: on ? () => confirmAndLeaveTrip(context, ref, trip) : null,
    );
  }
}
