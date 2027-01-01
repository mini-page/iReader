import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/reader_theme.dart';
import '../../../../core/utils/app_haptics.dart';
import '../../../settings/presentation/settings_controller.dart';
import '../../domain/reader_engine.dart';
import '../../domain/smart_chunk.dart';
import '../reader_controller.dart';
import 'reader_widgets.dart';
import 'word_define_sheet.dart';

Future<void> _openDefineAndResume(
  BuildContext context,
  WidgetRef ref,
  String word, {
  String? contextSentence,
}) async {
  final controller = ref.read(readerProvider.notifier);
  final wasPlaying = ref.read(readerProvider).isPlaying;
  if (wasPlaying) {
    await controller.pause();
  }
  if (!context.mounted) return;
  await showWordDefineSheet(
    context,
    rawWord: word,
    contextSentence: contextSentence,
    onSpeak: () => controller.speakWords(word),
  );
  if (wasPlaying) {
    await controller.resumeWithRampBack(rewindWords: 4);
  }
}

class ReaderEngineView extends ConsumerWidget {
  final ScrollController scrollController;
  final GlobalKey? activeParagraphKey;
  final double fontSize;
  final Color orpColor;
  final String fontFamily;
  final ReaderPalette? palette;

  const ReaderEngineView({
    super.key,
    required this.scrollController,
    this.activeParagraphKey,
    required this.fontSize,
    required this.orpColor,
    required this.fontFamily,
    this.palette,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slice = ref.watch(readerProvider.select((s) => (
          isEmpty: s.tokens.isEmpty,
          mode: s.mode,
          isPlaying: s.isPlaying,
          showContext: s.showContext,
          isAudioEnabled: s.isAudioEnabled,
        )));
    if (slice.isEmpty) return const SizedBox.shrink();

    final controller = ref.read(readerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final resolvedPalette = palette ??
        ReaderPalette.resolve(
          settings,
          MediaQuery.platformBrightnessOf(context),
        );
    final clampedFont = fontSize.clamp(20.0, 36.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;
        controller.updateViewportMetrics(
          width: viewportWidth,
          fontSize: clampedFont,
          fontFamily: fontFamily,
        );

        return Column(
          children: [
            // Top Context Paragraph Viewport — stays visible whether playing or
            // paused so pausing never hides the big textual area.
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRect(
                    child: _ParagraphContextPane(
                      scrollController: scrollController,
                      activeParagraphKey: activeParagraphKey,
                      viewportWidth: viewportWidth,
                      fontSize: clampedFont,
                      fontFamily: fontFamily,
                      palette: resolvedPalette,
                      bionicReading: settings.bionicReading,
                      isPlaying: slice.isPlaying,
                    ),
                  ),

                  // Subtle bookmark pulse overlay (Positioned.fill is directly
                  // inside Stack to guarantee safe parent data in all builds).
                  Positioned.fill(
                    child: IgnorePointer(
                      child: _BookmarkPulseOverlay(
                        accentColor: resolvedPalette.accent,
                      ),
                    ),
                  ),

                  // Compact non-intrusive Replay sentence chip when paused in RSVP
                  if (slice.mode == ReadingMode.rsvp && !slice.isPlaying)
                    Positioned(
                      left: 20,
                      bottom: 8,
                      child: Material(
                        color: resolvedPalette.surface.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(18),
                        elevation: resolvedPalette.isDark ? 0 : 2,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => controller.replayLastSentence(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: resolvedPalette.accent
                                    .withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.rotateCcw,
                                  size: 13,
                                  color: resolvedPalette.accent,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Replay sentence',
                                  style: TextStyle(
                                    color: resolvedPalette.accent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Eye context toggle, Speaker audio toggle & 1-tap Bookmark
                  if (slice.mode == ReadingMode.rsvp)
                    Positioned(
                      top: 12,
                      right: 20,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: controller.toggleContext,
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: slice.showContext
                                    ? resolvedPalette.accent
                                        .withValues(alpha: 0.16)
                                    : resolvedPalette.text
                                        .withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                slice.showContext
                                    ? LucideIcons.eye
                                    : LucideIcons.eyeOff,
                                color: slice.showContext
                                    ? resolvedPalette.accent
                                    : resolvedPalette.text
                                        .withValues(alpha: 0.35),
                                size: 18,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          GestureDetector(
                            onTap: controller.toggleAudio,
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: slice.isAudioEnabled
                                    ? resolvedPalette.accent
                                        .withValues(alpha: 0.18)
                                    : resolvedPalette.text
                                        .withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                slice.isAudioEnabled
                                    ? LucideIcons.volume2
                                    : LucideIcons.volumeX,
                                color: slice.isAudioEnabled
                                    ? resolvedPalette.accent
                                    : resolvedPalette.text
                                        .withValues(alpha: 0.35),
                                size: 18,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _CurrentWordBookmarkButton(palette: resolvedPalette),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            // Minimalist "Still"-inspired RSVP Focal Chamber
            if (slice.mode == ReadingMode.rsvp) ...[
              const SizedBox(height: 12),
              _RsvpFocalChamber(
                viewportWidth: viewportWidth,
                fontSize: clampedFont,
                fontFamily: fontFamily,
                palette: resolvedPalette,
              ),
              const SizedBox(height: 24),
            ],
          ],
        );
      },
    );
  }
}

class _CurrentWordBookmarkButton extends ConsumerWidget {
  final ReaderPalette palette;

  const _CurrentWordBookmarkButton({required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slice = ref.watch(readerProvider.select((s) => (
          index: s.index,
          isBookmarked: s.bookmarks.contains(s.index),
        )));
    return GestureDetector(
      onTap: () {
        AppHaptics.select();
        ref.read(readerProvider.notifier).toggleBookmark(slice.index);
      },
      child: Tooltip(
        message: slice.isBookmarked ? 'Remove bookmark' : 'Bookmark word',
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: slice.isBookmarked
                ? palette.accent.withValues(alpha: 0.18)
                : palette.text.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: Icon(
            slice.isBookmarked
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            color: slice.isBookmarked
                ? palette.accent
                : palette.text.withValues(alpha: 0.45),
            size: 18,
          ),
        ),
      ),
    );
  }
}

class _BookmarkPulseOverlay extends ConsumerWidget {
  final Color accentColor;

  const _BookmarkPulseOverlay({required this.accentColor});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBookmarked =
        ref.watch(readerProvider.select((s) => s.bookmarks.contains(s.index)));
    if (!isBookmarked) return const SizedBox.shrink();

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accentColor.withValues(alpha: 0.14),
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}

/// Paragraph list optimized so RSVP word ticks only rebuild the active sentence item.
class _ParagraphContextPane extends ConsumerWidget {
  final ScrollController scrollController;
  final GlobalKey? activeParagraphKey;
  final double viewportWidth;
  final double fontSize;
  final String fontFamily;
  final ReaderPalette palette;
  final bool bionicReading;
  final bool isPlaying;

  const _ParagraphContextPane({
    required this.scrollController,
    required this.activeParagraphKey,
    required this.viewportWidth,
    required this.fontSize,
    required this.fontFamily,
    required this.palette,
    required this.bionicReading,
    required this.isPlaying,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slice = ref.watch(readerProvider.select((s) => (
          paragraphs: s.paragraphs,
          mode: s.mode,
          showContext: s.showContext,
          currentParagraphIndex: s.currentParagraphIndex,
          bookmarks: s.bookmarks,
        )));

    final opacity =
        slice.mode == ReadingMode.rsvp ? (slice.showContext ? 1.0 : 0.0) : 1.0;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: opacity,
      child: ListView.builder(
        controller: scrollController,
        physics: const BouncingScrollPhysics(),
        itemCount: slice.paragraphs.length,
        padding: EdgeInsets.fromLTRB(
          20,
          24,
          slice.mode == ReadingMode.rsvp ? 60 : 20,
          slice.mode == ReadingMode.rsvp && !isPlaying ? 52 : 24,
        ),
        itemBuilder: (context, pIdx) {
          final paragraph = slice.paragraphs[pIdx];
          final isActiveParagraph = pIdx == slice.currentParagraphIndex;
          final isRealBreak = paragraph.tokens.isNotEmpty &&
              paragraph.tokens.last.endsParagraph;

          if (isActiveParagraph) {
            return Padding(
              key: activeParagraphKey,
              padding: EdgeInsets.only(
                top: 8,
                bottom: isRealBreak ? 18 : 8,
              ),
              child: _ActiveParagraphWords(
                paragraph: paragraph,
                viewportWidth: viewportWidth,
                fontSize: fontSize,
                fontFamily: fontFamily,
                palette: palette,
                bionicReading: bionicReading,
                bookmarks: slice.bookmarks,
                jumpOnTap: slice.mode == ReadingMode.rsvp && !isPlaying,
              ),
            );
          }

          return Padding(
            padding: EdgeInsets.only(
              top: 8,
              bottom: isRealBreak ? 18 : 8,
            ),
            child: _StaticParagraphWords(
              paragraph: paragraph,
              fontFamily: fontFamily,
              palette: palette,
              bionicReading: bionicReading,
              bookmarks: slice.bookmarks,
              jumpOnTap: slice.mode == ReadingMode.rsvp && !isPlaying,
            ),
          );
        },
      ),
    );
  }
}

class _ActiveParagraphWords extends ConsumerWidget {
  final Paragraph paragraph;
  final double viewportWidth;
  final double fontSize;
  final String fontFamily;
  final ReaderPalette palette;
  final bool bionicReading;
  final Set<int> bookmarks;
  final bool jumpOnTap;

  const _ActiveParagraphWords({
    required this.paragraph,
    required this.viewportWidth,
    required this.fontSize,
    required this.fontFamily,
    required this.palette,
    required this.bionicReading,
    required this.bookmarks,
    this.jumpOnTap = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tick = ref.watch(readerProvider.select((s) => (
          index: s.index,
          isSmartChunk: s.isSmartChunk,
        )));
    final controller = ref.read(readerProvider.notifier);
    final tokens = ref.read(readerProvider).tokens;

    final displayCount = tick.isSmartChunk
        ? resolveSmartChunkCount(
            tokens: tokens,
            startIndex: tick.index,
            availableWidth: viewportWidth,
            fontSize: fontSize,
            fontFamily: fontFamily,
          )
        : 1;

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      alignment: WrapAlignment.start,
      children: paragraph.tokens.asMap().entries.map((entry) {
        final tokenIdx = entry.key;
        final token = entry.value;
        final absoluteIdx = paragraph.globalStartIndex + tokenIdx;
        final isHighlighted =
            absoluteIdx >= tick.index && absoluteIdx < tick.index + displayCount;
        final isBookmarked = bookmarks.contains(absoluteIdx);

        return ContextWordView(
          token: token,
          fontSize: 17,
          fontFamily: fontFamily,
          baseColor: palette.text,
          accentColor: palette.accent,
          isHighlighted: isHighlighted,
          isBookmarked: isBookmarked,
          bionicReading: bionicReading,
          onTap: () => jumpOnTap
              ? controller.jumpToIndex(absoluteIdx)
              : controller.toggleBookmark(absoluteIdx),
          onLongPress: () => _openDefineAndResume(
            context,
            ref,
            token.word,
            contextSentence: paragraph.text,
          ),
        );
      }).toList(),
    );
  }
}

class _StaticParagraphWords extends ConsumerWidget {
  final Paragraph paragraph;
  final String fontFamily;
  final ReaderPalette palette;
  final bool bionicReading;
  final Set<int> bookmarks;
  final bool jumpOnTap;

  const _StaticParagraphWords({
    required this.paragraph,
    required this.fontFamily,
    required this.palette,
    required this.bionicReading,
    required this.bookmarks,
    this.jumpOnTap = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(readerProvider.notifier);

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      alignment: WrapAlignment.start,
      children: paragraph.tokens.asMap().entries.map((entry) {
        final tokenIdx = entry.key;
        final token = entry.value;
        final absoluteIdx = paragraph.globalStartIndex + tokenIdx;
        final isBookmarked = bookmarks.contains(absoluteIdx);

        return ContextWordView(
          token: token,
          fontSize: 17,
          fontFamily: fontFamily,
          baseColor: palette.text,
          accentColor: palette.accent,
          isHighlighted: false,
          isBookmarked: isBookmarked,
          bionicReading: bionicReading,
          onTap: () => jumpOnTap
              ? controller.jumpToIndex(absoluteIdx)
              : controller.toggleBookmark(absoluteIdx),
          onLongPress: () => _openDefineAndResume(
            context,
            ref,
            token.word,
            contextSentence: paragraph.text,
          ),
        );
      }).toList(),
    );
  }
}

class _RsvpFocalChamber extends ConsumerWidget {
  final double viewportWidth;
  final double fontSize;
  final String fontFamily;
  final ReaderPalette palette;

  const _RsvpFocalChamber({
    required this.viewportWidth,
    required this.fontSize,
    required this.fontFamily,
    required this.palette,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tick = ref.watch(readerProvider.select((s) => (
          index: s.index,
          isSmartChunk: s.isSmartChunk,
          effectiveWpm: s.effectiveWpm,
          wpm: s.wpm,
        )));
    final state = ref.read(readerProvider);

    final displayCount = tick.isSmartChunk
        ? resolveSmartChunkCount(
            tokens: state.tokens,
            startIndex: tick.index,
            availableWidth: viewportWidth,
            fontSize: fontSize,
            fontFamily: fontFamily,
          )
        : 1;
    final chunkList = state.tokensAt(tick.index, displayCount);
    final focalIdx = pickFocalWordIndex(chunkList);
    final activeWord = chunkList.isNotEmpty ? chunkList[focalIdx].word : '';
    final activeSentence = state.sentenceAt(tick.index);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: activeWord.isEmpty
          ? null
          : () => _openDefineAndResume(
                context,
                ref,
                activeWord,
                contextSentence: activeSentence,
              ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Top vertical hairline reticle aligned right over the ORP anchor
            _buildVerticalTick(),
            const SizedBox(height: 18),

            // ORP-anchored single word or Smart 2–3 word phrase
            RsvpWordDisplay(
              tokens: chunkList,
              chunkSize: displayCount,
              fontSize: fontSize.clamp(20.0, 36.0),
              orpColor: palette.accent,
              fontFamily: fontFamily,
              baseColor: palette.text,
            ),

            const SizedBox(height: 18),
            // Bottom vertical hairline reticle
            _buildVerticalTick(),

            // Subtle single-sentence context line (inspired by Still)
            if (activeSentence.isNotEmpty) ...[
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  activeSentence,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    fontWeight: FontWeight.w400,
                    color: palette.muted,
                  ),
                ),
              ),
            ],

            // Compact live WPM & chunk mode readout
            const SizedBox(height: 14),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${tick.effectiveWpm} WPM',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: tick.effectiveWpm < tick.wpm
                        ? palette.accent
                        : palette.muted,
                  ),
                ),
                if (tick.effectiveWpm < tick.wpm) ...[
                  const SizedBox(width: 4),
                  Icon(
                    LucideIcons.trendingUp,
                    size: 13,
                    color: palette.accent,
                  ),
                ],
                const SizedBox(width: 12),
                Text(
                  tick.isSmartChunk ? 'Smart • ${displayCount}w' : '1 Word',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: palette.muted.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerticalTick() {
    return Container(
      width: 1.5,
      height: 18,
      decoration: BoxDecoration(
        color: palette.accent.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(1),
      ),
    );
  }
}
