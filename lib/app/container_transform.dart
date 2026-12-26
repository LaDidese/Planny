import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/theme.dart';

/// Il riquadro da cui nasce una pagina: posizione sullo schermo, angoli e
/// colore.
@immutable
class TransitionOrigin {
  const TransitionOrigin({
    required this.rect,
    required this.radius,
    required this.color,
    this.measure,
  });

  /// Dove stava il riquadro al tocco.
  final Rect rect;
  final BorderRadius radius;
  final Color color;

  /// Dove sta il riquadro adesso; null se non c'è più (es. il viaggio è
  /// stato eliminato o è passato in un'altra sezione). Chiudendo la pagina
  /// si richiude lì; se manca, la pagina sfuma.
  final Rect? Function()? measure;
}

/// Registro dei riquadri toccati, per chiave (es. `trip:<id>`).
///
/// Chi apre la pagina registra il riquadro subito prima di navigare; la
/// rotta lo prende una sola volta. Così un link diretto (o una pagina
/// ricostruita) non trova niente e usa la dissolvenza.
abstract final class TransitionOrigins {
  static final _origins = <String, TransitionOrigin>{};

  static void set(String key, TransitionOrigin origin) =>
      _origins[key] = origin;

  static TransitionOrigin? take(String key) => _origins.remove(key);

  static final _byPage = <LocalKey, TransitionOrigin?>{};

  /// Il riquadro della pagina [pageKey]: quello appena registrato per
  /// [key], altrimenti quello con cui la pagina è nata. go_router rifà la
  /// pagina a ogni cambio di indirizzo: così chiudendola si richiude nello
  /// stesso riquadro da cui si era aperta.
  static TransitionOrigin? forPage(LocalKey pageKey, String key) {
    final fresh = take(key);
    if (fresh != null || !_byPage.containsKey(pageKey)) {
      _byPage[pageKey] = fresh;
    }
    return _byPage[pageKey];
  }

  /// La pagina [pageKey] nata da [origin] si è chiusa: il registro dimentica
  /// il suo riquadro, ma solo se è ancora quello (una pagina nuova con la
  /// stessa chiave può già averne uno suo).
  static void forget(LocalKey pageKey, TransitionOrigin? origin) {
    if (identical(_byPage[pageKey], origin)) _byPage.remove(pageKey);
  }
}

/// Quando la pagina si chiude, il registro dimentica il suo riquadro.
class _ForgetOrigin extends StatefulWidget {
  const _ForgetOrigin({
    required this.pageKey,
    required this.origin,
    required this.child,
  });

  final LocalKey pageKey;
  final TransitionOrigin? origin;
  final Widget child;

  @override
  State<_ForgetOrigin> createState() => _ForgetOriginState();
}

