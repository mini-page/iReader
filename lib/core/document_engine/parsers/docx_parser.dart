import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../document_models.dart';
import '../safe_zip_reader.dart';
import '../text_decoding.dart';

final RegExp _headingStyleRegex = RegExp(
  r'^(?:heading\s*([1-6])|title|subtitle)$',
  caseSensitive: false,
);

/// Parses a DOCX archive using [SafeZipReader] and `package:xml`.
///
/// Directly extracts `<w:p>`, `<w:t>`, `<w:tab>`, `<w:br>`, heading styles,
/// numbering, and `docProps/core.xml` metadata without calling `docx_to_text`
/// directly (which bypasses zip-bomb guards and calls `print(document)`).
RawParseOutput parseDocxBytes(Uint8List bytes, String fallbackTitle) {
  final reader = SafeZipReader.fromBytes(bytes);
  try {
    return _parseDocxReader(reader, fallbackTitle);
  } finally {
    reader.close();
  }
}

RawParseOutput parseDocxFile(String filePath, String fallbackTitle) {
  final reader = SafeZipReader.openFile(filePath);
  try {
    return _parseDocxReader(reader, fallbackTitle);
  } finally {
    reader.close();
  }
}

RawParseOutput _parseDocxReader(SafeZipReader reader, String fallbackTitle) {
  final docXml = reader.readText('word/document.xml');
  if (docXml == null || docXml.trim().isEmpty) {
    throw const DocumentException.corrupted(
      'DOCX file is missing word/document.xml.',
    );
  }

  final meta = _readCoreMetadata(reader);
  var title = meta.title ?? fallbackTitle;

  final XmlDocument document;
  try {
    document = XmlDocument.parse(docXml);
  } on XmlException catch (e) {
    throw DocumentException.corrupted(
      'Malformed word/document.xml inside DOCX.',
      cause: e,
    );
  }

  final body = _firstChildByLocal(document.rootElement, 'body') ??
      document.rootElement;

  final sections = <DocumentSection>[];
  var currentTitle = title;
  final currentParagraphs = <String>[];
  var lastNumId = '';
  var listCounter = 0;

  void flushSection() {
    if (currentParagraphs.isEmpty) return;
    sections.add(DocumentSection(
      title: currentTitle,
      text: currentParagraphs.join('\n\n'),
    ));
    currentParagraphs.clear();
  }

  void processParagraph(XmlElement p) {
    final pPr = _firstChildByLocal(p, 'pPr');
    final styleVal = pPr != null
        ? _firstChildByLocal(pPr, 'pStyle')?.getAttribute('w:val') ??
            _firstChildByLocal(pPr, 'pStyle')?.getAttribute('val')
        : null;

    var text = _extractDocxParagraphText(p);
    text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (text.isEmpty) return;

    final numPr = pPr != null ? _firstChildByLocal(pPr, 'numPr') : null;
    if (numPr != null) {
      final numIdEl = _firstChildByLocal(numPr, 'numId');
      final numId = numIdEl?.getAttribute('w:val') ?? numIdEl?.getAttribute('val');
      if (numId != null && numId.isNotEmpty) {
        if (numId != lastNumId) {
          listCounter = 0;
          lastNumId = numId;
        }
        listCounter++;
        text = '$listCounter. $text';
      }
    } else {
      lastNumId = '';
      listCounter = 0;
    }

    if (styleVal != null) {
      final headingMatch = _headingStyleRegex.firstMatch(styleVal.trim());
      if (headingMatch != null) {
        final normalizedStyle = styleVal.trim().toLowerCase();
        if (normalizedStyle == 'title' && meta.title == null && sections.isEmpty) {
          title = cleanWhitespace(text);
          currentTitle = title;
          return;
        }
        final level = int.tryParse(headingMatch.group(1) ?? '');
        if (level != null && level <= 2) {
          flushSection();
          currentTitle = cleanWhitespace(text);
          return;
        }
        currentParagraphs.add(cleanWhitespace(text));
        return;
      }
    }

    currentParagraphs.add(normalizeParagraphs(text));
  }

  void visitBodyNode(XmlElement el) {
    final local = el.name.local;
    if (local == 'p') {
      processParagraph(el);
    } else if (local == 'tbl') {
      for (final row in el.childElements) {
        if (row.name.local != 'tr') continue;
        final rowCells = <String>[];
        for (final cell in row.childElements) {
          if (cell.name.local != 'tc') continue;
          final cellParts = <String>[];
          for (final p in cell.childElements) {
            if (p.name.local == 'p') {
              final txt = cleanWhitespace(_extractDocxParagraphText(p));
              if (txt.isNotEmpty) cellParts.add(txt);
            }
          }
          if (cellParts.isNotEmpty) {
            rowCells.add(cellParts.join(' '));
          }
        }
        if (rowCells.isNotEmpty) {
          currentParagraphs.add(rowCells.join(' | '));
        }
      }
    } else if (local == 'sdt') {
      final content = _firstChildByLocal(el, 'sdtContent');
      if (content != null) {
        for (final child in content.childElements) {
          visitBodyNode(child);
        }
      }
    }
  }

  for (final child in body.childElements) {
    visitBodyNode(child);
  }
  flushSection();

  final fullText = joinSectionsText(sections);
  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: title,
        author: meta.author,
        format: DocumentFormat.docx,
        pageOrSectionCount: sections.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: fullText,
      wordCount: countWords(fullText),
      extractNote: sections.isEmpty
          ? 'No readable text was found in this DOCX file.'
          : null,
    ),
  );
}

String _extractDocxParagraphText(XmlElement paragraph) {
  final buffer = StringBuffer();

  void visit(XmlNode node) {
    if (node is XmlElement) {
      final local = node.name.local;
      if (local == 'del' || local == 'delText' || local == 'instrText') {
        return;
      }
      if (local == 't') {
        buffer.write(node.innerText);
        return;
      }
      if (local == 'tab') {
        buffer.write('\t');
        return;
      }
      if (local == 'br' || local == 'cr') {
        buffer.write('\n');
        return;
      }
      for (final child in node.children) {
        visit(child);
      }
    }
  }

  for (final child in paragraph.children) {
    visit(child);
  }
  return buffer.toString();
}

({String? title, String? author}) _readCoreMetadata(SafeZipReader reader) {
  final coreXml = reader.readText('docprops/core.xml');
  if (coreXml == null || coreXml.trim().isEmpty) {
    return (title: null, author: null);
  }
  try {
    final doc = XmlDocument.parse(coreXml);
    String? title;
    String? author;
    for (final el in doc.rootElement.childElements) {
      final local = el.name.local.toLowerCase();
      if (local == 'title') {
        final v = cleanWhitespace(el.innerText);
        if (v.isNotEmpty) title = v;
      } else if (local == 'creator') {
        final v = cleanWhitespace(el.innerText);
        if (v.isNotEmpty) author = v;
      }
    }
    return (title: title, author: author);
  } on XmlException {
    return (title: null, author: null);
  }
}

XmlElement? _firstChildByLocal(XmlElement parent, String localName) {
  for (final child in parent.childElements) {
    if (child.name.local == localName) return child;
  }
  return null;
}
