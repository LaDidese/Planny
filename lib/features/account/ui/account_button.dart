import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/features/account/ui/account_screen.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Pulsante tondo che apre la pagina Account: l'icona del profilo senza
/// accesso, l'iniziale del nome con l'accesso.
class AccountButton extends ConsumerWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider).value;
    return IconButton(
      tooltip: l10n.accountTitle,
      onPressed: () => context.push('/account'),
      icon: user == null
          ? const Icon(Icons.account_circle_outlined, size: 32)
          : AccountInitial(name: user.displayName, radius: 16),
    );
  }
}
