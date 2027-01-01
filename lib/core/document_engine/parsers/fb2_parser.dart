import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../document_models.dart';
import '../safe_zip_reader.dart';
import '../text_decoding.dart';

RawParseOutput parseFb2Bytes(Uint8List bytes, String fallbackTitle) {
  if (_isZipHeader(bytes)) {
    final reader = SafeZipReader.fromBytes(bytes);
    try {
      final fb2Entry = reader.entryNames.firstWhere(
        (k) => k.endsWith('.fb2'),
        orElse: () => '',
      );
      if (fb2Entry.isEmpty) {
        throw const DocumentException.corrupted(
          'FB2 archive does not contain an .fb2 file.',
        );
      }
      final fb2Bytes = reader.readBytes(fb2Entry);
      if (fb2Bytes == null || fb2Bytes.isEmpty) {
        throw const DocumentException.corrupted('FB2 entry inside archive is empty.');
      }
      return _parseFb2Xml(decodeBytesSmart(fb2Bytes), fallbackTitle);
    } finally {
      reader.close();
    }
  }

  return _parseFb2Xml(decodeBytesSmart(bytes), fallbackTitle);
}

RawParseOutput parseFb2File(String filePath, String fallbackTitle) {
  final name = fileNameFromPath(filePath);
  if (name.toLowerCase().endsWith('.zip')) {
    final reader = SafeZipReader.openFile(filePath);
    try {
      final fb2Entry = reader.entryNames.firstWhere(
        (k) => k.endsWith('.fb2'),
        orElse: () => '',
      );
      if (fb2Entry.isEmpty) {
        throw const DocumentException.corrupted(
          'FB2 archive does not contain an .fb2 file.',
        );
      }
      final fb2Text = reader.readText(fb2Entry);
      if (fb2Text == null || fb2Text.trim().isEmpty) {
        throw const DocumentException.corrupted('FB2 entry inside archive is empty.');
      }
      return _parseFb2Xml(fb2Text, fallbackTitle);
    } finally {
      reader.close();
    }
  }

  // Fallback for callers passing bytes or non-zip files is handled via bytes.
  throw const DocumentException.ioError('Use parseFb2Bytes for plain FB2 files.');
}

bool _isZipHeader(Uint8List bytes) {
  return bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      bytes[2] == 0x03 &&
      bytes[3] == 0x04;
}

/// Linear-time `<binary>...</binary>` stripper so embedded base64 cover/image
/// blobs never inflate XML parsing memory.
String _stripBinaryElements(String xml) {
  final lower = xml.toLowerCase();
  final buffer = StringBuffer();
  var cursor = 0;

  while (cursor < xml.length) {
    final start = lower.indexOf('<binary', cursor);
    if (start < 0) {
      buffer.write(xml.substring(cursor));
      break;
    }

    buffer.write(xml.substring(cursor, start));

    final closeTag = lower.indexOf('</binary>', start);
    if (closeTag < 0) {
      // Malformed unclosed binary tag: drop to end safely.
      break;
    }
    cursor = closeTag + '</binary>'.length;
  }

  return buffer.toString();
}

RawParseOutput _parseFb2Xml(String rawXml, String fallbackTitle) {
  final stripped = _stripBinaryElements(rawXml).trimLeft();
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(stripped);
  } on XmlException catch (e) {
    throw DocumentException.corrupted(
      'Malformed FictionBook (FB2) XML.',
      cause: e,
    );
  }

  var bookTitle = fallbackTitle;
  String? bookAuthor;

  final description = _firstChildByLocal(doc.rootElement, 'description');
  final titleInfo =
      description != null ? _firstChildByLocal(description, 'title-info') : null;
  if (titleInfo != null) {
    final rawTitle = _firstChildByLocal(titleInfo, 'book-title')?.innerText;
    final cleanedTitle = cleanWhitespace(rawTitle ?? '');
    if (cleanedTitle.isNotEmpty) bookTitle = cleanedTitle;

    final authorEl = _firstChildByLocal(titleInfo, 'author');
    if (authorEl != null) {
      final parts = <String>[];
      for (final tag in ['first-name', 'middle-name', 'last-name']) {
        final v = cleanWhitespace(_firstChildByLocal(authorEl, tag)?.innerText ?? '');
        if (v.isNotEmpty) parts.add(v);
      }
      if (parts.isEmpty) {
        final nick =
            cleanWhitespace(_firstChildByLocal(authorEl, 'nickname')?.innerText ?? '');
        if (nick.isNotEmpty) parts.add(nick);
      }
      if (parts.isNotEmpty) bookAuthor = parts.join(' ');
    }
  }

  final sections = <DocumentSection>[];
  for (final body in doc.rootElement.childElements) {
    if (body.name.local.toLowerCase() != 'body') continue;
    final bodyName = (body.getAttribute('name') ?? '').toLowerCase();
    if (bodyName == 'notes') continue;
    _collectBodySections(body, sections);
  }

  // Fallback if body had no <section> wrappers.
  if (sections.isEmpty) {
    for (final body in doc.rootElement.childElements) {
      if (body.name.local.toLowerCase() != 'body') continue;
      final paras = <String>[];
      _collectBlockParagraphs(body, paras);
      if (paras.isNotEmpty) {
        sections.add(DocumentSection(
          title: bookTitle,
          text: paras.join('\n\n'),
        ));
      }
    }
  }

  final fullText = joinSectionsText(sections);
  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: bookTitle,
        author: bookAuthor,
        format: DocumentFormat.fb2,
        pageOrSectionCount: sections.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: fullText,
      wordCount: countWords(fullText),
      extractNote: sections.isEmpty
          ? 'No readable text was found in this FB2 file.'
          : null,
    ),
  );
}

