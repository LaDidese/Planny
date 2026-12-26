import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/settings/settings_repository.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/core/widgets/round_back_button.dart';
import 'package:tplanner/features/account/ui/account_screen.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Mostra la schermata iniziale al posto dell'app finché non si sceglie
/// (ospite o accesso). Senza Firebase, o con l'accesso già fatto, lascia
/// passare subito [child].
class WelcomeGate extends ConsumerWidget {
  const WelcomeGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Un accesso riuscito (anche dalla pagina Account) chiude la schermata
    // iniziale per sempre: uscire dopo non la fa tornare.
    ref.listen(currentUserProvider, (_, next) {
      if (next.value != null) {
        ref.read(settingsRepositoryProvider).setWelcomeDone();
      }
    });
    if (ref.watch(authServiceProvider) is UnavailableAuthService) return child;
    final user = ref.watch(currentUserProvider);
    final done = ref.watch(welcomeDoneProvider);
    if (user.value != null || done.value == true) return child;
    // L'account è facoltativo: se non si riesce a leggere la scelta (o chi
    // ha fatto l'accesso), si entra nell'app invece di restare bloccati.
    if (user.hasError || done.hasError) return child;
    if (!user.hasValue || !done.hasValue) {
      // Un attimo, mentre si legge il database: solo lo sfondo.
      return ColoredBox(color: Theme.of(context).colorScheme.surface);
    }
    // La schermata iniziale ha un suo Navigator: i moduli e i dialoghi
    // (password dimenticata) si aprono sopra di lei.
    return Navigator(
      onGenerateRoute: (_) =>
          MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
    );
  }
}

/// Schermata della prima apertura: a cosa serve l'app, Accedi, Crea
/// account, Continua come ospite.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    void openForm({required bool register}) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _WelcomeAuthPage(register: register),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(
                          AppShapes.extraLarge,
                        ),
                      ),
                      child: Icon(
                        Icons.luggage_outlined,
                        size: 36,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.appTitle,
                      style: theme.textTheme.displaySmall,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(l10n.welcomeText, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 8),
                  Text(
                    l10n.welcomeAccount,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 40),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => openForm(register: false),
                    child: Text(l10n.accountSignIn),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => openForm(register: true),
                    child: Text(l10n.accountCreate),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () =>
                        ref.read(settingsRepositoryProvider).setWelcomeDone(),
                    child: Text(l10n.welcomeGuest),
                  ),
                  Text(
                    l10n.welcomeGuestHint,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Il modulo dell'account aperto dalla schermata iniziale.
class _WelcomeAuthPage extends StatelessWidget {
  const _WelcomeAuthPage({required this.register});

  final bool register;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(leading: const RoundBackButton()),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              PageTitle(l10n.accountTitle),
              AuthForm(register: register),
            ],
          ),
        ),
      ),
    );
  }
}
