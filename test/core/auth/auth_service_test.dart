import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/auth/auth_service.dart';

import '../../helpers/fake_auth_service.dart';

void main() {
  test('i codici di Firebase diventano errori dell\'app', () {
    const table = {
      'invalid-credential': AuthError.wrongCredentials,
      'wrong-password': AuthError.wrongCredentials,
      'user-not-found': AuthError.wrongCredentials,
      'invalid-login-credentials': AuthError.wrongCredentials,
      'email-already-in-use': AuthError.emailInUse,
      'invalid-email': AuthError.invalidEmail,
      'weak-password': AuthError.weakPassword,
      'network-request-failed': AuthError.network,
      'too-many-requests': AuthError.tooManyRequests,
      'requires-recent-login': AuthError.requiresRecentLogin,
      'qualcosa-di-nuovo': AuthError.unknown,
    };
    for (final MapEntry(:key, :value) in table.entries) {
      expect(authErrorFromCode(key), value, reason: key);
    }
  });

  test('senza Firebase: nessun utente, ogni azione non disponibile', () async {
    const service = UnavailableAuthService();
    expect(service.currentUser, isNull);
    expect(await service.userChanges().first, isNull);
    await expectLater(
      service.signIn(email: 'a@b.it', password: 'password1'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.error,
          'error',
          AuthError.unavailable,
        ),
      ),
    );
  });

  group('servizio finto', () {
    test('registrarsi dà un utente con il nome', () async {
      final auth = FakeAuthService();
      await auth.register(
        name: ' Davide ',
        email: 'd@esempio.it',
        password: 'password1',
      );
      expect(auth.currentUser?.displayName, 'Davide');
      expect(await auth.userChanges().first, auth.currentUser);
    });

    test('password sbagliata: wrongCredentials', () async {
      final auth = FakeAuthService();
      auth.addAccount(
        const AppUser(uid: 'u', email: 'd@esempio.it', displayName: 'Davide'),
        'password1',
      );
      await expectLater(
        auth.signIn(email: 'd@esempio.it', password: 'sbagliata'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.error,
            'error',
            AuthError.wrongCredentials,
          ),
        ),
      );
      expect(auth.currentUser, isNull);
    });

    test('failNext: la prossima azione fallisce, poi no', () async {
      final auth = FakeAuthService()..failNext(AuthError.network);
      await expectLater(
        auth.sendPasswordReset('x@y.it'),
        throwsA(isA<AuthException>()),
      );
      await auth.sendPasswordReset('x@y.it');
      expect(auth.calls, ['sendPasswordReset', 'sendPasswordReset']);
    });
  });
}
