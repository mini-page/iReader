import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// Decodes raw bytes using BOM inspection (UTF-16 LE/BE, UTF-8) with Latin-1
/// fallback for legacy encodings.
String decodeBytesSmart(Uint8List bytes) {
  if (bytes.isEmpty) return '';

  if (bytes.length >= 2) {
    // UTF-16 LE BOM
    if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
      final length = (bytes.length - 2) ~/ 2;
      final units = Uint16List(length);
      for (var i = 0; i < length; i++) {
        final offset = 2 + (i * 2);
        units[i] = bytes[offset] | (bytes[offset + 1] << 8);
      }
      return String.fromCharCodes(units);
    }
    // UTF-16 BE BOM
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
      final length = (bytes.length - 2) ~/ 2;
      final units = Uint16List(length);
      for (var i = 0; i < length; i++) {
        final offset = 2 + (i * 2);
        units[i] = (bytes[offset] << 8) | bytes[offset + 1];
      }
      return String.fromCharCodes(units);
    }
  }

  try {
    final text = utf8.decode(bytes);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  } on FormatException {
    return latin1.decode(bytes, allowInvalid: true);
  }
}

/// Maps a single Windows-1252 byte to its Unicode code point.
int decodeWin1252Byte(int byte) {
  return switch (byte) {
    0x80 => 0x20AC, // €
    0x82 => 0x201A, // ‚
    0x83 => 0x0192, // ƒ
    0x84 => 0x201E, // „
    0x85 => 0x2026, // …
    0x86 => 0x2020, // †
    0x87 => 0x2021, // ‡
    0x88 => 0x02C6, // ˆ
    0x89 => 0x2030, // ‰
    0x8A => 0x0160, // Š
    0x8B => 0x2039, // ‹
    0x8C => 0x0152, // Œ
    0x8E => 0x017D, // Ž
    0x91 => 0x2018, // ‘
    0x92 => 0x2019, // ’
    0x93 => 0x201C, // “
    0x94 => 0x201D, // ”
    0x95 => 0x2022, // •
    0x96 => 0x2013, // –
    0x97 => 0x2014, // —
    0x98 => 0x02DC, // ˜
    0x99 => 0x2122, // ™
    0x9A => 0x0161, // š
    0x9B => 0x203A, // ›
    0x9C => 0x0153, // œ
    0x9E => 0x017E, // ž
    0x9F => 0x0178, // Ÿ
    _ => byte,
  };
}

String cleanWhitespace(String input) {
  return input.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String normalizeParagraphs(String input) {
  if (input.isEmpty) return '';
  final unified = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final lines = unified.split('\n');
  final out = StringBuffer();
  var blankCount = 0;

  for (final rawLine in lines) {
    final cleaned = rawLine.replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim();
    if (cleaned.isEmpty) {
      if (out.isNotEmpty) blankCount++;
      continue;
    }
    if (out.isNotEmpty) {
      out.write(blankCount >= 1 ? '\n\n' : '\n');
    }
    out.write(cleaned);
    blankCount = 0;
  }
  return out.toString().trim();
}

String decodeHtmlEntities(String input) {
  if (!input.contains('&')) return input;
  return html_parser.parseFragment(input).text ?? input;
}

const Set<String> _htmlBlockTags = {
  'p',
  'div',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'li',
  'blockquote',
  'section',
  'article',
  'main',
  'header',
  'footer',
  'tr',
  'pre',
  'dd',
  'dt',
  'figcaption',
};

const Set<String> _htmlIgnoredTags = {
  'script',
  'style',
  'head',
  'svg',
  'noscript',
  'iframe',
  'object',
  'embed',
  'template',
};

/// Extracts paragraph-separated plain text from an HTML element subtree.
String extractHtmlParagraphs(dom.Element? root, {bool skipNav = false}) {
  if (root == null) return '';

  final buffer = StringBuffer();

  void visit(dom.Node node) {
    if (node is dom.Element) {
      final tag = node.localName?.toLowerCase() ?? '';
      if (_htmlIgnoredTags.contains(tag)) return;
      if (skipNav && tag == 'nav') return;

      if (tag == 'br') {
        buffer.write('\n');
        return;
      }
      if (tag == 'hr') {
        buffer.write('\n\n');
        return;
      }

      final isBlock = _htmlBlockTags.contains(tag);
      if (isBlock && buffer.isNotEmpty) {
        buffer.write('\n\n');
      }

      for (final child in node.nodes) {
        visit(child);
      }

      if (tag == 'td' || tag == 'th') {
        buffer.write(' ');
      } else if (isBlock) {
        buffer.write('\n\n');
      }
    } else if (node is dom.Text) {
      buffer.write(node.text);
    }
  }

  visit(root);

  return buffer
      .toString()
      .split(RegExp(r'\n{2,}'))
      .map(cleanWhitespace)
      .where((p) => p.isNotEmpty)
      .join('\n\n');
}

String? extractHtmlHeading(dom.Document doc) {
  for (final tag in ['h1', 'h2', 'h3', 'title']) {
    final el = doc.querySelector(tag);
    final txt = cleanWhitespace(el?.text ?? '');
    if (txt.isNotEmpty && txt.length <= 140) return txt;
  }
  return null;
}

({String? title, String text}) extractHtmlDocumentText(
  String rawHtml, {
  bool stripNav = true,
}) {
  final doc = html_parser.parse(rawHtml);
  final title = extractHtmlHeading(doc);
  final text = extractHtmlParagraphs(doc.body, skipNav: stripNav);
  return (title: title, text: text);
}
