import 'package:material_ui/material_ui.dart';

/// Le schede della barra in basso con il passaggio "fade through" di
/// Material 3: la scheda uscente sfuma (primi 90 ms), poi l'entrante
/// compare crescendo da 0,92 a 1 (altri 210 ms).
///
/// Tutte le schede restano montate, come in un `IndexedStack`: ognuna tiene
/// la sua pila di pagine e la posizione nell'elenco. Con "Riduci movimento"
/// c'è solo una dissolvenza breve.
class FadeThroughBranches extends StatefulWidget {
  const FadeThroughBranches({
    super.key,
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  State<FadeThroughBranches> createState() => _FadeThroughBranchesState();
}

class _FadeThroughBranchesState extends State<FadeThroughBranches>
    with SingleTickerProviderStateMixin {
  /// 0 → 1 durante il passaggio; a riposo vale 1.
  late final AnimationController _controller =
      AnimationController(vsync: this, value: 1)..addStatusListener((status) {
        if (status == AnimationStatus.completed && _previous != null) {
          setState(() => _previous = null);
        }
      });

  /// La scheda che sta sparendo; null a riposo.
  int? _previous;

  /// Letto nel build: in didUpdateWidget serve sapere se animare.
  bool _reduceMotion = false;

  // Fade through di M3: 300 ms (Durations.medium2), uscita nel primo 30 %.
  late final Animation<double> _outOpacity = Tween<double>(begin: 1, end: 0)
      .animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(0, 0.3, curve: Easing.standardAccelerate),
        ),
      );
  late final Animation<double> _inOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.3, 1, curve: Easing.standardDecelerate),
  );
  late final Animation<double> _inScale = Tween<double>(
    begin: 0.92,
    end: 1,
  ).animate(_inOpacity);

  // "Riduci movimento": solo dissolvenza incrociata, senza scala.
  late final Animation<double> _reducedIn = CurvedAnimation(
    parent: _controller,
    curve: Easing.standard,
  );
  late final Animation<double> _reducedOut = ReverseAnimation(_reducedIn);

  static const Animation<double> _one = AlwaysStoppedAnimation<double>(1);

  @override
  void didUpdateWidget(FadeThroughBranches oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _previous = oldWidget.currentIndex;
      _controller.duration = _reduceMotion
          ? Durations.short2
          : Durations.medium2;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    final current = widget.currentIndex;
    final previous = _previous;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          // Sempre la stessa catena di widget intorno a ogni scheda: se
          // cambiasse, Flutter rifarebbe la scheda e ne perderebbe lo stato.
          KeyedSubtree(
            key: ValueKey(i),
            child: Offstage(
              offstage: i != current && i != previous,
              child: TickerMode(
                enabled: i == current,
                // Solo la scheda visibile partecipa alle animazioni tra le
                // pagine: i pulsanti "Nuovo…" delle altre hanno lo stesso
                // "Hero" e Flutter si fermerebbe con un errore.
                child: HeroMode(
                  enabled: i == current,
                  child: IgnorePointer(
                    ignoring: i != current,
                    child: ExcludeSemantics(
                      excluding: i != current,
                      child: FadeTransition(
                        opacity: i == previous
                            ? (_reduceMotion ? _reducedOut : _outOpacity)
                            : i == current && previous != null
                            ? (_reduceMotion ? _reducedIn : _inOpacity)
                            : _one,
                        child: ScaleTransition(
                          scale:
                              i == current && previous != null && !_reduceMotion
                              ? _inScale
                              : _one,
                          child: widget.children[i],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
