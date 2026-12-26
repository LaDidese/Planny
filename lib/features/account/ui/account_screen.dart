import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/core/widgets/round_back_button.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Il messaggio in italiano per un errore dell'account.
String authErrorText(AppLocalizations l10n, AuthError error) => switch (error) {
  AuthError.wrongCredentials => l10n.accountErrorWrongCredentials,
  AuthError.emailInUse => l10n.accountErrorEmailInUse,
  AuthError.invalidEmail => l10n.accountErrorInvalidEmail,
  AuthError.weakPassword => l10n.accountErrorWeakPassword,
  AuthError.network => l10n.accountErrorNetwork,
  AuthError.tooManyRequests => l10n.accountErrorTooMany,
  AuthError.unavailable => l10n.accountErrorUnavailable,
  // requiresRecentLogin non capita qui: l'eliminazione riverifica già
  // la password.
  AuthError.requiresRecentLogin ||
  AuthError.unknown => l10n.accountErrorUnknown,
};

/// Pagina "Account" (da I miei viaggi): senza accesso i moduli Accedi e
/// Registrati; con l'accesso nome ed email.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final unavailable =
        ref.watch(authServiceProvider) is UnavailableAuthService;
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(leading: const RoundBackButton()),
      body: ContentInsets(
        // Su iPad nella colonna da 840 ([side] ai lati).
        builder: (context, side) => ListView(
          padding: EdgeInsets.fromLTRB(side, 0, side, AppSpacing.fabClearance),
          children: [
            PageTitle(l10n.accountTitle),
            if (unavailable)
              _Message(l10n.accountErrorUnavailable)
            else
              switch (user) {
                AsyncData(value: final AppUser u) => _SignedIn(user: u),
                AsyncData() => const _AuthForm(),
                AsyncError() => _Message(l10n.accountErrorUnknown),
                _ => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
              },
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppShapes.inset),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

/// Con l'accesso: chi sei.
class _SignedIn extends StatelessWidget {
  const _SignedIn({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.block),
      child: ListBlock(
        children: [
          ListTile(
            leading: AccountInitial(name: user.displayName),
            title: Text(user.displayName),
            subtitle: Text(user.email),
          ),
        ],
      ),
    );
  }
}

/// Cerchio con l'iniziale del nome (`primaryContainer`).
class AccountInitial extends StatelessWidget {
  const AccountInitial({super.key, required this.name, this.radius = 20});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final trimmed = name.trim();
    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      child: trimmed.isEmpty
          ? Icon(Icons.person_outline, size: radius)
          : Text(
              trimmed.characters.first.toUpperCase(),
              style: TextStyle(
                fontSize: radius * 0.9,
                fontWeight: FontWeight.w600,
              ),
            ),
    );
  }
}

/// Modulo "Accedi", che diventa "Registrati" con il link sotto.
class _AuthForm extends ConsumerStatefulWidget {
  const _AuthForm();

  @override
  ConsumerState<_AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends ConsumerState<_AuthForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;

  /// Vero mentre si aspetta Firebase: il pulsante è spento (un solo invio).
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context);
    final auth = ref.read(authServiceProvider);
    setState(() => _busy = true);
    try {
      if (_register) {
        await auth.register(
          name: _name.text,
          email: _email.text,
          password: _password.text,
        );
      } else {
        await auth.signIn(email: _email.text, password: _password.text);
      }
      // Fatto: la pagina passa da sola a "con l'accesso".
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = authErrorText(l10n, e.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final auth = ref.read(authServiceProvider);
    final email = await showDialog<String>(
      context: context,
      builder: (context) => _ResetDialog(initialEmail: _email.text),
    );
    if (email == null) return;
    String text;
    try {
      await auth.sendPasswordReset(email);
      text = l10n.accountResetSent;
    } on AuthException catch (e) {
      text = authErrorText(l10n, e.error);
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Form(
      key: _formKey,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppShapes.inset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.accountIntro,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.field),
            if (_register) ...[
              TextFormField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: l10n.accountName,
                  helperText: l10n.accountNameHelper,
                ),
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                textInputAction: TextInputAction.next,
                maxLength: 50,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? l10n.accountNameRequired : null,
              ),
              const SizedBox(height: 8),
            ],
            TextFormField(
              controller: _email,
              decoration: InputDecoration(labelText: l10n.accountEmail),
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              validator: (v) => (v ?? '').trim().contains('@')
                  ? null
                  : l10n.accountErrorInvalidEmail,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _password,
              decoration: InputDecoration(
                labelText: l10n.accountPassword,
                helperText: _register ? l10n.accountPasswordHelper : null,
              ),
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: [
                _register ? AutofillHints.newPassword : AutofillHints.password,
              ],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              validator: (v) {
                final value = v ?? '';
                if (value.isEmpty) return l10n.accountPasswordRequired;
                if (_register && value.length < 8) {
                  return l10n.accountErrorWeakPassword;
                }
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              // liveRegion: VoiceOver legge l'errore appena compare.
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.field),
            FilledButton(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(_register ? l10n.accountCreate : l10n.accountSignIn),
            ),
            const SizedBox(height: 8),
            if (!_register)
              TextButton(
                onPressed: _busy ? null : _forgot,
                child: Text(l10n.accountForgot),
              ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _register = !_register;
                      _error = null;
                    }),
              child: Text(
                _register ? l10n.accountToSignIn : l10n.accountToRegister,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialogo "Password dimenticata?": restituisce l'email o null.
class _ResetDialog extends StatefulWidget {
  const _ResetDialog({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<_ResetDialog> {
  late final _email = TextEditingController(text: widget.initialEmail.trim());

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.accountForgot),
      content: TextField(
        controller: _email,
        autofocus: widget.initialEmail.trim().isEmpty,
        decoration: InputDecoration(labelText: l10n.accountEmail),
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.formCancel),
        ),
        ListenableBuilder(
          listenable: _email,
          builder: (context, _) => TextButton(
            onPressed: _email.text.trim().contains('@')
                ? () => Navigator.of(context).pop(_email.text.trim())
                : null,
            child: Text(l10n.accountSend),
          ),
        ),
      ],
    );
  }
}
