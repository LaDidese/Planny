import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/auth/auth_providers.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/sync/remote_store.dart';
import '../../../l10n/app_localizations.dart';
import '../../account/ui/account_screen.dart';
import '../data/invite_code.dart';
import '../data/join_service.dart';
import '../data/member_providers.dart';
import 'sharing_actions.dart';

/// "Entra con un codice": account (se manca si va ad Account), poi il foglio
/// in basso con il codice; a ingresso fatto il viaggio si apre su Oggi.
Future<void> joinTrip(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final router = GoRouter.of(context);

  if (ref.read(authServiceProvider).currentUser == null) {
    showSharingMessage(ScaffoldMessenger.of(context), l10n.joinNeedsAccount);
    router.push('/account');
    return;
  }

  final tripId = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => const JoinTripSheet(),
  );
  if (tripId != null) router.go('/trips/$tripId/today');
}

/// Il foglio con il campo del codice; si chiude restituendo l'ID del viaggio.
class JoinTripSheet extends ConsumerStatefulWidget {
  const JoinTripSheet({super.key});

  @override
  ConsumerState<JoinTripSheet> createState() => _JoinTripSheetState();
}

class _JoinTripSheetState extends ConsumerState<JoinTripSheet> {
  final _code = TextEditingController();

  /// Vero mentre si entra: un solo tentativo alla volta.
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = normalizeInviteCode(_code.text);
    if (_busy || !isInviteCode(code)) return;
    final l10n = AppLocalizations.of(context);
    final auth = ref.read(authServiceProvider);
    final service = ref.read(joinServiceProvider);
    var user = auth.currentUser;
    if (user == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      // Il nome che vedranno gli altri: senza, prima lo si chiede.
      if (user.displayName.trim().isEmpty) {
        final name = await showDialog<String>(
          context: context,
          builder: (context) => const YourNameDialog(),
        );
        if (name == null || !mounted) return;
        await auth.updateName(name);
        user = AppUser(
          uid: user.uid,
          email: user.email,
          displayName: name.trim(),
        );
      }
      final tripId = await service.join(code, user);
      if (mounted) Navigator.of(context).pop(tripId);
      return;
    } on InviteInvalid {
      error = l10n.joinInvalid;
    } on AlreadyMember {
      error = l10n.joinAlreadyMember;
    } on TripOfOtherAccount {
      error = l10n.joinOtherAccount;
    } on RemoteUnavailable {
      error = l10n.joinNeedsNetwork;
    } on NeedsAccount {
      error = l10n.joinNeedsAccount;
    } on AuthException catch (e) {
      error = authErrorText(l10n, e.error);
    } catch (e) {
      debugPrint('Ingresso nel viaggio: $e');
      error = l10n.accountErrorUnknown;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // Tiene pronto il servizio (con il sincronizzatore) per "Entra".
    ref.watch(joinServiceProvider);

    return Padding(
      // Sopra la tastiera.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppShapes.inset,
          0,
          AppShapes.inset,
          AppShapes.inset,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.joinTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              l10n.joinIntro,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.field),
            ListenableBuilder(
              listenable: _code,
              builder: (context, _) {
                final code = normalizeInviteCode(_code.text);
                // Già lungo abbastanza ma sbagliato: lo si dice subito.
                final wrong =
                    code.length >= kInviteCodeLength && !isInviteCode(code);
                return TextField(
                  controller: _code,
                  autofocus: true,
                  readOnly: _busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    // Spazio anche a spazi e trattini di un codice incollato.
                    LengthLimitingTextInputFormatter(kInviteCodeLength * 2),
                    TextInputFormatter.withFunction(
                      (_, value) =>
                          value.copyWith(text: value.text.toUpperCase()),
                    ),
                  ],
                  // Come nella pagina Membri.
                  style: theme.textTheme.headlineSmall?.copyWith(
                    letterSpacing: 4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.inviteCodeTitle,
                    // Aiuto ed errore stanno nello stesso posto: quando
                    // compare l'errore il resto non si muove.
                    helperText: l10n.joinCodeHelper,
                    helperMaxLines: 3,
                    errorText: wrong ? l10n.joinInvalid : _error,
                    errorMaxLines: 3,
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _submit(),
                );
              },
            ),
            const SizedBox(height: AppSpacing.field),
            ListenableBuilder(
              listenable: _code,
              builder: (context, _) => FilledButton(
                key: const Key('joinSubmit'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed:
                    _busy || !isInviteCode(normalizeInviteCode(_code.text))
                    ? null
                    : _submit,
                // La scritta resta al suo posto (nascosta) mentre gira
                // l'indicatore: il pulsante non cambia misura.
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Visibility.maintain(
                      visible: !_busy,
                      child: Text(l10n.joinSubmit),
                    ),
                    if (_busy)
                      SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: l10n.joinInProgress,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
