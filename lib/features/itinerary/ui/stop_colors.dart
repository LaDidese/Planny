import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/database/app_database.dart';

/// Colore di una tappa, dalla sua posizione nell'elenco (a rotazione).
///
/// Lo usano la barra della copertura (Tappe) e i gruppi dell'Itinerario,
/// così la stessa tappa ha lo stesso colore ovunque.
/// [index] negativo o null = giorni senza tappa (grigio).
Color stopColor(ColorScheme colors, int? index) => _pairOf(colors, index).$1;

/// Colore del testo o dell'icona sopra [stopColor]: la coppia M3 dello
/// stesso ruolo (`onPrimary` sopra `primary`…), così il contrasto resta
/// giusto in chiaro, in scuro e con l'alto contrasto.
Color onStopColor(ColorScheme colors, int? index) => _pairOf(colors, index).$2;

/// Le coppie (colore, testo sopra) a rotazione. Senza tappa: `outline`,
/// che non ha un ruolo "on"; sopra si usa `surface`, il colore dello
/// sfondo. Oggi il grigio non porta mai testo (numeri e schede esistono
/// solo per le tappe vere): se servisse, in chiaro il contrasto è circa
/// 4.3:1, sotto il 4.5:1 del testo normale.
(Color, Color) _pairOf(ColorScheme colors, int? index) {
  if (index == null || index < 0) return (colors.outline, colors.surface);
  final pairs = [
    (colors.primary, colors.onPrimary),
    (colors.secondary, colors.onSecondary),
    (colors.tertiary, colors.onTertiary),
  ];
  return pairs[index % pairs.length];
}

/// Colore della tappa [stop], dalla sua posizione in [stops]: l'elenco
/// completo delle tappe del viaggio, in ordine di arrivo.
///
/// Tappe e Itinerario usano tutti e due l'elenco completo, così una tappa
/// fuori dalle date del viaggio (che nell'Itinerario non ha giorni) non
/// sposta i colori delle altre. [stop] null = senza tappa (grigio).
Color stopColorIn(ColorScheme colors, Stop? stop, List<Stop> stops) =>
    stopColor(colors, _indexIn(stop, stops));

/// Colore del testo sopra [stopColorIn], con le stesse regole.
Color onStopColorIn(ColorScheme colors, Stop? stop, List<Stop> stops) =>
    onStopColor(colors, _indexIn(stop, stops));

int? _indexIn(Stop? stop, List<Stop> stops) =>
    stop == null ? null : stops.indexOf(stop);
