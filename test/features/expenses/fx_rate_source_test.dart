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
}
