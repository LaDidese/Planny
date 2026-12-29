import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/auth_service.dart';
import 'package:tplanner/core/sync/account_switch.dart';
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
/// Registrati; con l'accesso nome ed email, modifica nome, esci ed elimina.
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
                AsyncData() => const AuthForm(),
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

/// Con l'accesso: chi sei, poi modifica nome, esci, elimina account.
class _SignedIn extends ConsumerWidget {
  const _SignedIn({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final error = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.block),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListBlock(
            children: [
              // Senza nome (non salvato alla registrazione): lo si chiede.
              if (user.displayName.trim().isEmpty)
                ListTile(
                  leading: AccountInitial(name: user.displayName),
                  title: Text(l10n.accountAddName),
                  subtitle: Text(user.email),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _editName(context, ref),
                )
              else
                ListTile(
                  leading: AccountInitial(name: user.displayName),
                  title: Text(user.displayName),
                  subtitle: Text(user.email),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.cardGap),
          ListBlock(
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(l10n.accountEditName),
                onTap: () => _editName(context, ref),
              ),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text(l10n.accountSignOut),
                onTap: () => _signOut(context, ref),
              ),
              ListTile(
                leading: Icon(Icons.delete_outline, color: error),
                title: Text(l10n.accountDelete, style: TextStyle(color: error)),
                onTap: () => _delete(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Esegue [action]; se fallisce lo dice con un messaggio in basso.
  static Future<void> _run(
    BuildContext context,
    Future<void> Function() action, {
    String? done,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String? text = done;
    try {
      await action();
    } on AuthException catch (e) {
      text = authErrorText(l10n, e.error);
    }
    if (text == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _editName(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final auth = ref.read(authServiceProvider);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _TextDialog(
        title: l10n.accountEditName,
        label: l10n.accountName,
        initial: user.displayName,
        confirm: l10n.formSave,
        capitalization: TextCapitalization.words,
      ),
    );
    if (name == null || !context.mounted) return;
    await _run(context, () => auth.updateName(name));
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final auth = ref.read(authServiceProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.accountSignOutTitle),
        content: Text(l10n.accountTripsStay),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.formCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.accountSignOut),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _run(context, auth.signOut);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final auth = ref.read(authServiceProvider);
    final password = await showDialog<String>(
      context: context,
      builder: (context) => _TextDialog(
        title: l10n.accountDeleteTitle,
        messages: [l10n.accountDeleteMessage, l10n.accountTripsStay],
        label: l10n.accountDeletePassword,
        confirm: l10n.formDelete,
        destructive: true,
        obscure: true,
      ),
    );
    if (password == null || !context.mounted) return;
    await _run(
      context,
      () => auth.deleteAccount(password: password),
      done: l10n.accountDeleted,
    );
  }
}

/// Dialogo con un campo di testo: restituisce il testo o null.
class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.confirm,
    this.messages = const [],
    this.initial = '',
    this.destructive = false,
    this.obscure = false,
    this.capitalization = TextCapitalization.none,
  });

  final String title;

  /// Paragrafi sopra il campo.
  final List<String> messages;
  final String label;
  final String initial;
  final String confirm;

  /// Pulsante pieno rosso (elimina).
  final bool destructive;
  final bool obscure;
  final TextCapitalization capitalization;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final m in widget.messages) ...[
            Text(m),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _text,
            autofocus: true,
            obscureText: widget.obscure,
            autocorrect: !widget.obscure,
            enableSuggestions: !widget.obscure,
            textCapitalization: widget.capitalization,
            autofillHints: widget.obscure
                ? const [AutofillHints.password]
                : null,
            decoration: InputDecoration(labelText: widget.label),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.formCancel),
        ),
        ListenableBuilder(
          listenable: _text,
          builder: (context, _) {
            final ready = _text.text.trim().isNotEmpty;
            void done() => Navigator.of(context).pop(_text.text);
            return widget.destructive
                ? FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.error,
                      foregroundColor: colors.onError,
                    ),
                    onPressed: ready ? done : null,
                    child: Text(widget.confirm),
                  )
                : TextButton(
                    onPressed: ready ? done : null,
                    child: Text(widget.confirm),
                  );
          },
        ),
      ],
    );
  }
}

/// Cerchio con l'iniziale del nome (`primaryContainer`); con [grey], per chi
/// non è più nel viaggio, `surfaceContainerHighest`.
class AccountInitial extends StatelessWidget {
  const AccountInitial({
    super.key,
    required this.name,
    this.radius = 20,
    this.grey = false,
  });

  final String name;
  final double radius;
  final bool grey;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final trimmed = name.trim();
    return CircleAvatar(
      radius: radius,
      backgroundColor: grey
          ? colors.surfaceContainerHighest
          : colors.primaryContainer,
      foregroundColor: grey
          ? colors.onSurfaceVariant
          : colors.onPrimaryContainer,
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

/// Modulo "Accedi", che diventa "Registrati" con il link sotto (anche
/// nella schermata iniziale). [register] sceglie da quale si parte.
class AuthForm extends ConsumerStatefulWidget {
  const AuthForm({super.key, this.register = false});

  final bool register;

  @override
  ConsumerState<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends ConsumerState<AuthForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _register = widget.register;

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
      // Con un altro account i viaggi condivisi del primo spariscono dal
      // telefono (lo fa `AccountSwitch` appena l'accesso riesce): prima si
      // avvisa.
      final warn = await ref
          .read(accountSwitchProvider)
          .hasSharedTripsOfOtherAccount(email: _register ? null : _email.text);
      if (warn) {
        if (!mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            content: Text(l10n.accountOtherTripsWarning),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.formCancel),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(
                  _register ? l10n.accountCreate : l10n.accountSignIn,
                ),
              ),
            ],
          ),
        );
        if (ok != true) return;
      }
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
