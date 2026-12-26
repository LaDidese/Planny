import 'dart:async';

import 'package:tplanner/core/auth/auth_service.dart';

/// Servizio di accesso finto, in memoria: nei test niente rete.
class FakeAuthService implements AuthService {
  FakeAuthService({AppUser? signedIn}) : _current = signedIn {
    if (signedIn != null) {
      _accounts[signedIn.email] = (password: 'password1', user: signedIn);
    }
  }

  final _accounts = <String, ({String password, AppUser user})>{};
  final _changes = StreamController<AppUser?>.broadcast();
  AppUser? _current;
  AuthError? _failNext;

  /// Nomi dei metodi chiamati, in ordine.
  final calls = <String>[];

  /// Attesa prima di rispondere (per provare i doppi tocchi).
  Duration delay = Duration.zero;

  /// Come Firebase senza rete dopo la creazione: l'account c'è, il nome no.
  bool failNameAfterRegister = false;

  /// La prossima azione fallisce con [error].
  void failNext(AuthError error) => _failNext = error;

  /// Aggiunge un account già registrato.
  void addAccount(AppUser user, String password) =>
      _accounts[user.email] = (password: password, user: user);

  Future<void> _step(String name) async {
    calls.add(name);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final error = _failNext;
    _failNext = null;
    if (error != null) throw AuthException(error);
  }

  void _set(AppUser? user) {
    _current = user;
    _changes.add(user);
  }

  @override
  Stream<AppUser?> userChanges() async* {
    yield _current;
    yield* _changes.stream;
  }

  @override
  AppUser? get currentUser => _current;

  @override
  Future<void> signIn({required String email, required String password}) async {
    await _step('signIn');
    final account = _accounts[email.trim()];
    if (account == null || account.password != password) {
      throw const AuthException(AuthError.wrongCredentials);
    }
    _set(account.user);
  }

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await _step('register');
    final key = email.trim();
    if (_accounts.containsKey(key)) {
      throw const AuthException(AuthError.emailInUse);
    }
    // Come Firebase: prima l'account senza nome, poi il nome.
    final uid = 'uid-${_accounts.length + 1}';
    final unnamed = AppUser(uid: uid, email: key, displayName: '');
    _accounts[key] = (password: password, user: unnamed);
    _set(unnamed);
    if (failNameAfterRegister) return;
    await Future<void>.delayed(Duration.zero);
    final user = AppUser(uid: uid, email: key, displayName: name.trim());
    _accounts[key] = (password: password, user: user);
    _set(user);
  }

  @override
  Future<void> sendPasswordReset(String email) => _step('sendPasswordReset');

  @override
  Future<void> updateName(String name) async {
    await _step('updateName');
    final user = _current!;
    final updated = AppUser(
      uid: user.uid,
      email: user.email,
      displayName: name.trim(),
    );
    _accounts[user.email] = (
      password: _accounts[user.email]!.password,
      user: updated,
    );
    _set(updated);
  }

  @override
  Future<void> signOut() async {
    await _step('signOut');
    _set(null);
  }

  @override
  Future<void> deleteAccount({required String password}) async {
    await _step('deleteAccount');
    final user = _current!;
    if (_accounts[user.email]?.password != password) {
      throw const AuthException(AuthError.wrongCredentials);
    }
    _accounts.remove(user.email);
    _set(null);
  }

  /// Se c'è ancora un account con questa email.
  bool hasAccount(String email) => _accounts.containsKey(email);
}
