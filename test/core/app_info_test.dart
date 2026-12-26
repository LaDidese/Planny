import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/app_info.dart';

void main() {
  test('la versione del User-Agent è quella di pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([^+\s]+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(appVersion, version);
    expect(appUserAgent, 'Planny/$version (app di viaggio)');
  });
}
