import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/sync/remote_store.dart';
import 'package:tplanner/core/sync/trip_snapshot_combiner.dart';

const tripId = 'trip-1';

RemoteRow tripRow({DateTime? deletedAt}) => RemoteRow(
  collection: SyncCollection.trips,
  tripId: tripId,
  id: tripId,
  data: {'id': tripId, 'deletedAt': deletedAt},
);

RemoteRow stop(String id) => RemoteRow(
  collection: SyncCollection.stops,
  tripId: tripId,
  id: id,
  data: {'id': id},
);

RemoteRow expense(String id) => RemoteRow(
  collection: SyncCollection.expenses,
  tripId: tripId,
  id: id,
  data: {'id': id},
);

SourceSnapshot<List<RemoteRow>> server(List<RemoteRow> rows) =>
    SourceSnapshot(rows, fromCache: false);

SourceSnapshot<List<RemoteRow>> cache(List<RemoteRow> rows) =>
    SourceSnapshot(rows, fromCache: true);

List<String> ids(List<RemoteRow> rows) => [for (final row in rows) row.id];

/// Raccoglie eventi, errori e fine di uno stream.
class Recorder<T> {
  Recorder(Stream<T> stream) {
    subscription = stream.listen(
      events.add,
      onError: errors.add,
      onDone: () => done = true,
    );
  }

  late final StreamSubscription<T> subscription;
  final events = <T>[];
  final errors = <Object>[];
  bool done = false;
}

