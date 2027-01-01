import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../shared/widgets/bionic_text.dart';
import '../../domain/reader_engine.dart';
import '../../domain/smart_chunk.dart';

/// Minimalist "Still"-inspired RSVP word & Smart phrase renderer.
///
/// Both single-word and multi-word (2–3 word Smart) modes anchor the Optimal
/// Recognition Point (ORP) character of the focal word directly at 50% width
/// so the eye stays locked on the vertical reticle axis.
class RsvpWordDisplay extends StatelessWidget {
  final List<Token> tokens;
  final int chunkSize; // 1 for single word, 2/3 for Smart phrase display
  final double fontSize;
  final Color orpColor;
  final String fontFamily;
  final Color baseColor;

  const RsvpWordDisplay({
    super.key,
    required this.tokens,
    required this.chunkSize,
    required this.fontSize,
    required this.orpColor,
    required this.fontFamily,
    required this.baseColor,
  });

  @override
  Widget build(BuildContext context) {
    if (tokens.isEmpty) return const SizedBox.shrink();

    final clampedFont = fontSize.clamp(20.0, 36.0);

    if (tokens.length >= 2) {
      return _buildPhraseDisplay(tokens, clampedFont);
    }
    return _buildSingleWordDisplay(tokens.first, clampedFont);
  }

  Widget _buildSingleWordDisplay(Token token, double baseFont) {
    double effectiveSize = baseFont;
    if (token.word.length > 12) {
      effectiveSize = (baseFont * (12 / token.word.length)).clamp(18.0, baseFont);
    }

    return _buildAnchoredLine(
      leftText: token.prefix,
      orpChar: token.orpChar,
      rightText: token.suffix,
      fontSize: effectiveSize,
    );
  }

  Widget _buildPhraseDisplay(List<Token> phraseTokens, double baseFont) {
    final phrase = phraseTokens.map((t) => t.word).join(' ');
    final anchorIdx = resolvePhraseAnchorIndex(phrase);

    final leftText = phrase.substring(0, anchorIdx);
    final anchorChar = phrase.substring(anchorIdx, anchorIdx + 1);
    final rightText =
        anchorIdx + 1 < phrase.length ? phrase.substring(anchorIdx + 1) : '';

    final phraseFont = (baseFont * 0.86).clamp(18.0, 32.0);
    final effectiveSize = phrase.length > 22
        ? (phraseFont * (22 / phrase.length)).clamp(16.0, phraseFont)
        : phraseFont;

    return _buildAnchoredLine(
      leftText: leftText,
      orpChar: anchorChar,
      rightText: rightText,
      fontSize: effectiveSize,
    );
  }

  Widget _buildAnchoredLine({
    required String leftText,
    required String orpChar,
    required String rightText,
    required double fontSize,
  }) {
    final baseStyle = GoogleFonts.getFont(
      fontFamily,
      fontSize: fontSize,
      height: 1.15,
      fontWeight: FontWeight.w600,
      color: baseColor,
    );

    final orpStyle = GoogleFonts.getFont(
      fontFamily,
      fontSize: fontSize,
      height: 1.15,
      fontWeight: FontWeight.w800,
      color: orpColor,
    );

    return SizedBox(
      width: double.infinity,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: ClipRect(
              child: Text(
                leftText,
                textAlign: TextAlign.right,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                style: baseStyle,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 0.4),
            child: Text(
              orpChar,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: orpStyle,
            ),
          ),
          Expanded(
            child: ClipRect(
              child: Text(
                rightText,
                textAlign: TextAlign.left,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                style: baseStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ContextWordView extends StatelessWidget {
  final Token token;
  final double fontSize;
  final String fontFamily;
  final Color baseColor;
  final Color accentColor;
  final bool isHighlighted;
  final bool isBookmarked;
  final bool bionicReading;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const ContextWordView({
    super.key,
    required this.token,
    required this.fontSize,
    required this.fontFamily,
    required this.baseColor,
    required this.accentColor,
    required this.isHighlighted,
    required this.isBookmarked,
    this.bionicReading = false,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = baseColor.computeLuminance() > 0.5;
    final highlightTextColor =
        accentColor.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    final unhighlightColor = isDark
        ? baseColor.withValues(alpha: 0.40)
        : baseColor.withValues(alpha: 0.64);

    final wordStyle = GoogleFonts.getFont(
      fontFamily,
      fontSize: fontSize,
      height: 1.4,
      fontWeight: isHighlighted ? FontWeight.w800 : FontWeight.w400,
      color: isHighlighted ? highlightTextColor : unhighlightColor,
    );

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: EdgeInsets.symmetric(
          horizontal: isHighlighted ? 6.0 : 4.0,
          vertical: 2.0,
        ),
        decoration: BoxDecoration(
          color: isHighlighted ? accentColor : Colors.transparent,
          borderRadius: BorderRadius.circular(6.0),
          boxShadow: isHighlighted
              ? [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            bionicReading && !isHighlighted
                ? Text.rich(
                    bionicWordSpan(
                      token.word,
                      baseStyle: wordStyle,
                      boldStyle: wordStyle.copyWith(
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? baseColor.withValues(alpha: 0.90)
                            : baseColor.withValues(alpha: 0.94),
                      ),
                    ),
                  )
                : Text(
                    token.word,
                    style: wordStyle,
                  ),
            if (isBookmarked)
              Positioned(
                top: -2,
                right: -3,
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: accentColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
