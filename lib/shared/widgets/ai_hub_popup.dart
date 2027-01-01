import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Canonical iReader AI + Settings badge circle button matching the player's
/// top-right icon across Home/Paste, File Viewer, and Reader.
class AiHubIconButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool isOpen;
  final Color onSurface;
  final Color accent;
  final Color? surfaceColor;
  final double size;
  final double iconSize;
  final bool elevated;
  final String? tooltip;

  const AiHubIconButton({
    super.key,
    required this.onTap,
    required this.isOpen,
    required this.onSurface,
    required this.accent,
    this.surfaceColor,
    this.size = 44,
    this.iconSize = 18,
    this.elevated = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final onAccent =
        accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    final invertedOnSurface =
        onSurface.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    final bg = isOpen
        ? onSurface
        : (surfaceColor ?? onSurface.withValues(alpha: 0.08));
    final badgeSize = (size * 0.34).clamp(13.0, 19.0);
    final badgeIconSize = (badgeSize * 0.56).clamp(8.0, 11.0);
    final badgeOffset = (size * 0.14).clamp(6.0, 10.0);

    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: elevated
              ? Border.all(
                  color: (isOpen ? onSurface : onSurface)
                      .withValues(alpha: isOpen ? 0.14 : 0.10),
                  width: 1,
                )
              : null,
          boxShadow: elevated
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              LucideIcons.sparkles,
              color: isOpen ? invertedOnSurface : onSurface,
              size: iconSize,
            ),
            Positioned(
              right: badgeOffset,
              bottom: badgeOffset,
              child: Container(
                width: badgeSize,
                height: badgeSize,
                decoration: BoxDecoration(
                  color: isOpen ? invertedOnSurface : accent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 4,
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.tune_rounded,
                  color: isOpen ? onSurface : onAccent,
                  size: badgeIconSize,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Reusable anchored popup overlay matching the player's QuickSettingsPopup.
///
/// Includes a full-screen tap-absorbing barrier so tapping anywhere outside
/// the popup ONLY closes the popup and never triggers underlying controls.
class AnchoredAiPopupOverlay extends StatelessWidget {
  final VoidCallback onDismiss;
  final Alignment scaleAlignment;
  final double? top;
  final double? bottom;
  final double? right;
  final double? left;
  final bool isDark;
  final Color surfaceColor;
  final Color onSurface;
  final Widget child;
  final double widthFactor;
  final double maxHeightFactor;
  final double? fixedHeight;

  const AnchoredAiPopupOverlay({
    super.key,
    required this.onDismiss,
    required this.scaleAlignment,
    this.top,
    this.bottom,
    this.right,
    this.left,
    required this.isDark,
    required this.surfaceColor,
    required this.onSurface,
    required this.child,
    this.widthFactor = 0.80,
    this.maxHeightFactor = 0.68,
    this.fixedHeight,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = (size.width * widthFactor).clamp(270.0, 360.0);
    final maxHeight = (size.height * maxHeightFactor).clamp(240.0, 620.0);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Absorbs ALL taps outside the popup so underlying actions never fire.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: Container(
              color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.10),
            ),
          ),
        ),
        Positioned(
          top: top,
          bottom: bottom,
          right: right,
          left: left,
          child: TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 240),
            tween: Tween(begin: 0.0, end: 1.0),
            curve: Curves.easeOutBack,
            builder: (context, val, cardChild) {
              return Transform.scale(
                scale: val,
                alignment: scaleAlignment,
                child: Opacity(
                  opacity: val.clamp(0.0, 1.0),
                  child: cardChild,
                ),
              );
            },
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: width,
                height: fixedHeight,
                constraints: fixedHeight == null
                    ? BoxConstraints(maxHeight: maxHeight)
                    : null,
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: isDark ? 0.55 : 0.14),
                      blurRadius: 40,
                      offset: const Offset(0, 18),
                    ),
                  ],
                  border: Border.all(
                    color: onSurface.withValues(alpha: 0.08),
                  ),
                ),
                child: Column(
                  mainAxisSize: fixedHeight == null
                      ? MainAxisSize.min
                      : MainAxisSize.max,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 6),
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: onSurface.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    if (fixedHeight != null)
                      Expanded(child: child)
                    else
                      Flexible(child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class AiPopupSectionTitle extends StatelessWidget {
  final String title;
  final Color color;

  const AiPopupSectionTitle(this.title, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        color: color,
        fontSize: 10,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
      ),
    );
  }
}

class AiPopupActionCircle extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color onSurface;
  final Color accent;
  final bool isSelected;

  const AiPopupActionCircle({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.onSurface,
    required this.accent,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final onAccent =
        accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 60,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: isSelected ? accent : onSurface.withValues(alpha: 0.05),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected
                        ? accent
                        : onSurface.withValues(alpha: 0.06),
                  ),
                ),
                child: Icon(
                  icon,
                  color: isSelected ? onAccent : accent,
                  size: 20,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isSelected
                      ? accent
                      : onSurface.withValues(alpha: 0.68),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AiPopupOptionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Color onSurface;
  final Color accent;
  final Widget? trailing;

  const AiPopupOptionRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    required this.onSurface,
    required this.accent,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: onSurface.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 16, color: accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: onSurface.withValues(alpha: 0.45),
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ),
            trailing ??
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: onSurface.withValues(alpha: 0.3),
                ),
          ],
        ),
      ),
    );
  }
}