Future<void> flush() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late StreamController<SourceSnapshot<List<RemoteRow>>> trip;
  late StreamController<SourceSnapshot<List<RemoteRow>>> stops;
  late StreamController<SourceSnapshot<List<RemoteRow>>> expenses;
  late Future<RemoteRow?> Function() readTrip;
  var serverReads = 0;

  Stream<List<RemoteRow>> combined() => combineTripSnapshots(
    trip: trip.stream,
    collections: [stops.stream, expenses.stream],
    readTripFromServer: () {
      serverReads++;
      return readTrip();
    },
  );

  setUp(() {
    trip = StreamController();
    stops = StreamController();
    expenses = StreamController();
    readTrip = () async => tripRow();
    serverReads = 0;
  });

  test('niente finché ogni ascolto non ha risposto almeno una volta', () async {
    final r = Recorder(combined());
    trip.add(server([tripRow()]));
    stops.add(server([stop('s1')]));
    await flush();
    expect(r.events, isEmpty);

    expenses.add(server([expense('e1')]));
    await flush();
    expect(r.events.map(ids), [
      ['trip-1', 's1', 'e1'],
    ]);
  });

  test('ogni cambiamento dà l\'elenco completo', () async {
    final r = Recorder(combined());
    trip.add(server([tripRow()]));
    stops.add(server([stop('s1')]));
    expenses.add(server([]));
    await flush();
    stops.add(server([stop('s1'), stop('s2')]));
    await flush();
    expect(r.events.map(ids), [
      ['trip-1', 's1'],
      ['trip-1', 's1', 's2'],
    ]);
  });

  test('le istantanee della copia locale non confermate si saltano', () async {
    final r = Recorder(combined());
    trip.add(cache([tripRow()]));
    stops.add(cache([stop('vecchia')]));
    expenses.add(cache([]));
    await flush();
    expect(r.events, isEmpty);

    trip.add(server([tripRow()]));
    stops.add(server([stop('s1')]));
    expenses.add(server([]));
    await flush();
    // Una nuova istantanea dalla copia locale (rete persa) non cambia nulla.
    stops.add(cache([]));
    await flush();
    expect(r.events.map(ids), [
      ['trip-1', 's1'],
    ]);
  });

  test('viaggio eliminato: righe negate, arriva il viaggio con deletedAt e '
      'finisce', () async {
    final deleted = DateTime.utc(2027, 1, 2);
    readTrip = () async => tripRow(deletedAt: deleted);
    final r = Recorder(combined());
    trip.add(server([tripRow()]));
    stops.addError(const RemoteRejected('negato'));
    await flush();
    expect(r.errors, isEmpty);
    expect(r.events, hasLength(1));
    expect(r.events.single.single.data['deletedAt'], deleted);
    expect(r.done, isTrue);
    expect(trip.hasListener, isFalse);
    expect(expenses.hasListener, isFalse);
  });

  test(
    'viaggio eliminato già visto dall\'ascolto: niente lettura in più',
    () async {
      final deleted = DateTime.utc(2027, 1, 2);
      final r = Recorder(combined());
      trip.add(server([tripRow(deletedAt: deleted)]));
      await flush();
      stops.addError(const RemoteRejected('negato'));
      await flush();
      expect(serverReads, 0);
      expect(r.events.single.single.data['deletedAt'], deleted);
      expect(r.done, isTrue);
    },
  );

  test('righe negate con il viaggio vivo: errore RemoteRejected', () async {
    final r = Recorder(combined());
    trip.add(server([tripRow()]));
    stops.addError(const RemoteRejected('negato'));
    await flush();
    expect(r.events, isEmpty);
    expect(r.errors.single, isA<RemoteRejected>());
    expect(r.done, isTrue);
  });

  test('viaggio negato anche alla lettura: errore RemoteRejected', () async {
    readTrip = () async => throw const RemoteRejected('negato');
    final r = Recorder(combined());
    stops.addError(const RemoteRejected('negato'));
    await flush();
    expect(r.errors.single, isA<RemoteRejected>());
    expect(r.done, isTrue);
  });

  test('senza rete per la lettura: errore RemoteUnavailable', () async {
    readTrip = () async => throw const RemoteUnavailable('offline');
    final r = Recorder(combined());
    stops.addError(const RemoteRejected('negato'));
    await flush();
    expect(r.errors.single, isA<RemoteUnavailable>());
  });

  test('ascolto del viaggio negato: errore e fine', () async {
    final r = Recorder(combined());
    trip.addError(const RemoteRejected('negato'));
    await flush();
    expect(r.errors.single, isA<RemoteRejected>());
    expect(r.done, isTrue);
    expect(stops.hasListener, isFalse);
  });

  test('gli errori si traducono con mapError', () async {
    final r = Recorder(
      combineTripSnapshots(
        trip: trip.stream,
        collections: [stops.stream],
        readTripFromServer: () async => tripRow(),
        mapError: (e) => const RemoteUnavailable('tradotto'),
      ),
    );
    trip.addError(StateError('di Firestore'));
    await flush();
    expect(r.errors.single, isA<RemoteUnavailable>());
  });

  test('un errore subito all\'ascolto arriva dopo listen', () async {
    // Una fonte che dà l'errore dentro listen (in modo sincrono).
    final failing = Stream<SourceSnapshot<List<RemoteRow>>>.multi(
      (c) => c.addErrorSync(const RemoteRejected('subito')),
    );
    late final StreamSubscription<List<RemoteRow>> subscription;
    Object? error;
    subscription =
        combineTripSnapshots(
          trip: failing,
          collections: const [],
          readTripFromServer: () async => null,
        ).listen(
          (_) {},
          onError: (Object e) {
            // Con `late final` non ancora assegnato questo lancerebbe.
            subscription.hashCode;
            error = e;
          },
        );
    await flush();
    expect(error, isA<RemoteRejected>());
  });

  test('chiudere l\'ascolto chiude tutte le fonti', () async {
    final r = Recorder(combined());
    await flush();
    expect(trip.hasListener, isTrue);
    await r.subscription.cancel();
    expect(trip.hasListener, isFalse);
    expect(stops.hasListener, isFalse);
    expect(expenses.hasListener, isFalse);
  });

  group('serverConfirmed', () {
    test('solo le istantanee confermate dal server', () async {
      final source = StreamController<SourceSnapshot<List<String>>>();
      final r = Recorder(serverConfirmed(source.stream));
      source
        ..add(const SourceSnapshot(['a'], fromCache: true))
        ..add(const SourceSnapshot(['a', 'b'], fromCache: false))
        ..add(const SourceSnapshot(['b'], fromCache: true))
        ..add(const SourceSnapshot(['b'], fromCache: false));
      await flush();
      expect(r.events, [
        ['a', 'b'],
        ['b'],
      ]);
    });

    test('errori tradotti e asincroni', () async {
      final failing = Stream<SourceSnapshot<int>>.multi(
        (c) => c.addErrorSync(StateError('x')),
      );
      late final StreamSubscription<int> subscription;
      Object? error;
      subscription =
          serverConfirmed(
            failing,
            mapError: (_) => const RemoteRejected('tradotto'),
          ).listen(
            (_) {},
            onError: (Object e) {
              subscription.hashCode;
              error = e;
            },
          );
      await flush();
      expect(error, isA<RemoteRejected>());
    });
  });
}
