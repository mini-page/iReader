class Token {
  final String word;
  final int orpIndex;
  final String prefix;
  final String orpChar;
  final String suffix;

  const Token({
    required this.word,
    required this.orpIndex,
    required this.prefix,
    required this.orpChar,
    required this.suffix,
  });

  factory Token.fromWord(String rawWord) {
    final clean = rawWord.trim();
    if (clean.isEmpty) {
      return const Token(
        word: '',
        orpIndex: 0,
        prefix: '',
        orpChar: '',
        suffix: '',
      );
    }
    final orp = getORPIndex(clean);
    final clampedOrp = orp.clamp(0, clean.length - 1);
    final prefix = clean.substring(0, clampedOrp);
    final orpChar = clean.substring(clampedOrp, clampedOrp + 1);
    final suffix = clampedOrp + 1 < clean.length ? clean.substring(clampedOrp + 1) : '';
    return Token(
      word: clean,
      orpIndex: clampedOrp,
      prefix: prefix,
      orpChar: orpChar,
      suffix: suffix,
    );
  }
}

class Paragraph {
  final List<Token> tokens;
  final String text;
  final int globalStartIndex;

  const Paragraph({
    required this.tokens,
    required this.text,
    required this.globalStartIndex,
  });
}

/// Sanitizes raw input text to remove markdown headers, citations, and OCR noise.
String sanitizeText(String input) {
  var text = input;
  // Fix common character encoding corruptions
  text = text.replaceAll('â€¢', '•')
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
    RegExp(r'\[(?:ar|ti|al|by|au|re|ve|length|offset):[^\]]*\]', caseSensitive: false),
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

  // Protect abbreviations and decimals before splitting
  final placeholder = '___DOT___';
  var processed = cleanInput;

  // Protect common abbreviations
  final abbrevPattern = RegExp(
    r'\b(Mr|Mrs|Ms|Dr|Prof|Sr|Jr|vs|etc|e\.g|i\.e|vol|dept|est|approx|fig|inc|corp|co|u\.s|a\.i|p\.m|a\.m)\.',
    caseSensitive: false,
  );
  processed = processed.replaceAllMapped(abbrevPattern, (m) => '${m.group(1)}$placeholder');

  // Protect numbers with decimals (e.g., 3.14, $10.50)
  processed = processed.replaceAllMapped(RegExp(r'(\d)\.(\d)'), (m) => '${m.group(1)}$placeholder${m.group(2)}');

  // Protect ellipses (...)
  processed = processed.replaceAll('...', '___ELLIPSIS___');

  // Split by sentence boundaries (. ! ? followed by whitespace or newline)
  final sentenceRegExp = RegExp(r'(?<=[.!?])\s+|\n{2,}');
  final rawSentences = processed.split(sentenceRegExp);

  List<Paragraph> paragraphs = [];
  int currentGlobalIndex = 0;

  for (final raw in rawSentences) {
    if (raw.trim().isEmpty) continue;

    // Restore protected characters
    final restoredSentence = raw
        .replaceAll(placeholder, '.')
        .replaceAll('___ELLIPSIS___', '...')
        .trim();

    final words = restoredSentence
        .split(RegExp(r'\s+'))
        .where((w) => w.trim().isNotEmpty)
        .toList(growable: false);

    final tokens = words.map((w) => Token.fromWord(w)).toList(growable: false);

    if (tokens.isNotEmpty) {
      paragraphs.add(Paragraph(
        tokens: tokens,
        text: restoredSentence,
        globalStartIndex: currentGlobalIndex,
      ));
      currentGlobalIndex += tokens.length;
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

Duration adjustDelay(String word, Duration base, {bool pauseOnPunctuation = true}) {
  if (pauseOnPunctuation) {
    // Full sentence endings get a natural breathing pause.
    if (RegExp(r'[.!?]["\x27\)\]]*$').hasMatch(word)) {
      return Duration(milliseconds: (base.inMilliseconds * 2.1).round());
    }
    // Clause breaks (comma, semicolon, colon, dashes) get a gentler cadence pause.
    if (RegExp(r'[,;:—–]["\x27\)\]]*$').hasMatch(word)) {
      return Duration(milliseconds: (base.inMilliseconds * 1.45).round());
    }
  }
  if (word.length > 10) {
    return Duration(milliseconds: (base.inMilliseconds * 1.2).round());
  }
  return base;
}
