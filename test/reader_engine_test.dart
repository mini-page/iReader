import 'package:flutter_test/flutter_test.dart';
import 'package:red_reader/features/bookmarks/domain/bookmark.dart';
import 'package:red_reader/features/bookmarks/domain/bookmark_markdown.dart';
import 'package:red_reader/features/reader/domain/reader_engine.dart';
import 'package:red_reader/features/reader/domain/smart_chunk.dart';

void main() {
  test('orp index rules', () {
    expect(getORPIndex('a'), 0);
    expect(getORPIndex('word'), 1);
    expect(getORPIndex('reading'), 2);
    expect(getORPIndex('elevencharsx'), 3);
  });

  test('tokenizer normalizes spaces', () {
    final tokens = tokenizeText('hello   world');
    expect(tokens.length, 2);
    expect(tokens.first.word, 'hello');
  });

  test('paragraphize marks true paragraph endings and paragraphIndex', () {
    final paras = paragraphize(
      'First sentence. Second sentence.\n\nThird sentence!',
    );
    expect(paras.length, 3);

    expect(paras[0].paragraphIndex, 0);
    expect(paras[0].tokens.last.endsParagraph, isFalse);

    expect(paras[1].paragraphIndex, 0);
    expect(paras[1].tokens.last.endsParagraph, isTrue);

    expect(paras[2].paragraphIndex, 1);
    expect(paras[2].tokens.last.endsParagraph, isTrue);
  });

  test('timing adjustment with cognitive floors and logarithmic word curve', () {
    const base = Duration(milliseconds: 100);
    // Clause pause (145ms >= 120ms floor)
    expect(adjustDelay('hello,', base).inMilliseconds, 145);
    // Sentence pause hits 220ms cognitive floor at 600 WPM
    expect(adjustDelay('hello.', base).inMilliseconds, 220);
    expect(
      adjustDelay('hello.', base, useCognitiveFloor: false).inMilliseconds,
      210,
    );
    // Paragraph pause hits 340ms cognitive floor at 600 WPM
    expect(
      adjustDelay('hello.', base, endsParagraph: true).inMilliseconds,
      340,
    );
    expect(
      adjustDelay(
        'hello.',
        base,
        endsParagraph: true,
        useCognitiveFloor: false,
      ).inMilliseconds,
      280,
    );
    // Smooth logarithmic curve for long word ('extraordinary', len 13)
    final longMs = adjustDelay('extraordinary', base).inMilliseconds;
    expect(longMs, greaterThan(120));
    expect(longMs, lessThan(145));
  });

  test('granular pause scales and adaptiveWordLength toggle', () {
    const base = Duration(milliseconds: 200);
    expect(
      adjustDelay('word,', base, commaScale: 1.8, useCognitiveFloor: false)
          .inMilliseconds,
      360,
    );
    expect(
      adjustDelay('word.', base, sentenceScale: 2.5, useCognitiveFloor: false)
          .inMilliseconds,
      500,
    );
    expect(
      adjustDelay(
        'word.',
        base,
        endsParagraph: true,
        paragraphScale: 3.2,
        useCognitiveFloor: false,
      ).inMilliseconds,
      640,
    );
    expect(
      adjustDelay(
        'extraordinary',
        base,
        adaptiveWordLength: false,
        useCognitiveFloor: false,
      ).inMilliseconds,
      200,
    );
  });

  test('adjustChunkDelay groups tokens and applies trailing pause once', () {
    const base = Duration(milliseconds: 200);
    final chunk = [
      Token.fromWord('hello,'),
      Token.fromWord('world.', endsParagraph: true),
    ];
    // (200 + 200) * 0.90 * 2.80 = 1008ms
    expect(
      adjustChunkDelay(chunk, base, useCognitiveFloor: false).inMilliseconds,
      1008,
    );
    // Single-token chunk delegates identically to adjustDelay
    final single = [Token.fromWord('hello.')];
    expect(
      adjustChunkDelay(single, base).inMilliseconds,
      adjustDelay('hello.', base).inMilliseconds,
    );
  });

  test('smart phrase anchor balances focal letter', () {
    const p1 = 'the book is';
    expect(p1[resolvePhraseAnchorIndex(p1)], 'o');
    expect(resolvePhraseAnchorIndex(p1), 5);

    const p2 = 'never mind';
    expect(p2[resolvePhraseAnchorIndex(p2)], 'r');
    expect(resolvePhraseAnchorIndex(p2), 4);

    const p3 = 'can help you';
    expect(p3[resolvePhraseAnchorIndex(p3)], 'e');
    expect(resolvePhraseAnchorIndex(p3), 5);
  });

  test('bookmark markdown formatter sorts and uses snippets/fallbacks', () {
    final b2 = Bookmark(
      id: 's1_12',
      word: 'cadence',
      index: 12,
      sessionId: 's1',
      sessionTitle: 'Focus Notes',
      createdAt: DateTime(2027, 1, 1),
    );
    final b1 = Bookmark(
      id: 's1_3',
      word: 'rhythm',
      index: 3,
      sessionId: 's1',
      sessionTitle: 'Focus Notes',
      createdAt: DateTime(2027, 1, 1),
      contextSnippet: 'Good rhythm keeps the eyes relaxed.',
    );

    final md = formatSessionBookmarksMarkdown(
      'Focus Notes',
      [b2, b1],
      fallbackSnippets: {'s1_12': 'Natural cadence avoids fatigue.'},
    );

    expect(md, contains('# Focus Notes'));
    expect(md, contains('2 bookmarks'));
    final idxRhythm = md.indexOf('**rhythm**');
    final idxCadence = md.indexOf('**cadence**');
    expect(idxRhythm, lessThan(idxCadence));
    expect(md, contains('> Good rhythm keeps the eyes relaxed.'));
    expect(md, contains('> Natural cadence avoids fatigue.'));
    expect(sanitizeMarkdownFileName('Focus Notes: Ch. 1!'),
        'focus_notes_ch_1_bookmarks.md');
  });
}
