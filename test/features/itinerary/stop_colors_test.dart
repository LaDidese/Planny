import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/itinerary/ui/stop_colors.dart';

void main() {
  final colors = ColorScheme.fromSeed(seedColor: Colors.teal);
  final now = DateTime.utc(2027);

  Stop stop(String id, int arrival) => Stop(
    id: id,
    tripId: 't',
    name: id,
    arrivalDate: DateTime.utc(2027, 5, arrival),
    departureDate: DateTime.utc(2027, 5, arrival + 1),
    notes: '',
    createdAt: now,
    updatedAt: now,
  );

  test('il colore dipende dalla posizione nell\'elenco completo', () {
    // Pisa può essere fuori dalle date del viaggio: conta lo stesso,
    // così Firenze ha lo stesso colore in Tappe e in Itinerario.
    final stops = [stop('Pisa', 10), stop('Firenze', 13)];
    expect(stopColorIn(colors, stops[0], stops), colors.primary);
    expect(stopColorIn(colors, stops[1], stops), colors.secondary);
  });

  test('senza tappa: grigio', () {
    expect(stopColorIn(colors, null, const []), colors.outline);
    expect(onStopColorIn(colors, null, const []), colors.surface);
  });

  test('il testo sopra il colore è la coppia M3 dello stesso ruolo', () {
    final stops = [stop('A', 1), stop('B', 3), stop('C', 5), stop('D', 7)];
    expect(onStopColorIn(colors, stops[0], stops), colors.onPrimary);
    expect(onStopColorIn(colors, stops[1], stops), colors.onSecondary);
    expect(onStopColorIn(colors, stops[2], stops), colors.onTertiary);
    // A rotazione, come il colore.
    expect(onStopColorIn(colors, stops[3], stops), colors.onPrimary);
  });

  // In tutti i temi dell'app (anche scuro e ad alto contrasto) il numero
  // sopra il colore della tappa si legge: almeno 4.5:1.
  for (final (name, theme) in [
    ('chiaro', AppTheme.light),
    ('scuro', AppTheme.dark),
    ('chiaro, alto contrasto', AppTheme.highContrastLight),
    ('scuro, alto contrasto', AppTheme.highContrastDark),
  ]) {
    test('tema $name: testo leggibile su ogni colore di tappa', () {
      final c = theme.colorScheme;
      // Solo le tappe vere: il grigio "senza tappa" non porta testo.
      for (final index in [0, 1, 2]) {
        final ratio = _contrast(stopColor(c, index), onStopColor(c, index));
        expect(ratio, greaterThanOrEqualTo(4.5), reason: 'tappa $index');
      }
    });
  }
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
