import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../document_models.dart';
import '../safe_zip_reader.dart';
import '../text_decoding.dart';

final RegExp _slidePathRegex = RegExp(r'^ppt/slides/slide(\d+)\.xml$');
final RegExp _notesPathRegex = RegExp(r'^ppt/notesslides/notesslide(\d+)\.xml$');

RawParseOutput parsePptxBytes(
  Uint8List bytes,
  String fallbackTitle, {
  bool includeSpeakerNotes = true,
}) {
  final reader = SafeZipReader.fromBytes(bytes);
  try {
    return _parsePptxReader(
      reader,
      fallbackTitle,
      includeSpeakerNotes: includeSpeakerNotes,
    );
  } finally {
    reader.close();
  }
}

RawParseOutput parsePptxFile(
  String filePath,
  String fallbackTitle, {
  bool includeSpeakerNotes = true,
}) {
  final reader = SafeZipReader.openFile(filePath);
  try {
    return _parsePptxReader(
      reader,
      fallbackTitle,
      includeSpeakerNotes: includeSpeakerNotes,
    );
  } finally {
    reader.close();
  }
}

RawParseOutput _parsePptxReader(
  SafeZipReader reader,
  String fallbackTitle, {
  required bool includeSpeakerNotes,
}) {
  final slideEntries = <({int number, String path})>[];
  final notesByNumber = <int, String>{};

  for (final name in reader.entryNames) {
    final slideMatch = _slidePathRegex.firstMatch(name);
    if (slideMatch != null) {
      final num = int.tryParse(slideMatch.group(1)!) ?? 0;
      slideEntries.add((number: num, path: name));
      continue;
    }
    final notesMatch = _notesPathRegex.firstMatch(name);
    if (notesMatch != null) {
      final num = int.tryParse(notesMatch.group(1)!) ?? 0;
      notesByNumber[num] = name;
    }
  }

  slideEntries.sort((a, b) => a.number.compareTo(b.number));
  if (slideEntries.isEmpty) {
    throw const DocumentException.corrupted(
      'PPTX file contains no readable slides.',
    );
  }

  final meta = _readCoreMetadata(reader);
  final sections = <DocumentSection>[];

  for (final slide in slideEntries) {
    final slideXml = reader.readText(slide.path);
    if (slideXml == null || slideXml.trim().isEmpty) continue;

    final extracted = _extractSlideContent(slideXml);
    final notesParts = <String>[];
    if (includeSpeakerNotes) {
      final notesPath =
          _findNotesPathFromRels(reader, slide.path) ?? notesByNumber[slide.number];
      if (notesPath != null && reader.containsEntry(notesPath)) {
        final notesXml = reader.readText(notesPath);
        if (notesXml != null && notesXml.trim().isNotEmpty) {
          notesParts.addAll(_extractNotesParagraphs(notesXml));
        }
      }
    }

    final bodyParts = <String>[...extracted.paragraphs];
    if (notesParts.isNotEmpty) {
      bodyParts.add('Notes:\n${notesParts.join('\n\n')}');
    }
    if (bodyParts.isEmpty && extracted.title == null) continue;

    final title = extracted.title ?? 'Slide ${slide.number}';
    final text = bodyParts.isEmpty ? title : bodyParts.join('\n\n');
    sections.add(DocumentSection(title: title, text: text));
  }

  final docTitle = meta.title ?? fallbackTitle;
  final fullText = joinSectionsText(sections);

  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: docTitle,
        author: meta.author,
        format: DocumentFormat.pptx,
        pageOrSectionCount: slideEntries.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: fullText,
      wordCount: countWords(fullText),
      extractNote: sections.isEmpty
          ? 'No readable text was found in this PPTX presentation.'
          : null,
    ),
  );
}

({String? title, List<String> paragraphs}) _extractSlideContent(String xml) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(xml);
  } on XmlException {
    return (title: null, paragraphs: const []);
  }

  String? slideTitle;
  final paragraphs = <String>[];

  for (final shape in doc.descendants.whereType<XmlElement>()) {
    if (shape.name.local != 'sp') continue;

    var isTitleShape = false;
    for (final el in shape.descendants.whereType<XmlElement>()) {
      if (el.name.local == 'ph') {
        final type = (el.getAttribute('type') ?? '').toLowerCase();
        if (type == 'title' || type == 'ctrtitle') {
          isTitleShape = true;
          break;
        }
      }
    }

    final shapeParagraphs = _extractDrawingParagraphs(shape);
    if (shapeParagraphs.isEmpty) continue;

    if (isTitleShape && slideTitle == null) {
      final candidate = cleanWhitespace(shapeParagraphs.join(' '));
      if (candidate.isNotEmpty && candidate.length <= 160) {
        slideTitle = candidate;
        continue;
      }
    }

    paragraphs.addAll(shapeParagraphs);
  }

  return (title: slideTitle, paragraphs: paragraphs);
}

List<String> _extractNotesParagraphs(String xml) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(xml);
  } on XmlException {
    return const [];
  }

  final out = <String>[];
  for (final shape in doc.descendants.whereType<XmlElement>()) {
    if (shape.name.local != 'sp') continue;
    var isSlideNumOrHeader = false;
    for (final el in shape.descendants.whereType<XmlElement>()) {
      if (el.name.local == 'ph') {
        final type = (el.getAttribute('type') ?? '').toLowerCase();
        if (type == 'sldnum' || type == 'hdr' || type == 'ftr' || type == 'dt' || type == 'sldimg') {
          isSlideNumOrHeader = true;
          break;
        }
      }
    }
    if (isSlideNumOrHeader) continue;
    out.addAll(_extractDrawingParagraphs(shape));
  }
  return out;
}

List<String> _extractDrawingParagraphs(XmlElement container) {
  final result = <String>[];
  for (final p in container.descendants.whereType<XmlElement>()) {
    if (p.name.local != 'p') continue;
    final buffer = StringBuffer();
    for (final node in p.descendants) {
      if (node is XmlElement) {
        final local = node.name.local;
        if (local == 't') {
          buffer.write(node.innerText);
        } else if (local == 'br') {
          buffer.write('\n');
        } else if (local == 'tab') {
          buffer.write('\t');
        }
      }
    }
    final cleaned = normalizeParagraphs(buffer.toString());
    if (cleaned.isNotEmpty) result.add(cleaned);
  }
  return result;
}

String? _findNotesPathFromRels(SafeZipReader reader, String slidePath) {
  final slash = slidePath.lastIndexOf('/');
  if (slash < 0) return null;
  final dir = slidePath.substring(0, slash);
  final file = slidePath.substring(slash + 1);
  final relsPath = '$dir/_rels/$file.rels';
  final relsXml = reader.readText(relsPath);
  if (relsXml == null || relsXml.isEmpty) return null;

  try {
    final doc = XmlDocument.parse(relsXml);
    for (final rel in doc.descendants.whereType<XmlElement>()) {
      if (rel.name.local.toLowerCase() != 'relationship') continue;
      final type = (rel.getAttribute('Type') ?? '').toLowerCase();
      final target = rel.getAttribute('Target');
      if (type.contains('notesslide') && target != null) {
        return SafeZipReader.resolveRelativePath(slidePath, target);
      }
    }
  } on XmlException {
    return null;
  }
  return null;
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
