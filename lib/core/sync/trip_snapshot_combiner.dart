/// Come si mettono insieme gli ascolti di Firestore per `RemoteStore`.
///
/// Logica pura, senza Firestore: `FirestoreRemoteStore` traduce le
/// istantanee in [SourceSnapshot] e usa queste funzioni; i test le provano
/// con stream finti.
library;

import 'dart:async';

import 'remote_store.dart';

/// Un'istantanea di un ascolto: il valore e se viene solo dalla copia
/// locale (`metadata.isFromCache`), cioè non ancora confermato dal server.
class SourceSnapshot<T> {
  const SourceSnapshot(this.value, {required this.fromCache});

  final T value;
  final bool fromCache;
}

Object _same(Object error) => error;

/// I valori di [source] confermati dal server; le istantanee della copia
/// locale si saltano (un elenco solo locale può essere vecchio o vuoto).
///
/// Gli errori passano tradotti da [mapError] e arrivano sempre in modo
/// asincrono, mai dentro `listen` (chi ascolta può usare `late final`).
/// Dopo un errore lo stream finisce (come un ascolto di Firestore).
Stream<T> serverConfirmed<T>(
  Stream<SourceSnapshot<T>> source, {
  Object Function(Object error) mapError = _same,
}) {
  late final StreamController<T> controller;
  StreamSubscription<SourceSnapshot<T>>? subscription;
  controller = StreamController<T>(
    onListen: () {
      subscription = source.listen(
        (snapshot) {
          if (!snapshot.fromCache) controller.add(snapshot.value);
        },
        onError: (Object error, StackTrace stack) {
          controller.addError(mapError(error), stack);
          unawaited(subscription?.cancel());
          unawaited(controller.close());
        },
        onDone: controller.close,
      );
    },
    onCancel: () => subscription?.cancel(),
  );
  return controller.stream;
}

/// L'ascolto di un viaggio fatto di più ascolti: il documento del viaggio
/// ([trip], vuoto se non esiste) e una sottoraccolta per elemento di
/// [collections].
///
/// - Emette solo elenchi completi: la prima volta quando *ogni* ascolto ha
///   dato un'istantanea confermata dal server, poi a ogni cambiamento,
///   sempre con l'ultima istantanea di ciascuno. Le istantanee della copia
///   locale (`fromCache`) si saltano.
/// - Viaggio eliminato dall'organizzatore: le regole negano le
///   sottoraccolte (`RemoteRejected`) ma il documento del viaggio si legge.
///   Allora emette solo la riga del viaggio, con `deletedAt`, e finisce,
///   senza errore: così il telefono toglie il viaggio. Se l'ascolto non
///   ha ancora visto `deletedAt`, lo legge dal server con
///   [readTripFromServer].
/// - Ogni altro errore (anche il viaggio negato o vivo con le righe negate)
///   arriva tradotto da [mapError], in modo asincrono, e lo stream finisce.
Stream<List<RemoteRow>> combineTripSnapshots({
  required Stream<SourceSnapshot<List<RemoteRow>>> trip,
  required List<Stream<SourceSnapshot<List<RemoteRow>>>> collections,
  required Future<RemoteRow?> Function() readTripFromServer,
  Object Function(Object error) mapError = _same,
}) {
  late final StreamController<List<RemoteRow>> controller;
  final subscriptions = <StreamSubscription<Object?>>[];
  List<RemoteRow>? tripRows;
  final parts = List<List<RemoteRow>?>.filled(collections.length, null);
  var finished = false;
  var checkingTrip = false;

  Future<void> cancelAll() async {
    final all = List.of(subscriptions);
    subscriptions.clear();
    for (final subscription in all) {
      await subscription.cancel();
    }
  }

  void finish({List<RemoteRow>? last, Object? error, StackTrace? stack}) {
    if (finished) return;
    finished = true;
    if (last != null) controller.add(last);
    if (error != null) controller.addError(error, stack);
    unawaited(cancelAll());
    unawaited(controller.close());
  }

  void emitIfComplete() {
    final rows = tripRows;
    if (finished || rows == null || parts.contains(null)) return;
    controller.add([...rows, for (final part in parts) ...part!]);
  }

  RemoteRow? deletedTrip(List<RemoteRow>? rows) =>
      rows?.where((row) => row.data['deletedAt'] != null).firstOrNull;

  void onCollectionError(Object raw, StackTrace stack) {
    if (finished) return;
    final error = mapError(raw);
    if (error is! RemoteRejected) return finish(error: error, stack: stack);
    final known = deletedTrip(tripRows);
    if (known != null) return finish(last: [known]);
    if (checkingTrip) return;
    checkingTrip = true;
    readTripFromServer().then(
      (row) {
        if (row != null && row.data['deletedAt'] != null) {
          finish(last: [row]);
        } else {
          finish(error: error, stack: stack);
        }
      },
      onError: (Object readError, StackTrace readStack) =>
          finish(error: mapError(readError), stack: readStack),
    );
  }

  controller = StreamController<List<RemoteRow>>(
    onListen: () {
      subscriptions.add(
        trip.listen(
          (snapshot) {
            if (snapshot.fromCache || finished) return;
            tripRows = snapshot.value;
            emitIfComplete();
          },
          onError: (Object error, StackTrace stack) =>
              finish(error: mapError(error), stack: stack),
          onDone: () => finish(),
        ),
      );
      for (var i = 0; i < collections.length; i++) {
        subscriptions.add(
          collections[i].listen((snapshot) {
            if (snapshot.fromCache || finished) return;
            parts[i] = snapshot.value;
            emitIfComplete();
          }, onError: onCollectionError),
        );
      }
    },
    onCancel: () {
      finished = true;
      return cancelAll();
    },
  );
  return controller.stream;
}