void _collectBodySections(XmlElement container, List<DocumentSection> out) {
  final childSections = container.childElements
      .where((e) => e.name.local.toLowerCase() == 'section')
      .toList(growable: false);

  if (childSections.isEmpty) {
    final title = _extractFb2Title(container) ?? 'Section ${out.length + 1}';
    final paras = <String>[];
    _collectBlockParagraphs(container, paras);
    if (paras.isNotEmpty) {
      out.add(DocumentSection(title: title, text: paras.join('\n\n')));
    }
    return;
  }

  for (final sec in childSections) {
    final hasNested = sec.childElements
        .any((e) => e.name.local.toLowerCase() == 'section');
    if (hasNested) {
      final introParas = <String>[];
      for (final child in sec.childElements) {
        final local = child.name.local.toLowerCase();
        if (local == 'section' || local == 'title') continue;
        _collectBlockParagraphsFromNode(child, introParas);
      }
      if (introParas.isNotEmpty) {
        out.add(DocumentSection(
          title: _extractFb2Title(sec) ?? 'Section ${out.length + 1}',
          text: introParas.join('\n\n'),
        ));
      }
      _collectBodySections(sec, out);
    } else {
      final title = _extractFb2Title(sec) ?? 'Section ${out.length + 1}';
      final paras = <String>[];
      _collectBlockParagraphs(sec, paras);
      if (paras.isNotEmpty) {
        out.add(DocumentSection(title: title, text: paras.join('\n\n')));
      }
    }
  }
}

String? _extractFb2Title(XmlElement section) {
  final titleEl = _firstChildByLocal(section, 'title');
  if (titleEl == null) return null;
  final parts = <String>[];
  for (final el in titleEl.childElements) {
    final txt = cleanWhitespace(el.innerText);
    if (txt.isNotEmpty) parts.add(txt);
  }
  final joined = parts.isNotEmpty
      ? parts.join(' — ')
      : cleanWhitespace(titleEl.innerText);
  return joined.isEmpty ? null : joined;
}

void _collectBlockParagraphs(XmlElement container, List<String> out) {
  for (final child in container.childElements) {
    final local = child.name.local.toLowerCase();
    if (local == 'title' || local == 'image' || local == 'section') continue;
    _collectBlockParagraphsFromNode(child, out);
  }
}

void _collectBlockParagraphsFromNode(XmlElement el, List<String> out) {
  final local = el.name.local.toLowerCase();
  switch (local) {
    case 'p':
    case 'subtitle':
    case 'text-author':
      final txt = cleanWhitespace(el.innerText);
      if (txt.isNotEmpty) out.add(txt);
    case 'stanza':
      final lines = el.childElements
          .where((c) => c.name.local.toLowerCase() == 'v')
          .map((v) => cleanWhitespace(v.innerText))
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
      if (lines.isNotEmpty) out.add(lines.join('\n'));
    case 'cite':
    case 'epigraph':
    case 'poem':
    case 'annotation':
      for (final child in el.childElements) {
        _collectBlockParagraphsFromNode(child, out);
      }
    case 'table':
      for (final row in el.childElements) {
        final cells = row.childElements
            .map((c) => cleanWhitespace(c.innerText))
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
        if (cells.isNotEmpty) out.add(cells.join(' | '));
      }
    default:
      break;
  }
}

XmlElement? _firstChildByLocal(XmlElement parent, String localName) {
  final target = localName.toLowerCase();
  for (final child in parent.childElements) {
    if (child.name.local.toLowerCase() == target) return child;
  }
  return null;
}
