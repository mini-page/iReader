import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../settings/presentation/settings_controller.dart';
import '../../domain/smart_chunk.dart';
import '../reader_controller.dart';
import 'reader_widgets.dart';
import 'word_define_sheet.dart';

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

  Future<void> _openDefineAndResume(
    BuildContext context,
    ReaderState state,
    ReaderController controller,
    String word, {
    String? contextSentence,
  }) async {
    final wasPlaying = state.isPlaying;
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(readerProvider);
    final controller = ref.read(readerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;

    if (state.tokens.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;
        controller.updateViewportMetrics(
          width: viewportWidth,
          fontSize: fontSize,
          fontFamily: fontFamily,
        );

        final displayCount = state.isSmartChunk
            ? resolveSmartChunkCount(
                tokens: state.tokens,
                startIndex: state.index,
                availableWidth: viewportWidth,
                fontSize: fontSize,
                fontFamily: fontFamily,
              )
            : 1;
        final activeTokens = state.tokensForCount(displayCount);

        return Column(
          children: [
            // Top Context Paragraph Viewport
            Expanded(
              child: Stack(
                children: [
                  ClipRect(
                    child: _buildParagraphView(
                      context,
                      state,
                      controller,
                      onSurface,
                      displayCount: displayCount,
                      bionicReading: settings.bionicReading,
                    ),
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
                                orpColor.withValues(alpha: 0.14),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Eye context toggle & Speaker audio toggle
                  if (state.mode == ReadingMode.rsvp)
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
                                color: state.showContext
                                    ? orpColor.withValues(alpha: 0.16)
                                    : onSurface.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                state.showContext
                                    ? LucideIcons.eye
                                    : LucideIcons.eyeOff,
                                color: state.showContext
                                    ? orpColor
                                    : onSurface.withValues(alpha: 0.35),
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
                                color: state.isAudioEnabled
                                    ? orpColor.withValues(alpha: 0.18)
                                    : onSurface.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                state.isAudioEnabled
                                    ? LucideIcons.volume2
                                    : LucideIcons.volumeX,
                                color: state.isAudioEnabled
                                    ? orpColor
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

            // Minimalist "Still"-inspired RSVP Focal Chamber
            if (state.mode == ReadingMode.rsvp) ...[
              const SizedBox(height: 12),
              _buildRsvpFocalArea(
                context,
                state,
                controller,
                onSurface,
                activeTokens: activeTokens,
                displayCount: displayCount,
              ),
              const SizedBox(height: 24),
            ],
          ],
        );
      },
    );
  }

  Widget _buildParagraphView(
    BuildContext context,
    ReaderState state,
    ReaderController controller,
    Color onSurface, {
    required int displayCount,
    required bool bionicReading,
  }) {
    final isRsvp = state.mode == ReadingMode.rsvp;
    final opacity = isRsvp ? (state.showContext ? 1.0 : 0.0) : 1.0;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: opacity,
      child: ListView.builder(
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
                final absoluteIdx = paragraph.globalStartIndex + tokenIdx;
                final isHighlighted = absoluteIdx >= state.index &&
                    absoluteIdx < state.index + displayCount;
                final isBookmarked = state.bookmarks.contains(absoluteIdx);

                return ContextWordView(
                  token: token,
                  fontSize: 17,
                  fontFamily: fontFamily,
                  baseColor: onSurface,
                  accentColor: orpColor,
                  isHighlighted: isHighlighted,
                  isBookmarked: isBookmarked,
                  bionicReading: bionicReading,
                  onTap: () => controller.toggleBookmark(absoluteIdx),
                  onLongPress: () => _openDefineAndResume(
                    context,
                    state,
                    controller,
                    token.word,
                    contextSentence: paragraph.text,
                  ),
                );
              }).toList(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRsvpFocalArea(
    BuildContext context,
    ReaderState state,
    ReaderController controller,
    Color onSurface, {
    required List<dynamic> activeTokens,
    required int displayCount,
  }) {
    final focalIdx = pickFocalWordIndex(state.tokensForCount(displayCount));
    final chunkList = state.tokensForCount(displayCount);
    final activeWord = chunkList.isNotEmpty ? chunkList[focalIdx].word : '';
    final activeSentence = state.activeSentence;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: activeWord.isEmpty
          ? null
          : () => _openDefineAndResume(
                context,
                state,
                controller,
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
            _buildVerticalTick(onSurface),
            const SizedBox(height: 18),

            // ORP-anchored single word or Smart 2–3 word phrase
            RsvpWordDisplay(
              tokens: chunkList,
              chunkSize: displayCount,
              fontSize: fontSize.clamp(20.0, 38.0),
              orpColor: orpColor,
              fontFamily: fontFamily,
              baseColor: onSurface,
            ),

            const SizedBox(height: 18),
            // Bottom vertical hairline reticle
            _buildVerticalTick(onSurface),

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
                    color: onSurface.withValues(alpha: 0.42),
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
                  '${state.effectiveWpm} WPM',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: state.effectiveWpm < state.wpm
                        ? orpColor
                        : onSurface.withValues(alpha: 0.50),
                  ),
                ),
                if (state.effectiveWpm < state.wpm) ...[
                  const SizedBox(width: 4),
                  Icon(
                    LucideIcons.trendingUp,
                    size: 13,
                    color: orpColor,
                  ),
                ],
                const SizedBox(width: 12),
                Text(
                  state.isSmartChunk ? 'Smart • ${displayCount}w' : '1 Word',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: onSurface.withValues(alpha: 0.42),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerticalTick(Color onSurface) {
    return Container(
      width: 1.5,
      height: 18,
      decoration: BoxDecoration(
        color: orpColor.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(1),
      ),
    );
  }
}
