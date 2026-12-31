import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/utils/app_haptics.dart';

@immutable
class ExpandableFab extends StatefulWidget {
  const ExpandableFab({
    super.key,
    this.initialOpen,
    required this.distance,
    required this.children,
    this.bottomOffset = 20.0,
    this.rightOffset = 20.0,
  });

  final bool? initialOpen;
  final double distance;
  final List<Widget> children;
  final double bottomOffset;
  final double rightOffset;

  @override
  State<ExpandableFab> createState() => _ExpandableFabState();
}

class _ExpandableFabState extends State<ExpandableFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _expandAnimation;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _open = widget.initialOpen ?? false;
    _controller = AnimationController(
      value: _open ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 240),
      vsync: this,
    );
    _expandAnimation = CurvedAnimation(
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
      parent: _controller,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    AppHaptics.select();
    setState(() {
      _open = !_open;
      if (_open) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        // Faded dark backdrop scrim so users can focus on the FAB stack
        AnimatedBuilder(
          animation: _expandAnimation,
          builder: (context, child) {
            final value = _expandAnimation.value.clamp(0.0, 1.0);
            if (value == 0.0) return const SizedBox.shrink();
            return Positioned.fill(
              child: GestureDetector(
                onTap: _toggle,
                behavior: HitTestBehavior.opaque,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.50 * value),
                ),
              ),
            );
          },
        ),
        // Floating FAB + expanding option stack anchored above the bottom nav bar
        AnimatedPositioned(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          right: widget.rightOffset,
          bottom: widget.bottomOffset,
          child: SizedBox(
            width: 260,
            height: widget.distance * (widget.children.length + 1) + 72,
            child: Stack(
              alignment: Alignment.bottomRight,
              clipBehavior: Clip.none,
              children: [
                ..._buildExpandingActionButtons(),
                _buildMainFab(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildExpandingActionButtons() {
    final children = <Widget>[];
    final count = widget.children.length;
    final stepDistance = widget.distance;

    for (var i = 0; i < count; i++) {
      children.add(
        _ExpandingActionButton(
          directionInDegrees: 90,
          maxDistance: stepDistance * (i + 1) + 6,
          progress: _expandAnimation,
          onWrapTap: _toggle,
          child: widget.children[i],
        ),
      );
    }
    return children;
  }

  Widget _buildMainFab() {
    return AnimatedBuilder(
      animation: _expandAnimation,
      builder: (context, child) {
        return Transform.rotate(
          angle: _expandAnimation.value * (math.pi / 180 * 225),
          child: FloatingActionButton(
            onPressed: _toggle,
            backgroundColor: const Color(0xFFFF3B3B),
            shape: const CircleBorder(),
            elevation: 6,
            child: const Icon(Icons.add_rounded, color: Colors.white, size: 32),
          ),
        );
      },
    );
  }
}

@immutable
class _ExpandingActionButton extends StatelessWidget {
  const _ExpandingActionButton({
    required this.directionInDegrees,
    required this.maxDistance,
    required this.progress,
    required this.child,
    required this.onWrapTap,
  });

  final double directionInDegrees;
  final double maxDistance;
  final Animation<double> progress;
  final Widget child;
  final VoidCallback onWrapTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final value = progress.value.clamp(0.0, 1.0);
        if (value == 0.0) return const SizedBox.shrink();
        final offset = Offset.fromDirection(
          directionInDegrees * (math.pi / 180.0),
          value * maxDistance,
        );
        return Positioned(
          right: 2.0,
          bottom: 4.0 + offset.dy,
          child: Opacity(
            opacity: value,
            child: Transform.scale(
              scale: 0.72 + (value * 0.28),
              alignment: Alignment.centerRight,
              child: child!,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

@immutable
class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    this.onPressed,
    required this.icon,
    required this.label,
  });

  final VoidCallback? onPressed;
  final Widget icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final cardColor = isDark ? const Color(0xFF232326) : Colors.white;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed == null
            ? null
            : () {
                AppHaptics.tap();
                onPressed!();
              },
        borderRadius: BorderRadius.circular(28),
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: onSurface.withValues(alpha: isDark ? 0.14 : 0.08),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  color: onSurface,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
