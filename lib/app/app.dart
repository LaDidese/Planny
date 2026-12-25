import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/router.dart';
import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Il widget radice dell'app: tema, lingue e router.
class TPlannerApp extends StatelessWidget {
  const TPlannerApp({super.key});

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
      builder: (context, child) {
        if (child == null || !AppLayout.isWide(context)) {
          return child ?? const SizedBox.shrink();
        }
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