class _ForgetOriginState extends State<_ForgetOrigin> {
  @override
  void dispose() {
    TransitionOrigins.forget(widget.pageKey, widget.origin);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Chiave del riquadro da cui si apre il viaggio [tripId].
String tripOriginKey(String tripId) => 'trip:$tripId';

/// Chiave del riquadro da cui si apre il modulo all'indirizzo [path].
String fabOriginKey(String path) => 'fab:${Uri.parse(path).path}';

/// Registra il pulsante "Nuovo…" di [fabContext] (il contesto del pulsante
/// stesso, es. da un `Builder`) come riquadro da cui nasce il modulo
/// all'indirizzo [location]: angoli e colore dal tema dei pulsanti.
void setFabOrigin(BuildContext fabContext, String location) {
  final theme = Theme.of(fabContext);
  TransitionOrigins.set(
    fabOriginKey(location),
    originOf(
      fabContext,
      radius: const BorderRadius.all(Radius.circular(AppShapes.fab)),
      color:
          theme.floatingActionButtonTheme.backgroundColor ??
          theme.colorScheme.primaryContainer,
    ),
  );
}

/// Rotta di un modulo: se si apre dal pulsante "Nuovo…" nasce da lì
/// (container transform); aperto in un altro modo resta la pagina di
/// sempre, con lo scorrimento di iOS.
GoRouterPageBuilder fabForm(GoRouterWidgetBuilder builder) => (context, state) {
  final child = builder(context, state);
  final origin = TransitionOrigins.forPage(
    state.pageKey,
    fabOriginKey(state.uri.path),
  );
  if (origin == null) {
    return MaterialPage<void>(key: state.pageKey, child: child);
  }
  return containerTransformPage<void>(
    key: state.pageKey,
    origin: origin,
    reduceMotion: MediaQuery.disableAnimationsOf(context),
    child: child,
  );
};

/// Il riquadro di [context] (il suo widget) sullo schermo.
TransitionOrigin originOf(
  BuildContext context, {
  required BorderRadius radius,
  required Color color,
}) {
  Rect? measure() {
    if (!context.mounted) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  return TransitionOrigin(
    rect: measure()!,
    radius: radius,
    color: color,
    measure: measure,
  );
}

/// Pagina con il "container transform" di Material 3: nasce da [origin] e
/// si allarga a tutta la finestra (angoli da quelli del riquadro a 0, colore
/// dal suo a `surface`); chiudendo si richiude nello stesso riquadro.
///
/// Senza [origin], o con "Riduci movimento" ([reduceMotion]), entra con una
/// dissolvenza breve. Niente gesto dal bordo: si torna con il pulsante.
Page<T> containerTransformPage<T>({
  required LocalKey key,
  required Widget child,
  TransitionOrigin? origin,
  bool reduceMotion = false,
}) {
  final animated = origin != null && !reduceMotion;
  final duration = animated ? Durations.long2 : Durations.short2;
  return CustomTransitionPage<T>(
    key: key,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    child: _ForgetOrigin(pageKey: key, origin: origin, child: child),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (!animated) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Easing.standard),
          child: child,
        );
      }
      return _ContainerTransform(
        animation: animation,
        origin: origin,
        child: child,
      );
    },
  );
}

class _ContainerTransform extends StatelessWidget {
  const _ContainerTransform({
    required this.animation,
    required this.origin,
    required this.child,
  });

  final Animation<double> animation;
  final TransitionOrigin origin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final progress = CurvedAnimation(
      parent: animation,
      curve: Curves.easeInOutCubicEmphasized,
    );
    // Il contenuto della pagina compare nella seconda metà.
    final content = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.4, 1, curve: Easing.standard),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final full = Offset.zero & constraints.biggest;
        return AnimatedBuilder(
          animation: progress,
          // La pagina sta sempre nella stessa catena di widget, così non
          // perde il suo stato quando l'animazione finisce.
          child: FadeTransition(
            opacity: content,
            child: FittedBox(
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              child: SizedBox.fromSize(size: full.size, child: child),
            ),
          ),
          builder: (context, page) {
            final t = progress.value;
            final done = animation.status == AnimationStatus.completed;
            // Chiudendo: il riquadro dove sta adesso (la lista sotto può
            // essere cambiata); se non c'è più, la pagina sfuma intera.
            var target = origin.rect;
            var gone = false;
            if (animation.status == AnimationStatus.reverse &&
                origin.measure != null) {
              final now = origin.measure!();
              if (now == null) {
                gone = true;
              } else {
                target = now;
              }
            }
            return Stack(
              children: [
                Positioned.fromRect(
                  key: const ValueKey('container-transform'),
                  rect: gone ? full : Rect.lerp(target, full, t)!,
                  child: Opacity(
                    opacity: gone ? t : 1,
                    child: ClipRRect(
                      borderRadius: gone
                          ? BorderRadius.zero
                          : BorderRadius.lerp(
                              origin.radius,
                              BorderRadius.zero,
                              t,
                            )!,
                      clipBehavior: done || gone ? Clip.none : Clip.antiAlias,
                      child: ColoredBox(
                        color: gone
                            ? surface
                            : Color.lerp(origin.color, surface, t)!,
                        child: page,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
