import 'package:flutter/material.dart';
import 'package:kiolog/core/theme/motion.dart';
import 'package:flutter/services.dart';
import 'package:kiolog/core/theme/app_theme.dart';

/// Página de pestaña al estilo del Home: sin barra superior, con las manchas
/// de color del tema detrás y la barra de estado transparente.
class ThemedPage extends StatelessWidget {
  const ThemedPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        body: Stack(
          children: [
            Positioned(top: -120, right: -90, child: _Blob(size: 320, color: hc.blobs[0])),
            Positioned(top: 260, left: -140, child: _Blob(size: 300, color: hc.blobs[1])),
            SafeArea(bottom: false, child: child),
          ],
        ),
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)], stops: const [0, 0.7]),
          ),
        ),
      );
}

/// Botón cuadrado redondeado de los encabezados, como el del calendario.
class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton({super.key, required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Material(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Tooltip(
            message: tooltip,
            child: SizedBox(width: 44, height: 44, child: Icon(icon, color: cs.primary, size: 21)),
          ),
        ),
      ),
    );
  }
}

/// Botón en forma de píldora, tenue: acciones secundarias de una tarjeta.
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.icon, required this.label, required this.onTap, this.color});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Color del ícono y el texto; por defecto, el del texto.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = color ?? theme.colorScheme.onSurface;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: ink),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Píldora con opciones: la elegida lleva el degradado del ícono.
class GradientSegmented<T> extends StatelessWidget {
  const GradientSegmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.small = false,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final keys = options.keys.toList();
    final selected = keys.indexOf(value).clamp(0, keys.length - 1);
    final still = reduceMotion(context);
    final duration = still ? Duration.zero : const Duration(milliseconds: 380);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        color: small ? cs.surfaceContainerHigh : cs.surfaceContainerLowest,
        shape: const StadiumBorder(),
        shadows: small ? null : [context.kc.shadow],
      ),
      child: Stack(
        children: [
          // La píldora de color se desliza hasta el segmento elegido.
          Positioned.fill(
            child: AnimatedAlign(
              duration: duration,
              curve: kSpringCurve,
              alignment: Alignment(keys.length == 1 ? 0 : -1 + 2 * selected / (keys.length - 1), 0),
              child: FractionallySizedBox(
                widthFactor: 1 / keys.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: ShapeDecoration(gradient: context.kc.brandGradient, shape: const StadiumBorder()),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < keys.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(keys[i]),
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: small ? 9 : 12),
                        child: AnimatedDefaultTextStyle(
                          duration: still ? Duration.zero : const Duration(milliseconds: 220),
                          style: (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
                            fontWeight: FontWeight.w800,
                            color: i == selected ? Colors.white : cs.onSurfaceVariant,
                          ),
                          child: Text(options[keys[i]]!, textAlign: TextAlign.center),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
