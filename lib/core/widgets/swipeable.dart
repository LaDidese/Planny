import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/widgets/list_block.dart';

/// Un'azione che compare sotto una riga mentre la si fa scorrere.
class SwipeAction {
  const SwipeAction({
    required this.color,
    required this.iconColor,
    required this.icon,
  });

  final Color color;
  final Color iconColor;
  final IconData icon;
}

/// Riga che si fa scorrere (come le chat di WhatsApp).
///
/// **Regola dei dettagli:** scorre il riquadro intero, sfondo compreso, e
/// sotto compare il colore dell'azione con la stessa forma. Dentro un
/// [ListBlockItem] prende da lì forma e colore del riquadro; fuori (es. la
/// card in evidenza) usa [borderRadius] e muove [child] così com'è.
class Swipeable extends StatelessWidget {
  const Swipeable({
    required Key key,
    required this.child,
    this.start,
    this.end,
    this.confirmDismiss,
    this.onDismissed,
    this.borderRadius = BorderRadius.zero,
  }) : assert(start != null || end != null, 'Serve almeno un\'azione.'),
       super(key: key);

  final Widget child;

  /// Verso destra (da inizio a fine riga).
  final SwipeAction? start;

  /// Verso sinistra.
  final SwipeAction? end;

  final ConfirmDismissCallback? confirmDismiss;
  final DismissDirectionCallback? onDismissed;

  /// Angoli fuori da un blocco di lista.
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final block = ListBlockItemScope.maybeOf(context);
    final radius = block?.borderRadius ?? borderRadius;
    final start = this.start;
    final end = this.end;
    // Dismissible vuole `background` per la prima direzione: con la sola
    // azione verso sinistra lo sfondo va lì.
    final first = start ?? end!;
    final dismissible = Dismissible(
      key: key!,
      direction: switch ((start, end)) {
        (null, _) => DismissDirection.endToStart,
        (_, null) => DismissDirection.startToEnd,
        _ => DismissDirection.horizontal,
      },
      background: _SwipeBackground(
        action: first,
        alignment: start == null
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
      ),
      secondaryBackground: start == null || end == null
          ? null
          : _SwipeBackground(
              action: end,
              alignment: AlignmentDirectional.centerEnd,
            ),
      confirmDismiss: confirmDismiss,
      onDismissed: onDismissed,
      // Nel blocco il riquadro (colore e angoli) scorre con il contenuto:
      // il Material del blocco resta sotto, coperto dallo sfondo.
      child: block == null
          ? child
          : Material(
              color: block.color,
              shape: RoundedRectangleBorder(borderRadius: radius),
              child: child,
            ),
    );
    // Nel blocco ritaglia già il suo Material, con gli stessi angoli: un
    // secondo ritaglio lascerebbe un alone del colore del blocco. Senza
    // angoli non serve ritagliare.
    if (block != null || radius == BorderRadius.zero) return dismissible;
    return ClipRRect(borderRadius: radius, child: dismissible);
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({required this.action, required this.alignment});

  final SwipeAction action;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: action.color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Align(
          alignment: alignment,
          child: Icon(action.icon, color: action.iconColor),
        ),
      ),
    );
  }
}
