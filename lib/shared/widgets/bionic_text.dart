import 'package:flutter/material.dart';

/// Computes how many leading characters of a word to bold for Bionic Reading.
int bionicBoldLength(String word) {
  final cleaned = word.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
  final len = cleaned.length;
  if (len <= 1) return len;
  if (len <= 3) return 1;
  if (len <= 5) return 2;
  if (len <= 8) return 3;
  return (len * 0.42).round().clamp(3, 6);
}

/// Builds a [TextSpan] for a single word with leading letters bolded and
/// stronger contrast so the eye anchors naturally on fixation points.
TextSpan bionicWordSpan(
  String word, {
  required TextStyle baseStyle,
  required TextStyle boldStyle,
}) {
  if (word.isEmpty) return TextSpan(text: word, style: baseStyle);

  // Skip leading punctuation when counting letters to bold.
  var firstLetterIdx = 0;
  while (firstLetterIdx < word.length &&
      !RegExp(r'[a-zA-Z0-9]').hasMatch(word[firstLetterIdx])) {
    firstLetterIdx++;
  }
  if (firstLetterIdx >= word.length) {
    return TextSpan(text: word, style: baseStyle);
  }

  final boldCount = bionicBoldLength(word.substring(firstLetterIdx));
  final splitIdx = (firstLetterIdx + boldCount).clamp(0, word.length);

  return TextSpan(
    children: [
      if (firstLetterIdx > 0)
        TextSpan(text: word.substring(0, firstLetterIdx), style: baseStyle),
      TextSpan(text: word.substring(firstLetterIdx, splitIdx), style: boldStyle),
      if (splitIdx < word.length)
        TextSpan(text: word.substring(splitIdx), style: baseStyle),
    ],
  );
}

/// Renders a paragraph with Bionic Reading bold fixation points while
/// preserving every space and newline accurately.
class BionicParagraphText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final FontWeight boldWeight;
  final TextAlign textAlign;

  const BionicParagraphText({
    super.key,
    required this.text,
    required this.style,
    this.boldWeight = FontWeight.w800,
    this.textAlign = TextAlign.start,
  });

  static final RegExp _tokenPattern = RegExp(r'\s+|\S+');

  @override
  Widget build(BuildContext context) {
    final baseColor = style.color ?? DefaultTextStyle.of(context).style.color ?? Colors.white;
    final softBaseStyle = style.copyWith(
      fontWeight: FontWeight.w400,
      color: baseColor.withValues(alpha: (baseColor.a * 0.68).clamp(0.35, 0.85)),
    );
    final boldStyle = style.copyWith(
      fontWeight: boldWeight,
      color: baseColor.withValues(alpha: 1.0),
    );

    final spans = <InlineSpan>[];
    for (final match in _tokenPattern.allMatches(text)) {
      final token = match.group(0)!;
      if (token.trim().isEmpty) {
        spans.add(TextSpan(text: token, style: softBaseStyle));
      } else {
        spans.add(
          bionicWordSpan(
            token,
            baseStyle: softBaseStyle,
            boldStyle: boldStyle,
          ),
        );
      }
    }

    return Text.rich(
      TextSpan(children: spans),
      textAlign: textAlign,
    );
  }
}
