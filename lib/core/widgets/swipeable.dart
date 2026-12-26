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
  }) : super(key: key);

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
    return ClipRRect(
      borderRadius: radius,
      child: Dismissible(
        key: key!,
        direction: switch ((start, end)) {
          (null, _) => DismissDirection.endToStart,
          (_, null) => DismissDirection.startToEnd,
          _ => DismissDirection.horizontal,
        },
        background: start == null
            ? null
            : _SwipeBackground(
                action: start,
                alignment: AlignmentDirectional.centerStart,
              ),
        secondaryBackground: end == null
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
      ),
    );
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
