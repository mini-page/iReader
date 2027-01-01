import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Wraps the app viewport inside [MaterialApp.builder] so any screen can
/// trigger a fluid circular-reveal theme transition radiating outward from a
/// toggle icon's screen center.
class CircularThemeRevealScope extends StatefulWidget {
  final Widget child;

  const CircularThemeRevealScope({super.key, required this.child});

  static CircularThemeRevealScopeState? of(BuildContext context) {
    return context
        .findAncestorStateOfType<CircularThemeRevealScopeState>();
  }

  /// Helper that runs [applyTheme] through the circular reveal when available,
  /// or immediately if reduced motion is enabled or the scope isn't mounted.
  static Future<void> run(
    BuildContext context, {
    required Offset? origin,
    required VoidCallback applyTheme,
  }) async {
    final scope = of(context);
    if (scope == null ||
        origin == null ||
        MediaQuery.disableAnimationsOf(context)) {
      applyTheme();
      return;
    }
    await scope.changeTheme(origin: origin, applyTheme: applyTheme);
  }

  /// Computes the global center of the widget attached to [key].
  static Offset? centerOf(GlobalKey key) {
    final renderObject = key.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    return renderObject.localToGlobal(renderObject.size.center(Offset.zero));
  }

  @override
  State<CircularThemeRevealScope> createState() =>
      CircularThemeRevealScopeState();
}

class CircularThemeRevealScopeState extends State<CircularThemeRevealScope>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundaryKey = GlobalKey();
  late final AnimationController _controller;
  late final Animation<double> _progress;

  ui.Image? _snapshot;
  Offset _origin = Offset.zero;
  double _maxRadius = 0;
  bool _isRevealing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        _finishReveal();
      }
    });
  }

  void _finishReveal() {
    final old = _snapshot;
    if (!mounted) {
      old?.dispose();
      _snapshot = null;
      _isRevealing = false;
      return;
    }
    setState(() {
      _snapshot = null;
      _isRevealing = false;
    });
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  Future<void> changeTheme({
    required Offset origin,
    required VoidCallback applyTheme,
  }) async {
    if (_isRevealing) {
      // Snap the in-flight reveal cleanly before starting a new one.
      _controller.stop();
      _snapshot?.dispose();
      _snapshot = null;
      _isRevealing = false;
    }

    final renderObject = _boundaryKey.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary || !renderObject.hasSize) {
      applyTheme();
      return;
    }

    final localOrigin = renderObject.globalToLocal(origin);
    final size = renderObject.size;
    final maxRadius = _computeMaxCornerDistance(localOrigin, size);
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.5);

    ui.Image? captured;
    try {
      captured = await renderObject.toImage(pixelRatio: dpr);
    } catch (_) {
      applyTheme();
      return;
    }

    if (!mounted) {
      captured.dispose();
      return;
    }

    setState(() {
      _snapshot = captured;
      _origin = localOrigin;
      _maxRadius = maxRadius;
      _isRevealing = true;
    });

    // Apply the new theme immediately underneath the frozen old-theme snapshot
    // so the very next frame reveals pure new colors inside the growing circle.
    applyTheme();
    await _controller.forward(from: 0.0);
  }

  double _computeMaxCornerDistance(Offset center, Size size) {
    final d1 = (center - Offset.zero).distance;
    final d2 = (center - Offset(size.width, 0)).distance;
    final d3 = (center - Offset(0, size.height)).distance;
    final d4 = (center - Offset(size.width, size.height)).distance;
    return math.max(math.max(d1, d2), math.max(d3, d4)) + 4.0;
  }

  @override
  void dispose() {
    _controller.dispose();
    _snapshot?.dispose();
    _snapshot = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Live app tree stays mounted in the exact same position so state,
        // navigation stacks, and scroll offsets are never reset.
        RepaintBoundary(
          key: _boundaryKey,
          child: widget.child,
        ),
        if (_isRevealing && _snapshot != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _progress,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _CircularRevealHolePainter(
                        snapshot: _snapshot!,
                        origin: _origin,
                        radius: _maxRadius * _progress.value,
                        progress: _progress.value,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CircularRevealHolePainter extends CustomPainter {
  final ui.Image snapshot;
  final Offset origin;
  final double radius;
  final double progress;

  _CircularRevealHolePainter({
    required this.snapshot,
    required this.origin,
    required this.radius,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Offset.zero & size;
    final srcRect = Rect.fromLTWH(
      0,
      0,
      snapshot.width.toDouble(),
      snapshot.height.toDouble(),
    );

    final holePath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(fullRect);

    if (radius > 0.5) {
      holePath.addOval(Rect.fromCircle(center: origin, radius: radius));
    }

    canvas.save();
    canvas.clipPath(holePath);
    canvas.drawImageRect(
      snapshot,
      srcRect,
      fullRect,
      Paint()..filterQuality = FilterQuality.low,
    );
    canvas.restore();

    // Soft glowing edge ring gives the expanding circle a fluid, organic feel.
    if (radius > 4 && progress < 0.96) {
      final edgeAlpha = (1.0 - progress).clamp(0.0, 1.0) * 0.22;
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white.withValues(alpha: edgeAlpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      canvas.drawCircle(origin, radius, ringPaint);
    }
  }

  @override
  bool shouldRepaint(_CircularRevealHolePainter oldDelegate) {
    return oldDelegate.radius != radius ||
        oldDelegate.origin != origin ||
        oldDelegate.snapshot != snapshot;
  }
}
