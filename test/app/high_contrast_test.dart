import 'dart:math' as math;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/app.dart';
import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';

/// Rapporto di contrasto WCAG tra due colori (da 1 a 21).
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('temi ad alto contrasto', () {
    for (final (name, normal, high) in [
      ('chiaro', AppTheme.light, AppTheme.highContrastLight),
      ('scuro', AppTheme.dark, AppTheme.highContrastDark),
    ]) {
      test('$name: stessa luminosità, testo più staccato dallo sfondo', () {
        final n = normal.colorScheme;
        final h = high.colorScheme;
        expect(h.brightness, n.brightness);
        // Il testo secondario e il colore d'accento si staccano di più.
        expect(
          _contrast(h.onSurfaceVariant, h.surface),
          greaterThan(_contrast(n.onSurfaceVariant, n.surface)),
        );
        expect(
          _contrast(h.primary, h.surface),
          greaterThan(_contrast(n.primary, n.surface)),
        );
        // Livello AAA (7:1) per il testo secondario.
        expect(_contrast(h.onSurfaceVariant, h.surface), greaterThan(7));
        // Font e forme restano quelli del tema normale.
        expect(high.textTheme.titleMedium?.fontFamily, AppTheme.fontFamily);
        expect(high.cardTheme.shape, normal.cardTheme.shape);
      });
    }
  });

  testWidgets('con "Aumenta contrasto" l\'app usa il tema ad alto contrasto', (
    tester,
  ) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(highContrast: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const TPlannerApp(),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }

    final context = tester.element(find.byType(Scaffold).first);
    expect(
      Theme.of(context).colorScheme.primary,
      AppTheme.highContrastLight.colorScheme.primary,
    );
    expect(
      AppTheme.highContrastLight.colorScheme.primary,
      isNot(AppTheme.light.colorScheme.primary),
    );

    await tester.pumpWidget(const SizedBox());
    final closing = db.close();
    await tester.pump(const Duration(seconds: 1));
    await closing;
  });
}
