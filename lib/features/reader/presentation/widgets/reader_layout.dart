import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';

class ReaderAppBar extends ConsumerWidget {
  final VoidCallback onToggleSettings;
  final bool isSettingsOpen;
  final String? heroTag;

  const ReaderAppBar({
    super.key,
    required this.onToggleSettings,
    required this.isSettingsOpen,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(readerProvider);
    final accent = Color(ref.watch(settingsProvider).orpColorValue);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final progressPercent = (state.progress * 100).toInt();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildCircleButton(
            Icons.chevron_left_rounded,
            () => context.pop(),
            onSurface: onSurface,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  heroTag != null
                      ? Hero(
                          tag: heroTag!,
                          flightShuttleBuilder: (flightContext, animation,
                              direction, fromContext, toContext) {
                            return DefaultTextStyle.merge(
                              style: const TextStyle(
                                decoration: TextDecoration.none,
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: toContext.widget,
                              ),
                            );
                          },
                          child: Material(
                            color: Colors.transparent,
                            child: Text(
                              state.title.toUpperCase(),
                              style: TextStyle(
                                color: onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : Text(
                          state.title.toUpperCase(),
                          style: TextStyle(
                            color: onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                  const SizedBox(height: 2),
                  Text(
                    '${state.tokens.isEmpty ? 0 : (state.index + 1).clamp(0, state.tokens.length)} / ${state.tokens.length} • $progressPercent%',
                    style: TextStyle(
                      color: onSurface.withValues(alpha: 0.4),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildCircleButton(
            LucideIcons.sparkles,
            onToggleSettings,
            isSelected: isSettingsOpen,
            secondaryIcon: Icons.tune_rounded,
            onSurface: onSurface,
            accentColor: accent,
          ),
        ],
      ),
    );
  }

  Widget _buildCircleButton(IconData icon, VoidCallback onTap,
      {bool isSelected = false,
      IconData? secondaryIcon,
      required Color onSurface,
      Color accentColor = const Color(0xFFFF3B3B)}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isSelected ? onSurface : onSurface.withValues(alpha: 0.08),
          shape: BoxShape.circle,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              icon,
              color: isSelected
                  ? (onSurface == Colors.white ? Colors.black : Colors.white)
                  : onSurface,
              size: 18,
            ),
            if (secondaryIcon != null)
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (onSurface == Colors.white
                            ? Colors.black
                            : Colors.white)
                        : accentColor,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    secondaryIcon,
                    color: isSelected ? onSurface : Colors.white,
                    size: 8,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ReaderBottomControls extends ConsumerWidget {
  const ReaderBottomControls({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(readerProvider);
    final controller = ref.read(readerProvider.notifier);
    final accent = Color(ref.watch(settingsProvider).orpColorValue);
    final onAccent =
        accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;

    return Padding(
      padding:
          const EdgeInsets.only(left: 24, right: 24, bottom: 32, top: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildFatProgressBar(context, state, controller, onSurface, accent),
          const SizedBox(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildControlIcon(
                Icons.first_page_rounded,
                controller.previousParagraph,
                onSurface,
              ),
              _buildControlIcon(
                Icons.fast_rewind_rounded,
                controller.skipBackward,
                onSurface,
              ),
              GestureDetector(
                onTap: () {
                  AppHaptics.tap();
                  if (state.isPlaying) {
                    controller.pause();
                  } else {
                    controller.play();
                  }
                },
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white : accent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? accent.withValues(alpha: 0.28)
                            : accent.withValues(alpha: 0.42),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Icon(
                    state.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: isDark ? Colors.black : onAccent,
                    size: 36,
                  ),
                ),
              ),
              _buildControlIcon(
                Icons.fast_forward_rounded,
                controller.skipForward,
                onSurface,
              ),
              _buildControlIcon(
                Icons.last_page_rounded,
                controller.nextParagraph,
                onSurface,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildControlIcon(IconData icon, VoidCallback onTap, Color onSurface) {
    return IconButton(
      icon: Icon(icon, color: onSurface.withValues(alpha: 0.8), size: 28),
      onPressed: onTap,
    );
  }

  Widget _buildFatProgressBar(
      BuildContext context,
      ReaderState state,
      ReaderController controller,
      Color onSurface,
      Color accent) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = constraints.maxWidth <= 0 ? 1.0 : constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) {
            final percent = (details.localPosition.dx / barWidth).clamp(0.0, 1.0);
            controller.seekTo(percent);
          },
          onHorizontalDragUpdate: (details) {
            final percent = (details.localPosition.dx / barWidth).clamp(0.0, 1.0);
            controller.seekTo(percent);
          },
          child: Container(
            height: 12,
            width: double.infinity,
            decoration: BoxDecoration(
              color: onSurface.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: state.progress,
              child: Container(
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.38),
                      blurRadius: 10,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
