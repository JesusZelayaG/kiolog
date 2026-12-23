// lib/shared/widgets/app_scaffold.dart
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:kiolog/core/domain/app_module.dart';
import 'package:kiolog/core/modules/cubit/modules_cubit.dart';
import 'package:kiolog/core/modules/cubit/modules_state.dart';
import 'package:kiolog/core/theme/app_theme.dart';
import 'package:kiolog/core/theme/motion.dart';
import 'package:kiolog/shared/widgets/kiolog_glyphs.dart';

class AppScaffold extends StatelessWidget {
  final Widget child;

  const AppScaffold({super.key, required this.child});

  int _locationToIndex(String location) {
    if (location.startsWith('/nutrition')) return 1;
    if (location.startsWith('/exercise')) return 2;
    if (location.startsWith('/progress')) return 3;
    if (location.startsWith('/settings')) return 4;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    final currentIndex = _locationToIndex(location);

    return BlocBuilder<ModulesCubit, ModulesState>(
      builder: (context, modulesState) {
        return Scaffold(
          body: child,
          bottomNavigationBar: _CustomNavBar(
            selectedIndex: currentIndex,
            modulesState: modulesState,
            onTap: (index) {
              switch (index) {
                case 0:
                  context.go('/');
                case 1:
                  context.go('/nutrition');
                case 2:
                  context.go('/exercise');
                case 3:
                  context.go('/progress');
                case 4:
                  context.go('/settings');
              }
            },
          ),
        );
      },
    );
  }
}

class _CustomNavBar extends StatelessWidget {
  final int selectedIndex;
  final ModulesState modulesState;
  final ValueChanged<int> onTap;

  const _CustomNavBar({
    required this.selectedIndex,
    required this.modulesState,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    _NavIcon iconax(IconData idle, IconData active) =>
        _NavIcon((color, selected) => Icon(selected ? active : idle, size: 22, color: color));
    _NavIcon glyph(KiologGlyphKind kind) =>
        _NavIcon((color, selected) => KiologGlyph(kind, size: 22, color: color, filled: selected));
    final items = [
      _NavItem(icon: iconax(IconsaxPlusLinear.home_2, IconsaxPlusBold.home_2), label: 'Inicio', index: 0),
      _NavItem(
        icon: glyph(KiologGlyphKind.bowl),
        label: 'Nutrición',
        index: 1,
        locked: !modulesState.isEnabled(AppModule.nutrition),
      ),
      _NavItem(
        icon: glyph(KiologGlyphKind.dumbbell),
        label: 'Ejercicio',
        index: 2,
        locked: !modulesState.isEnabled(AppModule.exercise),
      ),
      _NavItem(icon: iconax(IconsaxPlusLinear.status_up, IconsaxPlusBold.status_up), label: 'Progreso', index: 3),
      _NavItem(icon: iconax(IconsaxPlusLinear.setting_2, IconsaxPlusBold.setting_2), label: 'Ajustes', index: 4),
    ];

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          boxShadow: [context.kc.shadow],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              height: 68,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.88),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // La píldora de color se desliza hasta la pestaña elegida.
                  Positioned.fill(
                    child: AnimatedAlign(
                      duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 420),
                      curve: kSpringCurve,
                      alignment: Alignment(-1 + 2 * selectedIndex / (items.length - 1), 0),
                      child: FractionallySizedBox(
                        widthFactor: 1 / items.length,
                        child: Container(
                          height: 54,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            gradient: context.kc.brandGradient,
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final item in items)
                        Expanded(
                          child: _NavTile(
                            item: item,
                            selected: selectedIndex == item.index,
                            onTap: () => onTap(item.index),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dibuja el ícono con el color y el estado que le da la pestaña.
class _NavIcon {
  const _NavIcon(this.build);

  final Widget Function(Color color, bool selected) build;
}

class _NavItem {
  final _NavIcon icon;
  final String label;
  final int index;
  final bool locked;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.index,
    this.locked = false,
  });
}

class _NavTile extends StatelessWidget {
  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  const _NavTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = selected ? Colors.white : cs.onSurfaceVariant.withValues(alpha: item.locked ? 0.4 : 1);
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 54,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  item.icon.build(color, selected),
                  if (item.locked)
                    Positioned(
                      right: -4,
                      top: -2,
                      child: Icon(IconsaxPlusBold.lock, size: 10, color: cs.outline),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 250),
                style: TextStyle(
                  fontFamily: Theme.of(context).textTheme.labelSmall?.fontFamily,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
                child: Text(item.label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
