import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Indirizzo dell'emulatore di Firestore (es. `127.0.0.1:8080`), impostato da
/// `firebase emulators:exec`. Senza, i test delle regole si saltano.
String? get emulatorHost => Platform.environment['FIRESTORE_EMULATOR_HOST'];

/// Progetto finto dell'emulatore: il prefisso `demo-` non tocca mai Firebase.
const kRulesProjectId = 'demo-planny';

/// Client REST verso l'emulatore di Firestore, solo per i test delle regole.
///
/// Ogni metodo restituisce lo status HTTP: 200 permesso, 403 negato dalle
/// regole. Un client con `uid` null non manda credenziali (utente senza
/// account).
class RulesClient {
  RulesClient(this.uid, {String? host, http.Client? httpClient})
    : _host = host ?? emulatorHost!,
      _http = httpClient ?? http.Client();

  final String? uid;
  final String _host;
  final http.Client _http;

  String get _root => 'projects/$kRulesProjectId/databases/(default)/documents';
  String get _base => 'http://$_host/v1/$_root';

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (uid != null) 'Authorization': 'Bearer ${unsignedToken(uid!)}',
  };

  Future<int> get(String path) async => (await _http.get(
    Uri.parse('$_base/$path'),
    headers: _headers,
  )).statusCode;

  /// Elenca una raccolta (`list` nelle regole).
  Future<int> list(String collectionPath) async => (await _http.get(
    Uri.parse('$_base/$collectionPath'),
    headers: _headers,
  )).statusCode;

  /// Query "collection group" su `members` con `uid == memberUid`.
  Future<int> queryMembersByUid(String memberUid) async {
    final body = {
      'structuredQuery': {
        'from': [
          {'collectionId': 'members', 'allDescendants': true},
        ],
        'where': {
          'fieldFilter': {
            'field': {'fieldPath': 'uid'},
            'op': 'EQUAL',
            'value': encodeValue(memberUid),
          },
        },
      },
    };
    final response = await _http.post(
      Uri.parse('$_base:runQuery'),
      headers: _headers,
      body: jsonEncode(body),
    );
    return response.statusCode;
  }

  /// Scrive il documento intero (come `set` senza merge): crea o sostituisce.
  Future<int> set(String path, Map<String, Object?> fields) async =>
      (await _http.patch(
        Uri.parse('$_base/$path'),
        headers: _headers,
        body: jsonEncode({'fields': encodeFields(fields)}),
      )).statusCode;

  /// Cambia solo i campi indicati di un documento che esiste già.
  Future<int> update(String path, Map<String, Object?> fields) async {
    final mask = fields.keys
        .map((k) => 'updateMask.fieldPaths=${Uri.encodeQueryComponent(k)}')
        .join('&');
    final response = await _http.patch(
      Uri.parse('$_base/$path?currentDocument.exists=true&$mask'),
      headers: _headers,
      body: jsonEncode({'fields': encodeFields(fields)}),
    );
    return response.statusCode;
  }

  Future<int> delete(String path) async => (await _http.delete(
    Uri.parse('$_base/$path'),
    headers: _headers,
  )).statusCode;

  /// Più scritture intere (`set`) in un solo batch atomico.
  Future<int> commit(Map<String, Map<String, Object?>> writes) async {
    final body = {
      'writes': [
        for (final entry in writes.entries)
          {
            'update': {
              'name': '$_root/${entry.key}',
              'fields': encodeFields(entry.value),
            },
          },
      ],
    };
    final response = await _http.post(
      Uri.parse('$_base:commit'),
      headers: _headers,
      body: jsonEncode(body),
    );
    return response.statusCode;
  }

  /// Più cancellazioni in un solo batch atomico.
  Future<int> commitDeletes(List<String> paths) async {
    final response = await _http.post(
      Uri.parse('$_base:commit'),
      headers: _headers,
      body: jsonEncode({
        'writes': [
          for (final path in paths) {'delete': '$_root/$path'},
        ],
      }),
    );
    return response.statusCode;
  }

  /// Scrive scavalcando le regole (`Bearer owner` dell'emulatore).
  Future<void> seed(String path, Map<String, Object?> fields) async {
    final response = await _http.patch(
      Uri.parse('$_base/$path'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer owner',
      },
      body: jsonEncode({'fields': encodeFields(fields)}),
    );
    if (response.statusCode != 200) {
      throw StateError('seed $path: ${response.statusCode} ${response.body}');
    }
  }

  /// Svuota il database dell'emulatore.
  Future<void> reset() async {
    final response = await _http.delete(
      Uri.parse('http://$_host/emulator/v1/$_root'),
    );
    if (response.statusCode != 200) {
      throw StateError('reset: ${response.statusCode} ${response.body}');
    }
  }

  void close() => _http.close();
}

/// JWT non firmato (`alg: none`) che l'emulatore accetta come utente `uid`.
String unsignedToken(String uid) {
  String part(Map<String, Object?> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final header = part({'alg': 'none', 'typ': 'JWT'});
  final payload = part({
    'iss': 'https://securetoken.google.com/$kRulesProjectId',
    'aud': kRulesProjectId,
    'auth_time': now,
    'iat': now,
    'exp': now + 3600,
    'sub': uid,
    'user_id': uid,
    'firebase': {'sign_in_provider': 'password', 'identities': {}},
  });
  return '$header.$payload.';
}

Map<String, Object?> encodeFields(Map<String, Object?> fields) => {
  for (final entry in fields.entries) entry.key: encodeValue(entry.value),
};

/// Valore Dart → valore REST di Firestore (date come `Timestamp`).
Map<String, Object?> encodeValue(Object? value) => switch (value) {
  null => {'nullValue': null},
  bool b => {'booleanValue': b},
  int i => {'integerValue': '$i'},
  double d => {'doubleValue': d},
  String s => {'stringValue': s},
  DateTime t => {'timestampValue': t.toUtc().toIso8601String()},
  _ => throw ArgumentError('Tipo non gestito: ${value.runtimeType}'),
};
