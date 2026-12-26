import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:tplanner/app/app.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/firebase_auth_service.dart';
import 'package:tplanner/features/documents/data/document_providers.dart';
import 'package:tplanner/features/expenses/data/expense_providers.dart';

/// Punto di ingresso, come main() in C.
Future<void> main() async {
  // Serve prima di usare i plugin (Firebase) fuori da un widget.
  WidgetsFlutterBinding.ensureInitialized();
  final overrides = <Override>[];
  try {
    // Legge ios/Runner/GoogleService-Info.plist. Se manca o non va,
    // l'app funziona lo stesso, senza account.
    await Firebase.initializeApp();
    overrides.add(
      authServiceProvider.overrideWithValue(
        FirebaseAuthService(FirebaseAuth.instance),
      ),
    );
  } catch (e) {
    // Resta UnavailableAuthService: la pagina Account lo dice. Il motivo
    // si vede nella console di sviluppo (es. il file di configurazione
    // non è nel progetto Xcode).
    debugPrint('Firebase non avviato: $e');
  }
  // Il "contenitore" di tutti i provider di Riverpod: avvolge l'intera app.
  final container = ProviderContainer(overrides: overrides);
  // Documenti e scontrini già salvati: leggibili solo a telefono sbloccato.
  // Va in parallelo all'avvio, senza farlo aspettare.
  unawaited(
    Future.wait([
      container.read(documentFileStoreProvider).protectStored(),
      container.read(receiptFileStoreProvider).protectStored(),
    ]),
  );
  runApp(
    UncontrolledProviderScope(container: container, child: const TPlannerApp()),
  );
}
