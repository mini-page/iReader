import 'package:flutter/material.dart';

import '../../../../core/utils/app_haptics.dart';

class FloatingNavItem {
  final String label;
  final Widget Function(Color color, double size, bool isSelected) iconBuilder;

  const FloatingNavItem({
    required this.label,
    required this.iconBuilder,
  });
}

/// Floating pill bottom navigation bar with a single smoothly gliding active
/// capsule that wraps both the icon and label.
class FloatingNavBar extends StatelessWidget {
  final int currentIndex;
  final List<FloatingNavItem> items;
  final ValueChanged<int> onTap;
  final bool showLabels;
  final bool isDark;
  final bool showOledBlack;

  static const Color accent = Color(0xFFFF3B3B);

  const FloatingNavBar({
    super.key,
    required this.currentIndex,
    required this.items,
    required this.onTap,
    required this.showLabels,
    required this.isDark,
    required this.showOledBlack,
  });

  double get barHeight => showLabels ? 68.0 : 56.0;

  @override
  Widget build(BuildContext context) {
    final bgColor = isDark
        ? (showOledBlack ? const Color(0xFF141416) : const Color(0xFF1E1E22))
        : const Color(0xFFFFFFFF);
    final pillColor = isDark
        ? accent.withValues(alpha: 0.22)
        : accent.withValues(alpha: 0.11);
    final onSurface = isDark ? Colors.white : Colors.black;
    final inactiveColor = onSurface.withValues(alpha: isDark ? 0.62 : 0.68);
    final borderColor = onSurface.withValues(alpha: isDark ? 0.08 : 0.05);

    final count = items.length;
    final safeIndex = currentIndex.clamp(0, count - 1);

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 18),
        height: barHeight,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(barHeight / 2),
          border: Border.all(color: borderColor, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.10),
              blurRadius: isDark ? 24 : 26,
              offset: const Offset(0, 10),
            ),
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        padding: const EdgeInsets.all(6),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tabWidth = constraints.maxWidth / count;

            void handleScrub(double localDx) {
              final target = (localDx / tabWidth).floor().clamp(0, count - 1);
              if (target != currentIndex) {
                AppHaptics.select();
                onTap(target);
              }
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: (details) =>
                  handleScrub(details.localPosition.dx),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Single gliding active pill
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    left: tabWidth * safeIndex,
                    top: 0,
                    bottom: 0,
                    width: tabWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: pillColor,
                        borderRadius: BorderRadius.circular((barHeight - 12) / 2),
                      ),
                    ),
                  ),
                  // Tab targets
                  Row(
                    children: List.generate(count, (index) {
                      final item = items[index];
                      final isSelected = index == safeIndex;

                      return Expanded(
                        child: Semantics(
                          button: true,
                          selected: isSelected,
                          label: item.label,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (index != currentIndex) {
                                AppHaptics.select();
                                onTap(index);
                              } else {
                                AppHaptics.tap();
                              }
                            },
                            child: Center(
                              child: TweenAnimationBuilder<Color?>(
                                tween: ColorTween(
                                  end: isSelected ? accent : inactiveColor,
                                ),
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                builder: (context, color, _) {
                                  final resolved = color ??
                                      (isSelected ? accent : inactiveColor);
                                  return Column(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      AnimatedScale(
                                        scale: isSelected ? 1.06 : 1.0,
                                        duration:
                                            const Duration(milliseconds: 220),
                                        curve: Curves.easeOutCubic,
                                        child: item.iconBuilder(
                                          resolved,
                                          showLabels ? 22 : 24,
                                          isSelected,
                                        ),
                                      ),
                                      if (showLabels) ...[
                                        const SizedBox(height: 3),
                                        AnimatedDefaultTextStyle(
                                          duration:
                                              const Duration(milliseconds: 220),
                                          curve: Curves.easeOutCubic,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: resolved,
                                            letterSpacing: 0.1,
                                            height: 1.1,
                                          ),
                                          child: Text(
                                            item.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
