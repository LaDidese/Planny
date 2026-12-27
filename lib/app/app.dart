import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/router.dart';
import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/sync/sync_providers.dart';
import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/features/account/ui/welcome_screen.dart';
import 'package:tplanner/features/expenses/data/expense_providers.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Il widget radice dell'app: tema, lingue e router.
///
/// All'avvio e ogni volta che l'app torna in primo piano riprova ad
/// aggiornare i cambi provvisori delle spese (salvati senza rete) e invia
/// le modifiche in attesa della sincronizzazione. Tiene acceso il
/// sincronizzatore dell'account per tutta la vita dell'app.
class TPlannerApp extends ConsumerStatefulWidget {
  const TPlannerApp({super.key});

  @override
  ConsumerState<TPlannerApp> createState() => _TPlannerAppState();
}

class _TPlannerAppState extends ConsumerState<TPlannerApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateRates());
    // Crea (e ricrea al cambio di account) il sincronizzatore e lo tiene
    // vivo; da solo si avvia, ascolta e invia.
    ref.listenManual(syncEngineProvider, (_, _) {}, fireImmediately: true);
  }

  void _onResume() {
    _updateRates();
    _pushPending();
  }

  /// Di nuovo in primo piano: la rete forse è tornata, si invia subito.
  void _pushPending() {
    if (!mounted) return;
    final engine = ref.read(syncEngineProvider);
    if (engine == null) return;
    unawaited(
      engine.pushPending().then<void>(
        (_) {},
        onError: (Object e) => debugPrint('Sincronizzazione: $e'),
      ),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _updateRates() {
    if (!mounted) return;
    ref.read(provisionalRateUpdaterProvider).run();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,

      // Tema chiaro e scuro: segue l'impostazione del telefono.
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      // Con "Aumenta contrasto" attivo Flutter sceglie da solo questi.
      highContrastTheme: AppTheme.highContrastLight,
      highContrastDarkTheme: AppTheme.highContrastDark,

      // Lingue: i nostri testi (AppLocalizations) più quelli dei widget
      // di sistema (pulsanti "Annulla", calendario, ecc.).
      // `...` "srotola" una lista dentro un'altra.
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,

      routerConfig: appRouter,

      // Su iPad il messaggio in basso (SnackBar) compare nello Scaffold più
      // esterno, che comprende la barra laterale: senza un limite sarebbe
      // largo quanto tutta la finestra. Qui sotto il tema è già quello
      // giusto (chiaro, scuro o ad alto contrasto).
      // Alla prima apertura, al posto dell'app, la schermata iniziale.
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        child = WelcomeGate(child: child);
        if (!AppLayout.isWide(context)) return child;
        final theme = Theme.of(context);
        return Theme(
          data: theme.copyWith(
            snackBarTheme: theme.snackBarTheme.copyWith(
              width: AppLayout.maxSnackBarWidth,
            ),
          ),
          child: child,
        );
      },
    );
  }
}
