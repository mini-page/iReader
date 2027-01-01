import 'dart:math' as math;

final RegExp _sentenceEndPattern = RegExp(r'[.!?]["\x27\)\]]*$');
final RegExp _clauseBreakPattern = RegExp(r'[,;:—–]["\x27\)\]]*$');
final RegExp _outerPunctuationPattern =
    RegExp(r'^[^a-zA-Z0-9]+|[^a-zA-Z0-9]+$');

class Token {
  final String word;
  final int orpIndex;
  final String prefix;
  final String orpChar;
  final String suffix;
  final bool endsParagraph;

  const Token({
    required this.word,
    required this.orpIndex,
    required this.prefix,
    required this.orpChar,
    required this.suffix,
    this.endsParagraph = false,
  });

  Token copyWith({bool? endsParagraph}) => Token(
        word: word,
        orpIndex: orpIndex,
        prefix: prefix,
        orpChar: orpChar,
        suffix: suffix,
        endsParagraph: endsParagraph ?? this.endsParagraph,
      );

  factory Token.fromWord(String rawWord, {bool endsParagraph = false}) {
    final clean = rawWord.trim();
    if (clean.isEmpty) {
      return Token(
        word: '',
        orpIndex: 0,
        prefix: '',
        orpChar: '',
        suffix: '',
        endsParagraph: endsParagraph,
      );
    }
    final orp = getORPIndex(clean);
    final clampedOrp = orp.clamp(0, clean.length - 1);
    final prefix = clean.substring(0, clampedOrp);
    final orpChar = clean.substring(clampedOrp, clampedOrp + 1);
    final suffix =
        clampedOrp + 1 < clean.length ? clean.substring(clampedOrp + 1) : '';
    return Token(
      word: clean,
      orpIndex: clampedOrp,
      prefix: prefix,
      orpChar: orpChar,
      suffix: suffix,
      endsParagraph: endsParagraph,
    );
  }
}

class Paragraph {
  final List<Token> tokens;
  final String text;
  final int globalStartIndex;
  final int paragraphIndex;

  const Paragraph({
    required this.tokens,
    required this.text,
    required this.globalStartIndex,
    this.paragraphIndex = 0,
  });

  Paragraph copyWith({
    List<Token>? tokens,
    String? text,
    int? globalStartIndex,
    int? paragraphIndex,
  }) =>
      Paragraph(
        tokens: tokens ?? this.tokens,
        text: text ?? this.text,
        globalStartIndex: globalStartIndex ?? this.globalStartIndex,
        paragraphIndex: paragraphIndex ?? this.paragraphIndex,
      );
}

/// Sanitizes raw input text to remove markdown headers, citations, and OCR noise.
String sanitizeText(String input) {
  var text = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  // Fix common character encoding corruptions
  text = text
      .replaceAll('â€¢', '•')
      .replaceAll('â€™', "'")
      .replaceAll('â€œ', '"')
      .replaceAll('â€', '"')
      .replaceAll('â€”', '—')
      .replaceAll('â€“', '–');

  // Strip markdown headers like ### or ## at line beginnings
  text = text.replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '');

  // Strip markdown formatting symbols like **bold** or *italic*
  text = text.replaceAll(RegExp(r'\*\*([^*]+)\*\*'), r'$1');
  text = text.replaceAll(RegExp(r'\*([^*]+)\*'), r'$1');

  // Strip markdown bullet points and horizontal rules
  text = text.replaceAll(RegExp(r'^[-*•]\s+', multiLine: true), '');
  text = text.replaceAll(RegExp(r'^[-*_]{3,}\s*$', multiLine: true), '');

  // Strip LRC timestamps like [00:12.34], [01:23], etc.
  text = text.replaceAll(RegExp(r'\[\d{1,2}:\d{1,2}(?:\.\d{1,3})?\]'), '');

  // Strip known LRC metadata tags like [ar: singer], [ti: title], [al: album]
  text = text.replaceAll(
    RegExp(r'\[(?:ar|ti|al|by|au|re|ve|length|offset):[^\]]*\]',
        caseSensitive: false),
    '',
  );

  // Strip citation numbers like [1], [23], [citation needed]
  text = text.replaceAll(RegExp(r'\[\d+\]'), '');

  // Normalize excessive spaces and multiple newlines
  text = text.replaceAll(RegExp(r'[ \t]+'), ' ');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');

  return text.trim();
}

