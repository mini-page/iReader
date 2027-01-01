import 'dart:typed_data';

import '../document_models.dart';
import '../text_decoding.dart';

const Set<String> _ignoredRtfDestinations = {
  'fonttbl',
  'colortbl',
  'expandedcolortbl',
  'stylesheet',
  'pict',
  'info',
  'header',
  'headerl',
  'headerr',
  'headerf',
  'footer',
  'footerl',
  'footerr',
  'footerf',
  'listtable',
  'listoverridetable',
  'revtbl',
  'rsidtbl',
  'generator',
  'xmlnstbl',
  'themedata',
  'colorschememapping',
  'latentstyles',
  'object',
  'fldinst',
  'pntext',
  'pntxta',
  'pntxtb',
  'background',
  'datastore',
  'mmathpr',
  'pgptbl',
  'defchp',
  'defpap',
  'ftnsep',
  'ftnsepc',
  'aftnsep',
  'aftnsepc',
  'annotation',
  'atnid',
  'atnauthor',
  'atndate',
  'shpinst',
  'shppict',
  'nonshppict',
};

class _RtfState {
  bool ignorable;
  int ucSkip;
  int skipChars;

  _RtfState({
    required this.ignorable,
    required this.ucSkip,
    this.skipChars = 0,
  });

  _RtfState copy() => _RtfState(
        ignorable: ignorable,
        ucSkip: ucSkip,
        skipChars: skipChars,
      );
}

RawParseOutput parseRtfBytes(Uint8List bytes, String fallbackTitle) {
  final raw = decodeBytesSmart(bytes);
  final plain = extractRtfText(raw);
  final sections = plain.isEmpty
      ? const <DocumentSection>[]
      : [DocumentSection(title: fallbackTitle, text: plain)];

  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: fallbackTitle,
        format: DocumentFormat.rtf,
        pageOrSectionCount: sections.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: plain,
      wordCount: countWords(plain),
      extractNote:
          plain.isEmpty ? 'No readable text was found in this RTF file.' : null,
    ),
  );
}

/// Stack-based RTF tokenizer that ignores non-content destinations and decodes
/// `\uN`, `\'xx` (Windows-1252), `\par`, `\line`, and `\tab` tokens in O(n).
String extractRtfText(String rtf) {
  final out = StringBuffer();
  final stack = <_RtfState>[_RtfState(ignorable: false, ucSkip: 1)];
  var state = stack.last;
  var i = 0;
  final len = rtf.length;

  void emitChar(String ch) {
    if (state.skipChars > 0) {
      state.skipChars--;
      return;
    }
    if (!state.ignorable) {
      out.write(ch);
    }
  }

  void emitControlText(String text) {
    if (!state.ignorable) {
      out.write(text);
    }
  }

  while (i < len) {
    final code = rtf.codeUnitAt(i);

    if (code == 0x7B) {
      // '{'
      final next = state.copy()..skipChars = 0;
      stack.add(next);
      state = next;
      i++;
      continue;
    }

    if (code == 0x7D) {
      // '}'
      if (stack.length > 1) {
        stack.removeLast();
        state = stack.last;
      }
      i++;
      continue;
    }

    if (code == 0x5C) {
      // '\'
      i++;
      if (i >= len) break;
      final nextCode = rtf.codeUnitAt(i);

      // Control symbol escapes
      if (nextCode == 0x5C || nextCode == 0x7B || nextCode == 0x7D) {
        emitChar(String.fromCharCode(nextCode));
        i++;
        continue;
      }
      if (nextCode == 0x2A) {
        // '\*' ignorable destination marker
        state.ignorable = true;
        i++;
        continue;
      }
      if (nextCode == 0x7E) {
        // '\~' non-breaking space
        emitChar(' ');
        i++;
        continue;
      }
      if (nextCode == 0x5F) {
        // '\_' non-breaking hyphen
        emitChar('-');
        i++;
        continue;
      }
      if (nextCode == 0x2D) {
        // '\-' optional hyphen
        i++;
        continue;
      }
      if (nextCode == 0x0A || nextCode == 0x0D) {
        // '\<newline>' acts as \par in RTF
        emitControlText('\n\n');
        i++;
        continue;
      }
      if (nextCode == 0x27) {
        // Hex escape: \'xx
        if (i + 2 < len) {
          final hex = rtf.substring(i + 1, i + 3);
          final value = int.tryParse(hex, radix: 16);
          if (value != null) {
            emitChar(String.fromCharCode(decodeWin1252Byte(value)));
          }
          i += 3;
        } else {
          i++;
        }
        continue;
      }

      // Control word: [a-zA-Z]+ optionally followed by signed integer
      final wordStart = i;
      while (i < len && _isAsciiLetter(rtf.codeUnitAt(i))) {
        i++;
      }
      final word = rtf.substring(wordStart, i);
      if (word.isEmpty) {
        i++;
        continue;
      }

      final numStart = i;
      if (i < len && rtf.codeUnitAt(i) == 0x2D) {
        // Leading '-'
        i++;
      }
      while (i < len && _isAsciiDigit(rtf.codeUnitAt(i))) {
        i++;
      }
      final numStr = rtf.substring(numStart, i);
      final param =
          numStr.isNotEmpty && numStr != '-' ? int.tryParse(numStr) : null;

      // Consume single trailing delimiter space.
      if (i < len && rtf.codeUnitAt(i) == 0x20) {
        i++;
      }

      final lowerWord = word.toLowerCase();
      if (_ignoredRtfDestinations.contains(lowerWord)) {
        state.ignorable = true;
        continue;
      }

      switch (lowerWord) {
        case 'uc':
          if (param != null && param >= 0) {
            state.ucSkip = param;
          }
        case 'u':
          if (param != null) {
            final codeUnit = param < 0 ? (param + 65536) & 0xFFFF : param;
            if (!state.ignorable && codeUnit != 0) {
              out.writeCharCode(codeUnit);
            }
            state.skipChars = state.ucSkip;
          }
        case 'par':
          emitControlText('\n\n');
        case 'line':
        case 'row':
          emitControlText('\n');
        case 'tab':
        case 'cell':
          emitControlText('\t');
        case 'emdash':
          emitControlText('—');
        case 'endash':
          emitControlText('–');
        case 'emspace':
        case 'enspace':
        case 'qmspace':
          emitControlText(' ');
        case 'lquote':
          emitControlText('‘');
        case 'rquote':
          emitControlText('’');
        case 'ldblquote':
          emitControlText('“');
        case 'rdblquote':
          emitControlText('”');
        case 'bullet':
          emitControlText('•');
        default:
          break;
      }
      continue;
    }

    // Ignore unescaped CR/LF in RTF source.
    if (code == 0x0A || code == 0x0D) {
      i++;
      continue;
    }

    emitChar(String.fromCharCode(code));
    i++;
  }

  return normalizeParagraphs(out.toString());
}

bool _isAsciiLetter(int code) =>
    (code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A);

bool _isAsciiDigit(int code) => code >= 0x30 && code <= 0x39;
