import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'reader_engine.dart';

/// Short function/glue words that feel unnatural if orphaned at the end of a phrase.
const Set<String> _glueWords = {
  'a', 'an', 'the',
  'to', 'of', 'in', 'on', 'at', 'by', 'for', 'with', 'from', 'into', 'onto',
  'and', 'but', 'or', 'nor', 'so', 'as', 'if',
  'is', 'are', 'was', 'were', 'be',
  'my', 'your', 'our', 'his', 'her', 'its', 'their',
  'this', 'that', 'these', 'those',
};

bool _isGlueWord(String raw) {
  final clean = raw.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  return _glueWords.contains(clean);
}

bool _endsSentence(String word) =>
    RegExp(r'[.!?]["\x27\)\]]*$').hasMatch(word);

bool _endsClause(String word) =>
    RegExp(r'[,;:—–]["\x27\)\]]*$').hasMatch(word);

bool _endsBreak(String word) => _endsSentence(word) || _endsClause(word);

/// Computes how many words (1, 2, or 3) form the cleanest, most natural phrase
/// chunk fitting comfortably inside [availableWidth] for Smart Focus RSVP mode.
int resolveSmartChunkCount({
  required List<Token> tokens,
  required int startIndex,
  required double availableWidth,
  required double fontSize,
  required String fontFamily,
}) {
  if (tokens.isEmpty) return 1;
  final safeStart = startIndex.clamp(0, tokens.length - 1);
  final remaining = tokens.length - safeStart;
  if (remaining <= 1) return 1;

  final w0 = tokens[safeStart].word;
  // Break cleanly right after a sentence/clause ending.
  if (_endsBreak(w0)) return 1;

  final usableWidth = ((availableWidth - 36).clamp(140.0, 960.0)) * 0.86;
  final chunkFontSize = (fontSize * 0.86).clamp(18.0, 32.0);
  final style = GoogleFonts.getFont(
    fontFamily,
    fontSize: chunkFontSize,
    fontWeight: FontWeight.w700,
    height: 1.15,
  );

  // Try 3 words first when there is room and the phrase doesn't cross a sentence break.
  if (remaining >= 3) {
    final w1 = tokens[safeStart + 1].word;
    final w2 = tokens[safeStart + 2].word;

    if (!_endsSentence(w1)) {
      // Avoid hanging a short glue word like "the" at the end of a 3-word chunk
      // (unless it also ends a clause/sentence).
      final avoidThird = _isGlueWord(w2) && !_endsBreak(w2);
      if (!avoidThird) {
        final three = '$w0 $w1 $w2';
        if (_measureWidth(three, style) <= usableWidth) {
          return 3;
        }
      }
    }
  }

  // Try 2 words cleanly.
  if (remaining >= 2) {
    final w1 = tokens[safeStart + 1].word;
    // Keep a leading glue word paired with its next word whenever width permits,
    // and avoid stranding a trailing glue word alone if the next chunk can absorb it.
    final avoidSecond = !_isGlueWord(w0) && _isGlueWord(w1) && !_endsBreak(w1) && remaining >= 3;
    if (!avoidSecond) {
      final two = '$w0 $w1';
      if (_measureWidth(two, style) <= usableWidth) {
        return 2;
      }
    }
  }

  return 1;
}

double _measureWidth(String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: TextDirection.ltr,
  )..layout();
  return painter.size.width;
}

/// Computes the visually balanced anchor character index inside a full phrase.
///
/// Examples:
/// - `"the book is"`  (len 11) -> index 5 (`'o'`, first `o` of `book`)
/// - `"never mind"`   (len 10) -> index 4 (`'r'`, last letter of `never`)
/// - `"can help you"` (len 12) -> index 5 (`'e'` in `help`)
int resolvePhraseAnchorIndex(String phrase) {
  if (phrase.isEmpty) return 0;
  final mid = (phrase.length - 1) ~/ 2;
  final alnum = RegExp(r'[a-zA-Z0-9]');

  if (alnum.hasMatch(phrase[mid])) return mid;

  // Search outward symmetrically, preferring left on tie for natural reading flow.
  for (var offset = 1; offset < phrase.length; offset++) {
    final left = mid - offset;
    if (left >= 0 && alnum.hasMatch(phrase[left])) return left;
    final right = mid + offset;
    if (right < phrase.length && alnum.hasMatch(phrase[right])) return right;
  }

  // Fallback to any non-whitespace character.
  if (phrase[mid].trim().isNotEmpty) return mid;
  for (var offset = 1; offset < phrase.length; offset++) {
    final left = mid - offset;
    if (left >= 0 && phrase[left].trim().isNotEmpty) return left;
    final right = mid + offset;
    if (right < phrase.length && phrase[right].trim().isNotEmpty) return right;
  }
  return mid;
}

/// Picks the focal word index inside a multi-word chunk (used for Define lookup).
int pickFocalWordIndex(List<Token> chunk) {
  if (chunk.length <= 1) return 0;
  final phrase = chunk.map((t) => t.word).join(' ');
  final anchorIdx = resolvePhraseAnchorIndex(phrase);
  var cursor = 0;
  for (var i = 0; i < chunk.length; i++) {
    final len = chunk[i].word.length;
    if (anchorIdx < cursor + len) return i;
    cursor += len + 1;
  }
  return chunk.length ~/ 2;
}

/// Extracts the single sentence containing the active word token for the
/// subtle context line displayed below the RSVP reticle.
String extractActiveSentence(Paragraph paragraph, int tokenOffsetInParagraph) {
  final tokens = paragraph.tokens;
  if (tokens.isEmpty) return '';
  final safeOffset = tokenOffsetInParagraph.clamp(0, tokens.length - 1);

  var start = safeOffset;
  while (start > 0 && !_endsSentence(tokens[start - 1].word)) {
    start--;
  }

  var end = safeOffset;
  while (end < tokens.length - 1 && !_endsSentence(tokens[end].word)) {
    end++;
  }

  return tokens.sublist(start, end + 1).map((t) => t.word).join(' ');
}
