import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:tplanner/app/app.dart';
import 'package:tplanner/core/auth/auth_providers.dart';
import 'package:tplanner/core/auth/firebase_auth_service.dart';
import 'package:tplanner/core/sync/firestore_remote_store.dart';
import 'package:tplanner/core/sync/sync_providers.dart';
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
    // L'app legge solo da Drift: la copia offline di Firestore non serve e
    // senza, una scrittura rimasta in coda non sopravvive alla chiusura
    // dell'app (vedi FirestoreRemoteStore).
    final firestore = FirebaseFirestore.instance
      ..settings = const Settings(persistenceEnabled: false);
    overrides.add(
      remoteStoreProvider.overrideWithValue(FirestoreRemoteStore(firestore)),
    );
  } catch (e) {
    // Resta UnavailableAuthService (e nessun cloud: niente
    // sincronizzazione): la pagina Account lo dice. Il motivo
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
