import 'package:material_ui/material_ui.dart';

/// Una scheda della [AppNavigationBar].
class AppNavigationDestination {
  const AppNavigationDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
  });

  /// Icona contornata (scheda non attiva).
  final IconData icon;

  /// Icona piena per la scheda attiva; se manca si usa [icon].
  final IconData? selectedIcon;

  final String label;
}

/// Barra in basso della variante B (M3 Expressive).
///
/// La scheda attiva sta su una pillola `primary`, più larga, con icona ed
/// etichetta affiancate; le altre hanno l'icona e sotto un'etichetta
/// piccola. Sfondo `surfaceContainer`, alta 72 più lo spazio dell'indicatore
/// Home. Il `NavigationBar` di Material non permette l'etichetta accanto
/// all'icona, per questo è un widget nostro, con la stessa semantica: ogni
/// scheda è un pulsante, e quella attiva è "selezionata" per VoiceOver,
/// che legge anche "scheda 2 di 5".
class AppNavigationBar extends StatefulWidget {
  const AppNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final List<AppNavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  State<AppNavigationBar> createState() => _AppNavigationBarState();
}

/// Cambiando scheda la pillola **scivola** dalla vecchia alla nuova
/// (`Durations.medium4`, `Curves.easeInOutCubicEmphasized`): le larghezze
/// delle schede cambiano insieme, e icona ed etichetta passano da sotto a
/// accanto con una dissolvenza. Con "Riduci movimento" cambia subito.
class _AppNavigationBarState extends State<AppNavigationBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1,
    duration: Durations.medium4,
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOutCubicEmphasized,
  );

  /// La scheda da cui parte la pillola.
  late int _from = widget.selectedIndex;
  bool _reduceMotion = false;

  @override
  void didUpdateWidget(AppNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _from = oldWidget.selectedIndex;
      if (_reduceMotion) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Quanto la scheda [i] è "attiva" a questo punto del passaggio (0–1).
  double _selection(int i, double t) {
    final to = widget.selectedIndex;
    if (_from == to) return i == to ? 1 : 0;
    if (i == to) return t;
    if (i == _from) return 1 - t;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    final colors = Theme.of(context).colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final destinations = widget.destinations;
    return Material(
      color: colors.surfaceContainer,
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: LayoutBuilder(
              builder: (context, constraints) => AnimatedBuilder(
                animation: _progress,
                builder: (context, _) {
                  final t = _progress.value;
                  // La scheda attiva è larga una volta e mezza le altre
                  // (3 contro 2); durante il passaggio le larghezze si
                  // scambiano poco a poco. La somma resta la stessa.
                  final total = 3.0 + 2.0 * (destinations.length - 1);
                  final widths = [
                    for (var i = 0; i < destinations.length; i++)
                      constraints.maxWidth * (2 + _selection(i, t)) / total,
                  ];
                  double startOf(int i) =>
                      widths.take(i).fold(0.0, (sum, w) => sum + w);
                  // La pillola: da sotto la vecchia scheda a sotto la nuova
                  // (2 di margine ai lati, come il contenuto della scheda).
                  Rect pillOf(int i) =>
                      Rect.fromLTWH(startOf(i) + 2, 0, widths[i] - 4, 48);
                  final pill = Rect.lerp(
                    pillOf(_from),
                    pillOf(widget.selectedIndex),
                    _from == widget.selectedIndex ? 1 : t,
                  )!;
                  return Stack(
                    fit: StackFit.passthrough,
                    children: [
                      Positioned(
                        left: pill.left,
                        width: pill.width,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: SizedBox(
                            height: 48,
                            width: pill.width,
                            child: DecoratedBox(
                              key: const ValueKey('app-navigation-bar-pill'),
                              decoration: ShapeDecoration(
                                color: colors.primary,
                                shape: const StadiumBorder(),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < destinations.length; i++)
                            SizedBox(
                              width: widths[i],
                              child: _Tab(
                                destination: destinations[i],
                                selected: i == widget.selectedIndex,
                                selection: _selection(i, t),
                                tabHint: localizations.tabLabel(
                                  tabIndex: i + 1,
                                  tabCount: destinations.length,
                                ),
                                onTap: () => widget.onDestinationSelected(i),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.destination,
    required this.selected,
    required this.selection,
    required this.tabHint,
    required this.onTap,
  });

  final AppNavigationDestination destination;
  final bool selected;

  /// 1 = attiva (icona ed etichetta affiancate sulla pillola), 0 = non
  /// attiva; nel mezzo durante il passaggio.
  final double selection;
  final String tabHint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;

    // Le etichette non vanno mai a capo né escono: con il testo grande
    // si rimpiccioliscono quanto basta (FittedBox).
    Widget label(TextStyle style) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(destination.label, maxLines: 1, style: style),
    );

    final active = SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              destination.selectedIcon ?? destination.icon,
              size: 22,
              color: colors.onPrimary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: label(
                text.labelLarge!.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final inactive = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(destination.icon, size: 24, color: colors.onSurfaceVariant),
        const SizedBox(height: 2),
        label(text.labelMedium!.copyWith(color: colors.onSurfaceVariant)),
      ],
    );

    // A riposo una sola disposizione. Nel passaggio la vecchia sfuma nella
    // prima metà e la nuova compare nella seconda (come il fade through).
    final Widget content;
    if (selection >= 1) {
      content = active;
    } else if (selection <= 0) {
      content = inactive;
    } else {
      content = Stack(
        alignment: Alignment.center,
        children: [
          ExcludeSemantics(
            excluding: selected,
            child: Opacity(
              opacity: (1 - 2 * selection).clamp(0, 1),
              child: inactive,
            ),
          ),
          ExcludeSemantics(
            excluding: !selected,
            child: Opacity(
              opacity: (2 * selection - 1).clamp(0, 1),
              child: active,
            ),
          ),
        ],
      );
    }

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      hint: tabHint,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            // heightFactor 1: alta quanto il contenuto (lo Scaffold lascia
            // alla barra in basso tutta l'altezza dello schermo).
            child: Center(
              heightFactor: 1,
              child: SizedBox(width: double.infinity, child: content),
            ),
          ),
        ),
      ),
    );
  }
}
