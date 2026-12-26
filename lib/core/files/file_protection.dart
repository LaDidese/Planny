import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Canale verso il codice Swift dell'app (ios/Runner/AppDelegate.swift),
/// come una chiamata a una funzione del driver in C.
const _channel = MethodChannel('planny/file_protection');

/// Rende [path] leggibile solo mentre il telefono è sbloccato (classe di
/// protezione "Complete" di iOS). Se è una cartella vale anche per tutto
/// quello che contiene, e i file creati dopo dentro la cartella la ereditano.
///
/// Su altri sistemi, e nei test, non fa nulla. Un errore non blocca mai il
/// salvataggio: il file resta con la protezione normale di iOS.
Future<void> protectFile(String path) async {
  if (kIsWeb || !Platform.isIOS) return;
  try {
    await _channel.invokeMethod<void>('protect', path);
  } on Exception catch (e) {
    debugPrint('Protezione file non applicata: $e');
  }
}
