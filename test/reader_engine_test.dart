import 'package:flutter_test/flutter_test.dart';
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

  test('timing adjustment for punctuation and clauses', () {
    const base = Duration(milliseconds: 100);
    expect(adjustDelay('hello,', base).inMilliseconds, 145);
    expect(adjustDelay('hello.', base).inMilliseconds, 210);
    expect(adjustDelay('extraordinary', base).inMilliseconds, 120);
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
}
