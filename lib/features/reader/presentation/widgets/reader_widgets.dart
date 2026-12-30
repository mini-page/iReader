import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../domain/reader_engine.dart';

class RsvpWordDisplay extends StatelessWidget {
  final List<Token> tokens;
  final int chunkSize; // strictly 1 or 3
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

    // Max font size is strictly clamped to 36.0, min 20.0
    final clampedFont = fontSize.clamp(20.0, 36.0);

    if (chunkSize == 3 && tokens.length >= 2) {
      return _buildTripletDisplay(context, clampedFont);
    }

    return _buildSingleWordDisplay(tokens.first, clampedFont);
  }

  /// Single word display with true anchored ORP center alignment.
  /// The ORP character is locked at 50% screen width so the eye never shifts.
  Widget _buildSingleWordDisplay(Token token, double baseFont) {
    // Dynamically reduce font size for very long words to prevent overflow
    double effectiveSize = baseFont;
    if (token.word.length > 12) {
      effectiveSize = (baseFont * (12 / token.word.length)).clamp(18.0, baseFont);
    }

    final baseStyle = GoogleFonts.getFont(
      fontFamily,
      fontSize: effectiveSize,
      height: 1.15,
      fontWeight: FontWeight.w600,
      color: baseColor,
    );

    final orpStyle = GoogleFonts.getFont(
      fontFamily,
      fontSize: effectiveSize,
      height: 1.15,
      fontWeight: FontWeight.w700,
      color: orpColor,
    );

    return SizedBox(
      width: double.infinity,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          // Prefix: Right-aligned before the focal reticle
          Expanded(
            child: Text(
              token.prefix,
              textAlign: TextAlign.right,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: baseStyle,
            ),
          ),
          // ORP Focal character: Centered right on the vertical guide
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 0.5),
            child: Text(
              token.orpChar,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: orpStyle,
            ),
          ),
          // Suffix: Left-aligned after the focal reticle
          Expanded(
            child: Text(
              token.suffix,
              textAlign: TextAlign.left,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: baseStyle,
            ),
          ),
        ],
      ),
    );
  }

  /// 3-Word Chunk display:
  /// Word 1 (muted preview) | Word 2 (Middle word with ORP anchor) | Word 3 (muted preview)
  Widget _buildTripletDisplay(BuildContext context, double baseFont) {
    // 3-word chunk uses a slightly reduced font size to fit comfortable triplet preview
    final tripletFontSize = (baseFont * 0.82).clamp(18.0, 30.0);

    Token prevToken;
    Token midToken;
    Token? nextToken;

    if (tokens.length == 3) {
      prevToken = tokens[0];
      midToken = tokens[1];
      nextToken = tokens[2];
    } else {
      // 2 tokens remaining at boundary
      prevToken = tokens[0];
      midToken = tokens[1];
      nextToken = null;
    }

    final peripheralStyle = GoogleFonts.getFont(
      fontFamily,
      fontSize: tripletFontSize * 0.88,
      height: 1.15,
      fontWeight: FontWeight.w400,
      color: baseColor.withValues(alpha: 0.4),
    );

    final midBaseStyle = GoogleFonts.getFont(
      fontFamily,
      fontSize: tripletFontSize,
      height: 1.15,
      fontWeight: FontWeight.w700,
      color: baseColor,
    );

    final midOrpStyle = GoogleFonts.getFont(
      fontFamily,
      fontSize: tripletFontSize,
      height: 1.15,
      fontWeight: FontWeight.w800,
      color: orpColor,
    );

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Container(
        constraints: const BoxConstraints(minWidth: 320),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            // Word 1 (Preview)
            Text(
              '${prevToken.word} ',
              maxLines: 1,
              softWrap: false,
              style: peripheralStyle,
            ),
            const SizedBox(width: 4),
            // Word 2 (Middle with ORP focal highlight)
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  midToken.prefix,
                  maxLines: 1,
                  softWrap: false,
                  style: midBaseStyle,
                ),
                Text(
                  midToken.orpChar,
                  maxLines: 1,
                  softWrap: false,
                  style: midOrpStyle,
                ),
                Text(
                  midToken.suffix,
                  maxLines: 1,
                  softWrap: false,
                  style: midBaseStyle,
                ),
              ],
            ),
            const SizedBox(width: 4),
            // Word 3 (Preview)
            if (nextToken != null)
              Text(
                ' ${nextToken.word}',
                maxLines: 1,
                softWrap: false,
                style: peripheralStyle,
              ),
          ],
        ),
      ),
    );
  }
}

class ContextWordView extends StatelessWidget {
  final Token token;
  final double fontSize;
  final String fontFamily;
  final Color baseColor;
  final bool isHighlighted;
  final bool isBookmarked;
  final VoidCallback onTap;

  const ContextWordView({
    super.key,
    required this.token,
    required this.fontSize,
    required this.fontFamily,
    required this.baseColor,
    required this.isHighlighted,
    required this.isBookmarked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = baseColor.computeLuminance() > 0.5;
    final highlightTextColor = Colors.white;
    final highlightBg = const Color(0xFFFF3B3B);
    final unhighlightColor = isDark
        ? baseColor.withValues(alpha: 0.38)
        : baseColor.withValues(alpha: 0.65);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(
          horizontal: isHighlighted ? 6.0 : 4.0,
          vertical: 2.0,
        ),
        decoration: BoxDecoration(
          color: isHighlighted ? highlightBg : Colors.transparent,
          borderRadius: BorderRadius.circular(6.0),
          boxShadow: isHighlighted
              ? [
                  BoxShadow(
                    color: const Color(0xFFFF3B3B).withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Text(
              token.word,
              style: GoogleFonts.getFont(
                fontFamily,
                fontSize: fontSize,
                height: 1.4,
                fontWeight: isHighlighted ? FontWeight.w800 : FontWeight.w400,
                color: isHighlighted ? highlightTextColor : unhighlightColor,
              ),
            ),
            if (isBookmarked)
              Positioned(
                top: -2,
                right: -3,
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFF3B3B),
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
