import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tplanner/core/auth/auth_service.dart';

/// Il servizio dell'account. Di base "non disponibile": `main` lo
/// sostituisce con Firebase se l'avvio riesce.
final authServiceProvider = Provider<AuthService>(
  (ref) => const UnavailableAuthService(),
);

/// Chi ha fatto l'accesso (null se nessuno), sempre aggiornato.
final currentUserProvider = StreamProvider<AppUser?>(
  (ref) => ref.watch(authServiceProvider).userChanges(),
);
