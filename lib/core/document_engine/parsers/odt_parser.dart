import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../document_models.dart';
import '../safe_zip_reader.dart';
import '../text_decoding.dart';

RawParseOutput parseOdtBytes(Uint8List bytes, String fallbackTitle) {
  final reader = SafeZipReader.fromBytes(bytes);
  try {
    return _parseOdtReader(reader, fallbackTitle);
  } finally {
    reader.close();
  }
}

RawParseOutput parseOdtFile(String filePath, String fallbackTitle) {
  final reader = SafeZipReader.openFile(filePath);
  try {
    return _parseOdtReader(reader, fallbackTitle);
  } finally {
    reader.close();
  }
}

RawParseOutput _parseOdtReader(SafeZipReader reader, String fallbackTitle) {
  _checkOdtEncryption(reader);

  final contentXml = reader.readText('content.xml');
  if (contentXml == null || contentXml.trim().isEmpty) {
    throw const DocumentException.corrupted('ODT file is missing content.xml.');
  }

  final meta = _readOdtMeta(reader);
  final docTitle = meta.title ?? fallbackTitle;

  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(contentXml);
  } on XmlException catch (e) {
    throw DocumentException.corrupted(
      'Malformed content.xml inside ODT.',
      cause: e,
    );
  }

  final body = _findDescendantByLocal(doc.rootElement, 'text') ??
      _findDescendantByLocal(doc.rootElement, 'body') ??
      doc.rootElement;

  final sections = <DocumentSection>[];
  var currentTitle = docTitle;
  final currentParagraphs = <String>[];

  void flushSection() {
    if (currentParagraphs.isEmpty) return;
    sections.add(DocumentSection(
      title: currentTitle,
      text: currentParagraphs.join('\n\n'),
    ));
    currentParagraphs.clear();
  }

  void visitBlock(XmlElement el) {
    final local = el.name.local;
    if (local == 'annotation' || local == 'note-body' || local == 'forms') {
      return;
    }

    if (local == 'h') {
      final text = normalizeParagraphs(_extractOdtInlineText(el));
      if (text.isEmpty) return;
      final levelAttr =
          el.getAttribute('text:outline-level') ?? el.getAttribute('outline-level');
      final level = int.tryParse(levelAttr ?? '') ?? 1;
      if (level <= 2) {
        flushSection();
        currentTitle = cleanWhitespace(text);
      } else {
        currentParagraphs.add(cleanWhitespace(text));
      }
      return;
    }

    if (local == 'p') {
      final text = normalizeParagraphs(_extractOdtInlineText(el));
      if (text.isNotEmpty) {
        currentParagraphs.add(text);
      }
      return;
    }

    for (final child in el.childElements) {
      visitBlock(child);
    }
  }

  for (final child in body.childElements) {
    visitBlock(child);
  }
  flushSection();

  final fullText = joinSectionsText(sections);
  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: docTitle,
        author: meta.author,
        format: DocumentFormat.odt,
        pageOrSectionCount: sections.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: fullText,
      wordCount: countWords(fullText),
      extractNote: sections.isEmpty
          ? 'No readable text was found in this ODT file.'
          : null,
    ),
  );
}

String _extractOdtInlineText(XmlNode node) {
  final buffer = StringBuffer();

  void visit(XmlNode current) {
    if (current is XmlText) {
      buffer.write(current.value);
      return;
    }
    if (current is XmlCDATA) {
      buffer.write(current.value);
      return;
    }
    if (current is XmlElement) {
      final local = current.name.local;
      if (local == 'annotation' || local == 'note') return;

      if (local == 's') {
        final countAttr =
            current.getAttribute('text:c') ?? current.getAttribute('c');
        final count = (int.tryParse(countAttr ?? '') ?? 1).clamp(1, 64);
        buffer.write(' ' * count);
        return;
      }
      if (local == 'tab') {
        buffer.write('\t');
        return;
      }
      if (local == 'line-break') {
        buffer.write('\n');
        return;
      }

      for (final child in current.children) {
        visit(child);
      }
    }
  }

  for (final child in node.children) {
    visit(child);
  }
  return buffer.toString();
}

void _checkOdtEncryption(SafeZipReader reader) {
  final manifest = reader.readText('meta-inf/manifest.xml');
  if (manifest == null || manifest.isEmpty) return;
  if (manifest.contains('encryption-data')) {
    throw const DocumentException.encrypted(
      'This ODT document is password-protected or encrypted.',
    );
  }
}

({String? title, String? author}) _readOdtMeta(SafeZipReader reader) {
  final metaXml = reader.readText('meta.xml');
  if (metaXml == null || metaXml.trim().isEmpty) {
    return (title: null, author: null);
  }
  try {
    final doc = XmlDocument.parse(metaXml);
    String? title;
    String? author;
    for (final el in doc.descendants.whereType<XmlElement>()) {
      final local = el.name.local.toLowerCase();
      if (local == 'title' && title == null) {
        final v = cleanWhitespace(el.innerText);
        if (v.isNotEmpty) title = v;
      } else if ((local == 'creator' || local == 'initial-creator') &&
          author == null) {
        final v = cleanWhitespace(el.innerText);
        if (v.isNotEmpty) author = v;
      }
    }
    return (title: title, author: author);
  } on XmlException {
    return (title: null, author: null);
  }
}

XmlElement? _findDescendantByLocal(XmlElement root, String localName) {
  for (final el in root.descendants.whereType<XmlElement>()) {
    if (el.name.local == localName) return el;
  }
  return null;
}