List<Paragraph> paragraphize(String input) {
  final cleanInput = sanitizeText(input);
  if (cleanInput.isEmpty) return const [];

  // Protect abbreviations, decimals, and ellipses before sentence splitting.
  const placeholder = '___DOT___';
  const ellipsisPlaceholder = '___ELLIPSIS___';
  var processed = cleanInput;

  final abbrevPattern = RegExp(
    r'\b(Mr|Mrs|Ms|Dr|Prof|Sr|Jr|vs|etc|e\.g|i\.e|vol|dept|est|approx|fig|inc|corp|co|u\.s|a\.i|p\.m|a\.m)\.',
    caseSensitive: false,
  );
  processed = processed.replaceAllMapped(
      abbrevPattern, (m) => '${m.group(1)}$placeholder');

  processed = processed.replaceAllMapped(
      RegExp(r'(\d)\.(\d)'), (m) => '${m.group(1)}$placeholder${m.group(2)}');

  processed = processed.replaceAll('...', ellipsisPlaceholder);

  // Split on real paragraph breaks first so endsParagraph marks true paragraphs.
  final rawParagraphs = processed.split(RegExp(r'\n{2,}'));
  final sentenceSplit = RegExp(r'(?<=[.!?]["\x27\)\]]*)\s+');

  final paragraphs = <Paragraph>[];
  var currentGlobalIndex = 0;
  var realParagraphIndex = 0;

  for (final rawPara in rawParagraphs) {
    final trimmedPara = rawPara.trim();
    if (trimmedPara.isEmpty) continue;

    final rawSentences = trimmedPara.split(sentenceSplit);
    final startLen = paragraphs.length;

    for (final rawSentence in rawSentences) {
      if (rawSentence.trim().isEmpty) continue;

      final restoredSentence = rawSentence
          .replaceAll(placeholder, '.')
          .replaceAll(ellipsisPlaceholder, '...')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      final words = restoredSentence
          .split(' ')
          .where((w) => w.trim().isNotEmpty)
          .toList(growable: false);

      final tokens = words.map((w) => Token.fromWord(w)).toList(growable: false);

      if (tokens.isNotEmpty) {
        paragraphs.add(Paragraph(
          tokens: tokens,
          text: restoredSentence,
          globalStartIndex: currentGlobalIndex,
          paragraphIndex: realParagraphIndex,
        ));
        currentGlobalIndex += tokens.length;
      }
    }

    if (paragraphs.length > startLen) {
      // Mark only the last token of the final sentence in this real paragraph.
      final lastPara = paragraphs.last;
      final updatedTokens = List<Token>.from(lastPara.tokens);
      updatedTokens[updatedTokens.length - 1] =
          updatedTokens.last.copyWith(endsParagraph: true);
      paragraphs[paragraphs.length - 1] =
          lastPara.copyWith(tokens: List.unmodifiable(updatedTokens));
      realParagraphIndex++;
    }
  }

  return paragraphs;
}

/// Calculates the Optimal Recognition Point (ORP) index for a word.
int getORPIndex(String word) {
  if (word.length <= 1) return 0;
  if (word.length <= 5) return 1;
  if (word.length <= 9) return 2;
  if (word.length <= 13) return 3;
  return 4;
}

List<Token> tokenizeText(String input) {
  final paras = paragraphize(input);
  return paras.expand((p) => p.tokens).toList(growable: false);
}

Duration baseDelayForWpm(int wpm) {
  final clamped = wpm.clamp(100, 2500);
  return Duration(milliseconds: (60000 / clamped).round());
}

/// Smooth logarithmic word-length multiplier so longer words gain gentle dwell time.
double wordLengthFactor(String word, {bool adaptiveWordLength = true}) {
  if (!adaptiveWordLength) return 1.0;
  final core = word.replaceAll(_outerPunctuationPattern, '');
  final len = core.isEmpty ? word.length : core.length;
  if (len <= 5) return 1.0;
  final factor = 1.0 + math.log(1 + (len - 5) / 4.0) * 0.26;
  return factor.clamp(1.0, 1.50);
}

Duration adjustDelay(
  String word,
  Duration base, {
  bool pauseOnPunctuation = true,
  bool endsParagraph = false,
  double commaScale = 1.45,
  double sentenceScale = 2.10,
  double paragraphScale = 2.80,
  bool adaptiveWordLength = true,
  bool useCognitiveFloor = true,
}) {
  final lenFactor =
      wordLengthFactor(word, adaptiveWordLength: adaptiveWordLength);
  var ms = base.inMilliseconds * lenFactor;
  var floorMs = 0;

  if (pauseOnPunctuation) {
    if (endsParagraph) {
      ms *= paragraphScale;
      if (useCognitiveFloor) floorMs = 340;
    } else if (_sentenceEndPattern.hasMatch(word)) {
      ms *= sentenceScale;
      if (useCognitiveFloor) floorMs = 220;
    } else if (_clauseBreakPattern.hasMatch(word)) {
      ms *= commaScale;
      if (useCognitiveFloor) floorMs = 120;
    }
  }

  return Duration(milliseconds: math.max(ms.round(), floorMs));
}

/// Computes the total dwell duration for a single-word or grouped RSVP [chunk].
///
/// Sums `base * wordLengthFactor` across tokens, applies a 0.90 perceptual
/// grouping factor when `chunk.length >= 2`, and applies the trailing token's
/// punctuation or paragraph pause scale once.
Duration adjustChunkDelay(
  List<Token> chunk,
  Duration base, {
  bool pauseOnPunctuation = true,
  double commaScale = 1.45,
  double sentenceScale = 2.10,
  double paragraphScale = 2.80,
  bool adaptiveWordLength = true,
  bool useCognitiveFloor = true,
}) {
  if (chunk.isEmpty) return base;
  if (chunk.length == 1) {
    final token = chunk.first;
    return adjustDelay(
      token.word,
      base,
      pauseOnPunctuation: pauseOnPunctuation,
      endsParagraph: token.endsParagraph,
      commaScale: commaScale,
      sentenceScale: sentenceScale,
      paragraphScale: paragraphScale,
      adaptiveWordLength: adaptiveWordLength,
      useCognitiveFloor: useCognitiveFloor,
    );
  }

  var sumMs = 0.0;
  for (final token in chunk) {
    sumMs += base.inMilliseconds *
        wordLengthFactor(token.word, adaptiveWordLength: adaptiveWordLength);
  }
  sumMs *= 0.90;

  final last = chunk.last;
  var floorMs = 0;
  if (pauseOnPunctuation) {
    if (last.endsParagraph) {
      sumMs *= paragraphScale;
      if (useCognitiveFloor) floorMs = 340;
    } else if (_sentenceEndPattern.hasMatch(last.word)) {
      sumMs *= sentenceScale;
      if (useCognitiveFloor) floorMs = 220;
    } else if (_clauseBreakPattern.hasMatch(last.word)) {
      sumMs *= commaScale;
      if (useCognitiveFloor) floorMs = 120;
    }
  }

  return Duration(milliseconds: math.max(sumMs.round(), floorMs));
}
