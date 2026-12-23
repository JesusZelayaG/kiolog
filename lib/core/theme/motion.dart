import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Si el teléfono pide menos movimiento (Accesibilidad → Quitar animaciones).
bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// La curva con un pequeño rebote que usa la barra de navegación.
const kSpringCurve = Cubic(.3, 1.3, .5, 1);

/// Páginas que se abren encima: la nueva entra desde la derecha mientras
/// aparece, y la de abajo se corre un poco a la izquierda. Al volver, al revés.
class KiologPageTransitionsBuilder extends PageTransitionsBuilder {
  const KiologPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 340);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 280);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduceMotion(context)) return child;
    final enter = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final under = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return SlideTransition(
      position: Tween(begin: Offset.zero, end: const Offset(-0.06, 0)).animate(under),
      child: FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: const Interval(0, 0.6, curve: Curves.easeOut)),
        child: SlideTransition(
          position: Tween(begin: const Offset(0.1, 0), end: Offset.zero).animate(enter),
          child: child,
        ),
      ),
    );
  }
}

/// La pestaña que se ve y la anterior, para saber hacia qué lado desplazar.
int _tabNow = 0;
int _tabBefore = 0;

/// 1 si la pestaña nueva está a la derecha de la anterior, -1 si a la izquierda.
int get _tabDirection => _tabNow >= _tabBefore ? 1 : -1;

/// Cambio de pestaña: las páginas se desplazan juntas, como una tira. La
/// nueva entra por el lado de su pestaña y la anterior sale por el otro.
Page<void> tabSlidePage(GoRouterState state, int index, Widget child) {
  if (index != _tabNow) {
    _tabBefore = _tabNow;
    _tabNow = index;
  }
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 380),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (reduceMotion(context)) return child;
      const curve = Cubic(.2, .8, .2, 1);
      final dir = _tabDirection.toDouble();
      // La que entra viene desde fuera, por el lado de su pestaña.
      final enter = Tween(begin: Offset(dir, 0), end: Offset.zero)
          .animate(CurvedAnimation(parent: animation, curve: curve));
      // La que sale se va por el lado contrario mientras entra la otra.
      final leave = Tween(begin: Offset.zero, end: Offset(-dir, 0))
          .animate(CurvedAnimation(parent: secondaryAnimation, curve: curve));
      return SlideTransition(position: leave, child: SlideTransition(position: enter, child: child));
    },
  );
}

/// El contenido que depende de un segmento: al cambiar de [index], el nuevo
/// entra desde el lado del segmento elegido y el anterior sale hacia el otro.
/// La altura se ajusta con suavidad.
class SegmentSwitcher extends StatefulWidget {
  const SegmentSwitcher({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<SegmentSwitcher> createState() => _SegmentSwitcherState();
}

class _SegmentSwitcherState extends State<SegmentSwitcher> {
  /// 1 si el nuevo segmento está a la derecha del anterior, -1 si a la izquierda.
  int _direction = 1;

  @override
  void didUpdateWidget(SegmentSwitcher old) {
    super.didUpdateWidget(old);
    if (widget.index != old.index) {
      _direction = widget.index > old.index ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = KeyedSubtree(key: ValueKey(widget.index), child: widget.child);
    if (reduceMotion(context)) return current;
    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, if (currentChild != null) currentChild],
        ),
        transitionBuilder: (child, animation) {
          final incoming = child.key == ValueKey(widget.index);
          // El que sale se va hacia el lado contrario del que entra.
          final from = Offset((incoming ? 0.08 : -0.08) * _direction, 0);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: Tween(begin: from, end: Offset.zero).animate(animation), child: child),
          );
        },
        child: current,
      ),
    );
  }
}
