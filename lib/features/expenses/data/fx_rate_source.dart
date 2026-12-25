import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/app_info.dart';
import '../../../core/utils/dates.dart';

/// Il cambio non si può scaricare (rete, tempo scaduto, risposta inattesa,
/// valuta non coperta).
class FxRateUnavailableException implements Exception {
  const FxRateUnavailableException(this.message);
  final String message;

  @override
  String toString() => 'FxRateUnavailableException: $message';
}

/// Un cambio ricevuto dal servizio.
class FetchedRate {
  const FetchedRate({required this.rate, required this.rateDate});

  /// Quante unità della valuta di arrivo vale una unità di quella di
  /// partenza.
  final double rate;

  /// Giorno di pubblicazione (mezzanotte UTC). Può essere prima del giorno
  /// chiesto: nel fine settimana la BCE non pubblica.
  final DateTime rateDate;
}

/// Da dove arrivano i cambi. È un'interfaccia, come una tabella di
/// puntatori a funzione in C: nei test si mette una fonte finta.
abstract interface class FxRateSource {
  /// Lancia [FxRateUnavailableException] se il cambio non è disponibile.
  Future<FetchedRate> fetch({
    required String from,
    required String to,
    required DateTime date,
  });
}

/// Cambi della BCE tramite Frankfurter (https://frankfurter.dev).
/// Nella richiesta vanno solo i due codici di valuta e la data.
class FrankfurterSource implements FxRateSource {
  FrankfurterSource(
    this._client, {
    this.timeout = const Duration(seconds: 5),
    DateTime Function() now = DateTime.now,
  }) : _clock = now;

  final http.Client _client;
  final Duration timeout;

  /// L'orologio, per sapere che giorno è oggi (sostituibile nei test).
  final DateTime Function() _clock;

  @override
  Future<FetchedRate> fetch({
    required String from,
    required String to,
    required DateTime date,
  }) async {
    // Per oggi e i giorni futuri il servizio risponde 404: si chiede
    // l'ultimo cambio pubblicato.
    final day = calendarDateUtc(date);
    final today = calendarDateUtc(_clock());
    final path = day.isBefore(today) ? '/v1/${_isoDay(day)}' : '/v1/latest';
    final uri = Uri.https('api.frankfurter.dev', path, {
      'base': from,
      'symbols': to,
    });
    try {
      final response = await _client
          .get(uri, headers: {'User-Agent': appUserAgent})
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw FxRateUnavailableException('HTTP ${response.statusCode}');
      }
      final json =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final rate = (json['rates'] as Map<String, dynamic>)[to];
      if (rate is! num || rate <= 0) {
        throw FxRateUnavailableException('nessun cambio per $to');
      }
      final published = DateTime.parse(json['date'] as String);
      return FetchedRate(
        rate: rate.toDouble(),
        rateDate: calendarDateUtc(published),
      );
    } on FxRateUnavailableException {
      rethrow;
    } catch (e) {
      // ClientException, tempo scaduto, JSON o tipi inattesi.
      throw FxRateUnavailableException('$e');
    }
  }

  static String _isoDay(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';
}

/// Cambi di mercato di Currency API (github.com/fawazahmed0/exchange-api,
/// licenza CC0): più di 200 valute, per le coppie che la BCE non pubblica.
/// Nella richiesta vanno solo il codice della valuta di partenza e la data.
/// Ha due indirizzi: se il primo non risponde si prova il secondo.
class CurrencyApiSource implements FxRateSource {
  CurrencyApiSource(
    this._client, {
    this.timeout = const Duration(seconds: 5),
    DateTime Function() now = DateTime.now,
  }) : _clock = now;

  final http.Client _client;

  /// Tempo massimo per ciascun indirizzo.
  final Duration timeout;

  /// Primo giorno con i cambi nello storico del servizio.
  static final historyStart = DateTime.utc(2024, 3, 2);
  final DateTime Function() _clock;

  @override
  Future<FetchedRate> fetch({
    required String from,
    required String to,
    required DateTime date,
  }) async {
    // Il cambio di oggi può non essere ancora pubblicato: come con
    // Frankfurter, per oggi e il futuro si chiede l'ultimo.
    // Lo storico parte dal 2 marzo 2024: prima si usa quel giorno, il più
    // vicino che c'è (altrimenti il servizio risponde sempre 404).
    var day = calendarDateUtc(date);
    if (day.isBefore(historyStart)) day = historyStart;
    final today = calendarDateUtc(_clock());
    final version = day.isBefore(today)
        ? FrankfurterSource._isoDay(day)
        : 'latest';
    final code = from.toLowerCase();
    final urls = [
      Uri.parse(
        'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@$version'
        '/v1/currencies/$code.json',
      ),
      Uri.parse(
        'https://$version.currency-api.pages.dev/v1/currencies/$code.json',
      ),
    ];
    Object? lastError;
    for (final url in urls) {
      try {
        return await _fetchFrom(url, from: code, to: to.toLowerCase());
      } on FxRateUnavailableException catch (e) {
        lastError = e;
      }
    }
    throw FxRateUnavailableException('$lastError');
  }

  Future<FetchedRate> _fetchFrom(
    Uri url, {
    required String from,
    required String to,
  }) async {
    try {
      final response = await _client
          .get(url, headers: {'User-Agent': appUserAgent})
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw FxRateUnavailableException('HTTP ${response.statusCode}');
      }
      final json =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final rate = (json[from] as Map<String, dynamic>)[to];
      if (rate is! num || rate <= 0) {
        throw FxRateUnavailableException('nessun cambio per $to');
      }
      final published = DateTime.parse(json['date'] as String);
      return FetchedRate(
        rate: rate.toDouble(),
        rateDate: calendarDateUtc(published),
      );
    } on FxRateUnavailableException {
      rethrow;
    } catch (e) {
      // ClientException, tempo scaduto, JSON o tipi inattesi.
      throw FxRateUnavailableException('$e');
    }
  }
}

/// Fonte dei cambi BCE.
final fxRateSourceProvider = Provider<FxRateSource>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return FrankfurterSource(client);
});

/// Fonte dei cambi di mercato, per le valute che la BCE non pubblica.
final marketRateSourceProvider = Provider<FxRateSource>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return CurrencyApiSource(client);
});
