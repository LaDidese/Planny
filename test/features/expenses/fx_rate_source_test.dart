import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:tplanner/core/app_info.dart';
import 'package:tplanner/features/expenses/data/fx_rate_source.dart';

void main() {
  final today = DateTime(2026, 12, 25, 10);

  test('legge cambio e data della risposta; chiede base e symbols', () async {
    late Uri asked;
    late Map<String, String> headers;
    final source = FrankfurterSource(
      MockClient((request) async {
        asked = request.url;
        headers = request.headers;
        return http.Response(
          '{"amount":1.0,"base":"JPY","date":"2026-12-18",'
          '"rates":{"EUR":0.0061}}',
          200,
        );
      }),
      now: () => today,
    );

    final rate = await source.fetch(
      from: 'JPY',
      to: 'EUR',
      date: DateTime.utc(2026, 12, 20),
    );

    expect(rate.rate, 0.0061);
    // Domenica: il servizio risponde con il venerdì prima.
    expect(rate.rateDate, DateTime.utc(2026, 12, 18));
    expect(asked.host, 'api.frankfurter.dev');
    expect(asked.path, '/v1/2026-12-20');
    expect(asked.queryParameters, {'base': 'JPY', 'symbols': 'EUR'});
    expect(headers['User-Agent'], appUserAgent);
  });

  test('oggi e i giorni futuri chiedono il cambio più recente', () async {
    final paths = <String>[];
    final source = FrankfurterSource(
      MockClient((request) async {
        paths.add(request.url.path);
        return http.Response(
          '{"amount":1.0,"base":"JPY","date":"2026-12-24",'
          '"rates":{"EUR":0.0061}}',
          200,
        );
      }),
      now: () => today,
    );

    await source.fetch(
      from: 'JPY',
      to: 'EUR',
      date: DateTime.utc(2026, 12, 25),
    );
    await source.fetch(from: 'JPY', to: 'EUR', date: DateTime.utc(2027, 4, 1));
    expect(paths, ['/v1/latest', '/v1/latest']);
  });

  test('HTTP 404 → FxRateUnavailableException', () async {
    final source = FrankfurterSource(
      MockClient((_) async => http.Response('{"message":"not found"}', 404)),
      now: () => today,
    );
    expect(
      source.fetch(from: 'JPY', to: 'EUR', date: DateTime.utc(2026, 12, 20)),
      throwsA(isA<FxRateUnavailableException>()),
    );
  });

  test('risposta senza la valuta chiesta → FxRateUnavailableException', () {
    final source = FrankfurterSource(
      MockClient(
        (_) async => http.Response(
          '{"amount":1.0,"base":"JPY","date":"2026-12-24","rates":{}}',
          200,
        ),
      ),
      now: () => today,
    );
    expect(
      source.fetch(from: 'JPY', to: 'EUR', date: DateTime.utc(2026, 12, 20)),
      throwsA(isA<FxRateUnavailableException>()),
    );
  });

  test('nessuna risposta entro il tempo massimo → eccezione', () async {
    final never = Completer<http.Response>();
    final source = FrankfurterSource(
      MockClient((_) => never.future),
      timeout: const Duration(milliseconds: 10),
      now: () => today,
    );
    await expectLater(
      source.fetch(from: 'JPY', to: 'EUR', date: DateTime.utc(2026, 12, 20)),
      throwsA(isA<FxRateUnavailableException>()),
    );
  });

  group('CurrencyApiSource', () {
    const body =
        '{"date":"2026-12-20","vnd":{"eur":0.000036,"jpy":0.0062,"zero":0}}';

    test('giorno passato: chiede quel giorno, codici minuscoli', () async {
      late Uri asked;
      late Map<String, String> headers;
      final source = CurrencyApiSource(
        MockClient((request) async {
          asked = request.url;
          headers = request.headers;
          return http.Response(body, 200);
        }),
        now: () => today,
      );

      final rate = await source.fetch(
        from: 'VND',
        to: 'EUR',
        date: DateTime.utc(2026, 12, 20),
      );

      expect(rate.rate, 0.000036);
      expect(rate.rateDate, DateTime.utc(2026, 12, 20));
      expect(
        asked.toString(),
        'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@2026-12-20'
        '/v1/currencies/vnd.json',
      );
      expect(headers['User-Agent'], appUserAgent);
    });

    test('oggi e i giorni futuri chiedono "latest"', () async {
      final urls = <String>[];
      final source = CurrencyApiSource(
        MockClient((request) async {
          urls.add(request.url.toString());
          return http.Response(body, 200);
        }),
        now: () => today,
      );

      await source.fetch(
        from: 'VND',
        to: 'EUR',
        date: DateTime.utc(2026, 12, 25),
      );
      await source.fetch(
        from: 'VND',
        to: 'EUR',
        date: DateTime.utc(2027, 1, 3),
      );

      expect(urls, everyElement(contains('currency-api@latest/')));
    });

    test('primo indirizzo giù: usa quello di riserva', () async {
      final hosts = <String>[];
      final source = CurrencyApiSource(
        MockClient((request) async {
          hosts.add(request.url.host);
          if (request.url.host == 'cdn.jsdelivr.net') {
            return http.Response('errore', 503);
          }
          return http.Response(body, 200);
        }),
        now: () => today,
      );

      final rate = await source.fetch(
        from: 'VND',
        to: 'JPY',
        date: DateTime.utc(2026, 12, 20),
      );

      expect(rate.rate, 0.0062);
      expect(hosts, ['cdn.jsdelivr.net', '2026-12-20.currency-api.pages.dev']);
    });

    test('tutti e due giù, o valuta assente o zero: non disponibile', () async {
      final down = CurrencyApiSource(
        MockClient((_) async => http.Response('errore', 500)),
        now: () => today,
      );
      final ok = CurrencyApiSource(
        MockClient((_) async => http.Response(body, 200)),
        now: () => today,
      );
      final day = DateTime.utc(2026, 12, 20);

      for (final call in [
        () => down.fetch(from: 'VND', to: 'EUR', date: day),
        () => ok.fetch(from: 'VND', to: 'THB', date: day),
        () => ok.fetch(from: 'VND', to: 'ZERO', date: day),
      ]) {
        await expectLater(call(), throwsA(isA<FxRateUnavailableException>()));
      }
    });

    test('tempo scaduto su tutti e due: non disponibile', () async {
      final source = CurrencyApiSource(
        MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 10),
        now: () => today,
      );

      await expectLater(
        source.fetch(from: 'VND', to: 'EUR', date: DateTime.utc(2026, 12, 20)),
        throwsA(isA<FxRateUnavailableException>()),
      );
    });

    test(
      'prima del 2 marzo 2024 (inizio dello storico) chiede quel giorno',
      () async {
        late Uri asked;
        final source = CurrencyApiSource(
          MockClient((request) async {
            asked = request.url;
            return http.Response(
              '{"date":"2024-03-02","vnd":{"eur":0.000037}}',
              200,
            );
          }),
          now: () => today,
        );

        final rate = await source.fetch(
          from: 'VND',
          to: 'EUR',
          date: DateTime.utc(2023, 8, 10),
        );

        expect(asked.toString(), contains('currency-api@2024-03-02/'));
        expect(rate.rate, 0.000037);
      },
    );
  });
}
