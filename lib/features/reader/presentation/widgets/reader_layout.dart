import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:red_reader/core/theme/reader_theme.dart';
import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/shared/widgets/ai_hub_popup.dart';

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
    final slice = ref.watch(readerProvider.select((s) => (
          title: s.title,
          index: s.index,
          tokenCount: s.tokens.length,
          progress: s.progress,
        )));
    final settings = ref.watch(settingsProvider);
    final palette = ReaderPalette.resolve(
      settings,
      MediaQuery.platformBrightnessOf(context),
    );
    final progressPercent = (slice.progress * 100).toInt();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildCircleButton(
            Icons.chevron_left_rounded,
            () => context.pop(),
            palette: palette,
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
                              slice.title.toUpperCase(),
                              style: TextStyle(
                                color: palette.text,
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
                          slice.title.toUpperCase(),
                          style: TextStyle(
                            color: palette.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                  const SizedBox(height: 2),
                  Text(
                    '${slice.tokenCount == 0 ? 0 : (slice.index + 1).clamp(0, slice.tokenCount)} / ${slice.tokenCount} • $progressPercent%',
                    style: TextStyle(
                      color: palette.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AiHubIconButton(
            onTap: onToggleSettings,
            isOpen: isSettingsOpen,
            onSurface: palette.text,
            accent: palette.accent,
          ),
        ],
      ),
    );
  }

  Widget _buildCircleButton(
    IconData icon,
    VoidCallback onTap, {
    required ReaderPalette palette,
  }) {
    final onSurface = palette.text;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: onSurface.withValues(alpha: 0.08),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(icon, color: onSurface, size: 18),
      ),
    );
  }
}

class ReaderBottomControls extends ConsumerWidget {
  const ReaderBottomControls({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slice = ref.watch(readerProvider.select((s) => (
          isPlaying: s.isPlaying,
          progress: s.progress,
        )));
    final controller = ref.read(readerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final palette = ReaderPalette.resolve(
      settings,
      MediaQuery.platformBrightnessOf(context),
    );

    return Padding(
      padding:
          const EdgeInsets.only(left: 24, right: 24, bottom: 32, top: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildFatProgressBar(slice.progress, controller, palette),
          const SizedBox(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildControlIcon(
                Icons.first_page_rounded,
                controller.previousParagraph,
                palette.text,
              ),
              _buildControlIcon(
                Icons.fast_rewind_rounded,
                controller.skipBackward,
                palette.text,
              ),
              GestureDetector(
                onTap: () {
                  AppHaptics.tap();
                  if (slice.isPlaying) {
                    controller.pause();
                  } else {
                    controller.play();
                  }
                },
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: palette.isDark ? palette.text : palette.accent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: palette.accent
                            .withValues(alpha: palette.isDark ? 0.28 : 0.42),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Icon(
                    slice.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color:
                        palette.isDark ? palette.background : palette.onAccent,
                    size: 36,
                  ),
                ),
              ),
              _buildControlIcon(
                Icons.fast_forward_rounded,
                controller.skipForward,
                palette.text,
              ),
              _buildControlIcon(
                Icons.last_page_rounded,
                controller.nextParagraph,
                palette.text,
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
    double progress,
    ReaderController controller,
    ReaderPalette palette,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = constraints.maxWidth <= 0 ? 1.0 : constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) {
            final percent =
                (details.localPosition.dx / barWidth).clamp(0.0, 1.0);
            controller.seekTo(percent, persist: true);
          },
          onHorizontalDragUpdate: (details) {
            final percent =
                (details.localPosition.dx / barWidth).clamp(0.0, 1.0);
            controller.seekTo(percent, persist: false);
          },
          onHorizontalDragEnd: (_) => controller.commitSeek(),
          onHorizontalDragCancel: () => controller.commitSeek(),
          child: Container(
            height: 12,
            width: double.infinity,
            decoration: BoxDecoration(
              color: palette.text.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: progress,
              child: Container(
                decoration: BoxDecoration(
                  color: palette.accent,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: palette.accent.withValues(alpha: 0.38),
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
