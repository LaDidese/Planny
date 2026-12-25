import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Misure del layout adattivo (iPad), come i `#define` in C: un solo punto
/// da cambiare. Regole in docs/design/linee-guida.md §1.
abstract final class AppLayout {
  /// Da questa larghezza della finestra in su (finestra "media" di M3)
  /// dentro un viaggio c'è la barra laterale al posto di quella in basso.
  static const double mediumWidth = 600;

  /// Larghezza massima del contenuto di una schermata, margini compresi.
  static const double maxContentWidth = 840;

  /// Larghezza massima del messaggio in basso (SnackBar) su iPad: il
  /// valore più grande di Material 3 per le finestre larghe.
  static const double maxSnackBarWidth = 672;

  /// Vero su iPad e nelle finestre larghe almeno [mediumWidth].
  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= mediumWidth;

  /// Margine da aggiungere a ogni lato perché il contenuto, in uno spazio
  /// largo [availableWidth], non superi [maxContentWidth]: 0 su telefono.
  static double sideInset(double availableWidth) =>
      math.max(0, (availableWidth - maxContentWidth) / 2);

  /// Posizione del pulsante principale (FAB) da passare a ogni `Scaffold`
  /// che ne ha uno: in basso a destra come sempre, ma su iPad dentro la
  /// colonna da [maxContentWidth] invece che nell'angolo dello schermo.
  static const FloatingActionButtonLocation fabLocation = _ContentFabLocation();
}

/// Come `FloatingActionButtonLocation.endFloat`, spostato verso sinistra di
/// [AppLayout.sideInset]: 0 su telefono, quindi lì non cambia niente.
class _ContentFabLocation extends StandardFabLocation
    with FabEndOffsetX, FabFloatOffsetY {
  const _ContentFabLocation();

  @override
  double getOffsetX(
    ScaffoldPrelayoutGeometry scaffoldGeometry,
    double adjustment,
  ) {
    final side = AppLayout.sideInset(scaffoldGeometry.scaffoldSize.width);
    final x = super.getOffsetX(scaffoldGeometry, adjustment);
    // "In fondo" è a destra in italiano, a sinistra nelle lingue che si
    // scrivono da destra: ci si sposta sempre verso il centro.
    return scaffoldGeometry.textDirection == TextDirection.rtl
        ? x + side
        : x - side;
  }
}

/// Limita [child] a [AppLayout.maxContentWidth], in alto e al centro.
///
/// Per ciò che **non scorre** (barre di pulsanti, intestazioni). Non disegna
/// sfondi: ai lati si vede lo sfondo della schermata. Non va usato attorno a
/// un elenco, perché lo scorrimento funzionerebbe solo nella colonna: per
/// gli elenchi c'è [ContentInsets].
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppLayout.maxContentWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

/// Per un elenco che scorre: misura lo spazio disponibile e passa a
/// [builder] il margine `side` da aggiungere a sinistra e a destra del
/// `padding` dell'elenco ([AppLayout.sideInset]).
///
/// L'elenco resta largo quanto lo spazio, quindi si scorre anche toccando i
/// lati vuoti; è il contenuto a stare nella colonna centrale.
class ContentInsets extends StatelessWidget {
  const ContentInsets({super.key, required this.builder});

  final Widget Function(BuildContext context, double side) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) =>
          builder(context, AppLayout.sideInset(constraints.maxWidth)),
    );
  }
}
