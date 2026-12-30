import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../reader_controller.dart';
import 'reader_widgets.dart';

class ReaderEngineView extends ConsumerWidget {
  final ScrollController scrollController;
  final GlobalKey? activeParagraphKey;
  final double fontSize;
  final Color orpColor;
  final String fontFamily;

  const ReaderEngineView({
    super.key,
    required this.scrollController,
    this.activeParagraphKey,
    required this.fontSize,
    required this.orpColor,
    required this.fontFamily,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(readerProvider);
    final controller = ref.read(readerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;

    if (state.tokens.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        // Top Context Paragraph Viewport: Strictly bounded so it scrolls cleanly
        Expanded(
          child: Stack(
            children: [
              // Dedicated scrollable paragraph viewport
              ClipRect(
                child: _buildParagraphView(state, controller, onSurface),
              ),

              // Subtle bookmark pulse overlay
              if (state.bookmarks.contains(state.index))
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            const Color(0xFFFF3B3B).withValues(alpha: 0.12),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Control Actions (Eye context toggle & Speaker audio toggle vertically stacked at top right)
              if (state.mode == ReadingMode.rsvp)
                Positioned(
                  top: 12,
                  right: 20,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Eye Toggle Icon
                      GestureDetector(
                        onTap: controller.toggleContext,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: onSurface.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            state.showContext
                                ? LucideIcons.eye
                                : LucideIcons.eyeOff,
                            color: state.showContext
                                ? const Color(0xFFFF3B3B)
                                : onSurface.withValues(alpha: 0.35),
                            size: 18,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Speaker Toggle Icon (cleanly placed below the Eye icon so RSVP word area is 100% free)
                      GestureDetector(
                        onTap: controller.toggleAudio,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: state.isAudioEnabled
                                ? const Color(0xFFFF3B3B).withValues(alpha: 0.2)
                                : onSurface.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            state.isAudioEnabled
                                ? LucideIcons.volume2
                                : LucideIcons.volumeX,
                            color: state.isAudioEnabled
                                ? const Color(0xFFFF3B3B)
                                : onSurface.withValues(alpha: 0.35),
                            size: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // RSVP Focal Area (Dedicated full horizontal width with centered anchored ORP)
        if (state.mode == ReadingMode.rsvp) ...[
          const SizedBox(height: 16),
          _buildRsvpFocalArea(state, controller, onSurface),
          const SizedBox(height: 28),
        ],
      ],
    );
  }

  Widget _buildParagraphView(
      ReaderState state, ReaderController controller, Color onSurface) {
    final isRsvp = state.mode == ReadingMode.rsvp;
    final opacity = isRsvp ? (state.showContext ? 1.0 : 0.0) : 1.0;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: opacity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return ListView.builder(
            controller: scrollController,
            physics: const BouncingScrollPhysics(),
            itemCount: state.paragraphs.length,
            padding: const EdgeInsets.symmetric(
              vertical: 24,
              horizontal: 20,
            ),
            itemBuilder: (context, pIdx) {
              final paragraph = state.paragraphs[pIdx];
              final isActiveParagraph = pIdx == state.currentParagraphIndex;
              return Padding(
                key: isActiveParagraph ? activeParagraphKey : null,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  alignment: WrapAlignment.start,
                  children: paragraph.tokens.asMap().entries.map((entry) {
                    final tokenIdx = entry.key;
                    final token = entry.value;
                    final absoluteIdx =
                        paragraph.globalStartIndex + tokenIdx;
                    final isHighlighted = absoluteIdx >= state.index &&
                        absoluteIdx < state.index + state.chunkSize;
                    final isBookmarked =
                        state.bookmarks.contains(absoluteIdx);

                    return ContextWordView(
                      token: token,
                      fontSize: 17,
                      fontFamily: fontFamily,
                      baseColor: onSurface,
                      isHighlighted: isHighlighted,
                      isBookmarked: isBookmarked,
                      onTap: () => controller.toggleBookmark(absoluteIdx),
                    );
                  }).toList(),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildRsvpFocalArea(
      ReaderState state, ReaderController controller, Color onSurface) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Top Focal Reticle (Center Guide)
          _buildFocalBracket(),
          const SizedBox(height: 20),

          // Central Anchored RSVP Word(s)
          RsvpWordDisplay(
            tokens: state.current,
            chunkSize: state.chunkSize,
            fontSize: fontSize.clamp(20.0, 36.0),
            orpColor: orpColor,
            fontFamily: fontFamily,
            baseColor: onSurface,
          ),

          const SizedBox(height: 20),
          // Bottom Focal Reticle (Center Guide)
          _buildFocalBracket(),

          // Live Effective WPM indicator (shows gradual ramp status)
          const SizedBox(height: 12),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${state.effectiveWpm} WPM',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: state.effectiveWpm < state.wpm
                      ? const Color(0xFFFF3B3B)
                      : onSurface.withValues(alpha: 0.55),
                ),
              ),
              if (state.effectiveWpm < state.wpm) ...[
                const SizedBox(width: 4),
                const Icon(
                  LucideIcons.trendingUp,
                  size: 13,
                  color: Color(0xFFFF3B3B),
                ),
              ],
              const SizedBox(width: 12),
              Text(
                'Chunk: ${state.chunkSize}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: onSurface.withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFocalBracket() {
    return Container(
      height: 3.0,
      width: 48,
      decoration: BoxDecoration(
        color: const Color(0xFFFF3B3B),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
