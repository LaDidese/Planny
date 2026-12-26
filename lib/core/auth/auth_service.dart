/// Chi ha fatto l'accesso.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
  });

  /// Identificativo dell'account (lo dà Firebase).
  final String uid;
  final String email;

  /// Il nome che vedranno gli altri nel gruppo.
  final String displayName;

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.uid == uid &&
      other.email == email &&
      other.displayName == displayName;

  @override
  int get hashCode => Object.hash(uid, email, displayName);
}

/// Cosa è andato storto, già nei termini dell'app.
enum AuthError {
  wrongCredentials,
  emailInUse,
  invalidEmail,
  weakPassword,
  network,
  tooManyRequests,
  requiresRecentLogin,
  unavailable,
  unknown,
}

/// Errore di un'azione sull'account.
class AuthException implements Exception {
  const AuthException(this.error);

  final AuthError error;

  @override
  String toString() => 'AuthException($error)';
}

/// Traduce il codice di errore di Firebase Auth.
AuthError authErrorFromCode(String code) => switch (code) {
  'invalid-credential' ||
  'wrong-password' ||
  'user-not-found' ||
  'invalid-login-credentials' => AuthError.wrongCredentials,
  'email-already-in-use' => AuthError.emailInUse,
  'invalid-email' => AuthError.invalidEmail,
  'weak-password' => AuthError.weakPassword,
  'network-request-failed' => AuthError.network,
  'too-many-requests' => AuthError.tooManyRequests,
  'requires-recent-login' => AuthError.requiresRecentLogin,
  _ => AuthError.unknown,
};

/// L'account dell'app. Come un'interfaccia in C fatta di puntatori a
/// funzione: l'app usa questa, sotto c'è Firebase (o un finto nei test).
/// Ogni errore arriva come [AuthException].
abstract interface class AuthService {
  /// L'utente attuale subito, poi a ogni cambio (accesso, uscita, nome).
  Stream<AppUser?> userChanges();

  AppUser? get currentUser;

  Future<void> signIn({required String email, required String password});

  Future<void> register({
    required String name,
    required String email,
    required String password,
  });

  /// Manda l'email per reimpostare la password. Non dice se l'email è
  /// registrata: così non si rivela chi ha un account.
  Future<void> sendPasswordReset(String email);

  Future<void> updateName(String name);

  Future<void> signOut();

  /// Elimina l'account, dopo aver riverificato la password.
  Future<void> deleteAccount({required String password});
}

/// Quando Firebase non si è avviato (manca la configurazione): nessun
/// utente e ogni azione risponde "non disponibile". L'app funziona lo stesso.
class UnavailableAuthService implements AuthService {
  const UnavailableAuthService();

  static Never _fail() => throw const AuthException(AuthError.unavailable);

  @override
  Stream<AppUser?> userChanges() => Stream.value(null);

  @override
  AppUser? get currentUser => null;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async => _fail();

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async => _fail();

  @override
  Future<void> sendPasswordReset(String email) async => _fail();

  @override
  Future<void> updateName(String name) async => _fail();

  @override
  Future<void> signOut() async => _fail();

  @override
  Future<void> deleteAccount({required String password}) async => _fail();
}
