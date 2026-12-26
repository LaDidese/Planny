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
class Swipeable extends StatefulWidget {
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
  State<Swipeable> createState() => _SwipeableState();
}

class _SwipeableState extends State<Swipeable> {
  /// Verso dove si sta trascinando; null a riposo.
  final _dragging = ValueNotifier<DismissDirection?>(null);

  @override
  void dispose() {
    _dragging.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final block = ListBlockItemScope.maybeOf(context);
    final radius = block?.borderRadius ?? widget.borderRadius;
    final start = widget.start;
    final end = widget.end;
    final dismissible = Dismissible(
      key: widget.key!,
      direction: switch ((start, end)) {
        (null, _) => DismissDirection.endToStart,
        (_, null) => DismissDirection.startToEnd,
        _ => DismissDirection.horizontal,
      },
      // Lo sfondo non lo disegna Dismissible: colorerebbe solo la striscia
      // scoperta, rettangolare, e sotto gli angoli tondi del riquadro che
      // scorre si vedrebbe il bianco della pagina. Lo disegniamo sotto
      // tutto il riquadro (qui sotto, nello Stack).
      onUpdate: (details) =>
          _dragging.value = details.progress == 0 ? null : details.direction,
      confirmDismiss: widget.confirmDismiss,
      onDismissed: widget.onDismissed,
      // Nel blocco il riquadro (colore e angoli) scorre con il contenuto.
      child: block == null
          ? widget.child
          : Material(
              color: block.color,
              shape: RoundedRectangleBorder(borderRadius: radius),
              child: widget.child,
            ),
    );
    final swipe = Stack(
      children: [
        Positioned.fill(
          child: ValueListenableBuilder<DismissDirection?>(
            valueListenable: _dragging,
            builder: (context, direction, _) {
              final action = switch (direction) {
                DismissDirection.startToEnd => start,
                DismissDirection.endToStart => end,
                _ => null,
              };
              if (action == null) return const SizedBox.shrink();
              return _SwipeBackground(
                key: const ValueKey('swipe-background'),
                action: action,
                alignment: direction == DismissDirection.startToEnd
                    ? AlignmentDirectional.centerStart
                    : AlignmentDirectional.centerEnd,
              );
            },
          ),
        ),
        dismissible,
      ],
    );
    // Nel blocco ritaglia già il suo Material, con gli stessi angoli: un
    // secondo ritaglio lascerebbe un alone del colore del blocco. Senza
    // angoli non serve ritagliare.
    if (block != null || radius == BorderRadius.zero) return swipe;
    return ClipRRect(borderRadius: radius, child: swipe);
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    super.key,
    required this.action,
    required this.alignment,
  });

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
