import 'package:flutter/material.dart';

/// Monochrome, theme-adaptive iReader logo mark.
///
/// Uses `transparent_white_icon.png` as an alpha mask tinted via
/// [ColorFiltered] (`BlendMode.srcIn`) so it fits cleanly on any surface,
/// theme, or accent pill without maintaining duplicate color variants.
class IReaderLogoIcon extends StatelessWidget {
  final double size;
  final Color? color;

  const IReaderLogoIcon({
    super.key,
    this.size = 24,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedColor =
        color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;

    return ColorFiltered(
      colorFilter: ColorFilter.mode(resolvedColor, BlendMode.srcIn),
      child: Image.asset(
        'assets/images/transparent_white_icon.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      ),
    );
  }
}
