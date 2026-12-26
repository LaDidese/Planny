import 'package:firebase_auth/firebase_auth.dart';

import 'package:tplanner/core/auth/auth_service.dart';

/// [AuthService] con Firebase Authentication (email e password).
class FirebaseAuthService implements AuthService {
  FirebaseAuthService(this._auth);

  final FirebaseAuth _auth;

  static AppUser? _toApp(User? user) => user == null
      ? null
      : AppUser(
          uid: user.uid,
          email: user.email ?? '',
          displayName: user.displayName ?? '',
        );

  /// Esegue [action] traducendo gli errori di Firebase.
  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (e) {
      throw AuthException(authErrorFromCode(e.code));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(AuthError.unknown);
    }
  }

  @override
  // userChanges (non authStateChanges): avvisa anche quando cambia il nome.
  Stream<AppUser?> userChanges() => _auth.userChanges().map(_toApp);

  @override
  AppUser? get currentUser => _toApp(_auth.currentUser);

  @override
  Future<void> signIn({required String email, required String password}) =>
      _guard(
        () => _auth.signInWithEmailAndPassword(
          email: email.trim(),
          password: password,
        ),
      );

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) => _guard(() async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user!;
    await user.updateDisplayName(name.trim());
    await user.reload();
  });

  @override
  Future<void> sendPasswordReset(String email) => _guard(() async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      // Email non registrata: si risponde come se fosse andata bene.
      if (e.code != 'user-not-found') rethrow;
    }
  });

  @override
  Future<void> updateName(String name) => _guard(() async {
    final user = _auth.currentUser!;
    await user.updateDisplayName(name.trim());
    await user.reload();
  });

  @override
  Future<void> signOut() => _guard(_auth.signOut);

  @override
  Future<void> deleteAccount({required String password}) => _guard(() async {
    final user = _auth.currentUser!;
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: user.email!, password: password),
    );
    await user.delete();
  });
}
