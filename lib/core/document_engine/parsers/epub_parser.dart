import 'dart:typed_data';

import 'package:html/parser.dart' as html_parser;
import 'package:xml/xml.dart';

import '../document_models.dart';
import '../safe_zip_reader.dart';
import '../text_decoding.dart';

final RegExp _coverHeuristicRegex = RegExp(
  r'cover\.(jpe?g|png|webp)$',
  caseSensitive: false,
);

const Set<String> _allowedEpubEncryptionAlgorithms = {
  'http://www.idpf.org/2008/embedding',
  'http://ns.adobe.com/pdf/enc#RC',
};

RawParseOutput parseEpubBytes(Uint8List bytes, String fallbackTitle) {
  final reader = SafeZipReader.fromBytes(bytes);
  try {
    return _parseEpubReader(reader, fallbackTitle);
  } finally {
    reader.close();
  }
}

RawParseOutput parseEpubFile(String filePath, String fallbackTitle) {
  final reader = SafeZipReader.openFile(filePath);
  try {
    return _parseEpubReader(reader, fallbackTitle);
  } finally {
    reader.close();
  }
}

({Uint8List bytes, String ext})? extractEpubCoverBytes(Uint8List bytes) {
  final reader = SafeZipReader.fromBytes(bytes);
  try {
    return _extractCoverFromReader(reader);
  } finally {
    reader.close();
  }
}

({Uint8List bytes, String ext})? extractEpubCoverFromFile(String filePath) {
  final reader = SafeZipReader.openFile(filePath);
  try {
    return _extractCoverFromReader(reader);
  } finally {
    reader.close();
  }
}

RawParseOutput _parseEpubReader(SafeZipReader reader, String fallbackTitle) {
  _checkDrmEncryption(reader);

  final opfPath = _locateOpfPath(reader);
  var bookTitle = fallbackTitle;
  String? bookAuthor;
  final orderedHrefs = <String>[];
  final tocTitlesByPath = <String, String>{};
  String? coverPathInZip;

  if (opfPath != null && reader.containsEntry(opfPath)) {
    final opfText = reader.readText(opfPath);
    if (opfText != null && opfText.trim().isNotEmpty) {
      final XmlDocument opfDoc;
      try {
        opfDoc = XmlDocument.parse(opfText);
      } on XmlException catch (e) {
        throw DocumentException.corrupted(
          'Malformed EPUB package document (OPF).',
          cause: e,
        );
      }

      final metadataEl = _firstByLocalName(opfDoc.rootElement, 'metadata');
      if (metadataEl != null) {
        final rawTitle = _firstChildText(metadataEl, 'title');
        if (rawTitle != null && rawTitle.isNotEmpty) {
          bookTitle = rawTitle;
        }
        final rawAuthor = _firstChildText(metadataEl, 'creator');
        if (rawAuthor != null && rawAuthor.isNotEmpty) {
          bookAuthor = rawAuthor;
        }
      }

      final coverMetaId = _findCoverMetaId(metadataEl);
      final manifestHtml = <String, String>{};
      String? ncxPath;
      String? navPath;

      final manifestEl = _firstByLocalName(opfDoc.rootElement, 'manifest');
      if (manifestEl != null) {
        for (final item in manifestEl.childElements) {
          if (item.name.local.toLowerCase() != 'item') continue;
          final id = item.getAttribute('id');
          final href = item.getAttribute('href');
          if (href == null || href.trim().isEmpty) continue;

          final mediaType =
              (item.getAttribute('media-type') ?? '').toLowerCase();
          final props = (item.getAttribute('properties') ?? '').toLowerCase();
          final resolved = SafeZipReader.resolveRelativePath(opfPath, href);
          if (resolved == null || !reader.containsEntry(resolved)) continue;

          final propTokens = props.split(RegExp(r'\s+'));
          if (propTokens.contains('cover-image') ||
              (coverMetaId != null && id == coverMetaId)) {
            coverPathInZip ??= resolved;
          }

          if (propTokens.contains('nav')) {
            navPath ??= resolved;
          }

          if (mediaType.contains('dtbncx') || resolved.endsWith('.ncx')) {
            ncxPath ??= resolved;
          }

          if (id != null &&
              (mediaType.contains('html') ||
                  resolved.endsWith('.xhtml') ||
                  resolved.endsWith('.html') ||
                  resolved.endsWith('.htm'))) {
            manifestHtml[id] = resolved;
          }
        }
      }

      // EPUB 3 nav.xhtml takes precedence for TOC labels.
      if (navPath != null && reader.containsEntry(navPath)) {
        _parseNavToc(reader, navPath, tocTitlesByPath);
      }

      // EPUB 2 toc.ncx fills any missing labels.
      if (ncxPath != null && reader.containsEntry(ncxPath)) {
        _parseNcxToc(reader, ncxPath, tocTitlesByPath);
      }

      final spineEl = _firstByLocalName(opfDoc.rootElement, 'spine');
      if (spineEl != null) {
        for (final itemRef in spineEl.childElements) {
          if (itemRef.name.local.toLowerCase() != 'itemref') continue;
          final idRef = itemRef.getAttribute('idref');
          final target = idRef != null ? manifestHtml[idRef] : null;
          if (target != null && reader.containsEntry(target)) {
            orderedHrefs.add(target);
          }
        }
      }
    }
  }

  coverPathInZip ??= _findFallbackCover(reader);

  if (orderedHrefs.isEmpty) {
    final fallbackKeys = reader.entryNames
        .where((k) =>
            k.endsWith('.xhtml') || k.endsWith('.html') || k.endsWith('.htm'))
        .toList()
      ..sort();
    orderedHrefs.addAll(fallbackKeys);
  }

  final sections = <DocumentSection>[];
  for (final entryPath in orderedHrefs) {
    final rawHtml = reader.readText(entryPath);
    if (rawHtml == null || rawHtml.trim().isEmpty) continue;

    final extracted = extractHtmlDocumentText(rawHtml, stripNav: true);
    if (extracted.text.trim().isEmpty) continue;

    final title = tocTitlesByPath[entryPath] ??
        extracted.title ??
        'Chapter ${sections.length + 1}';

    sections.add(DocumentSection(title: title, text: extracted.text));
  }

  Uint8List? coverBytes;
  var coverExt = 'jpg';
  if (coverPathInZip != null && reader.containsEntry(coverPathInZip)) {
    coverBytes = reader.readBytes(coverPathInZip);
    coverExt = _coverExtFromPath(coverPathInZip);
  }

  final fullText = joinSectionsText(sections);
  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: bookTitle,
        author: bookAuthor,
        format: DocumentFormat.epub,
        pageOrSectionCount: sections.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: fullText,
      wordCount: countWords(fullText),
      extractNote: sections.isEmpty
          ? 'No readable chapter text was found in this EPUB.'
          : null,
    ),
    coverBytes: coverBytes,
    coverExt: coverExt,
  );
}

({Uint8List bytes, String ext})? _extractCoverFromReader(SafeZipReader reader) {
  final opfPath = _locateOpfPath(reader);
  String? coverPathInZip;

  if (opfPath != null && reader.containsEntry(opfPath)) {
    final opfText = reader.readText(opfPath);
    if (opfText != null && opfText.trim().isNotEmpty) {
      try {
        final opfDoc = XmlDocument.parse(opfText);
        final metadataEl = _firstByLocalName(opfDoc.rootElement, 'metadata');
        final coverMetaId = _findCoverMetaId(metadataEl);
        final manifestEl = _firstByLocalName(opfDoc.rootElement, 'manifest');

        if (manifestEl != null) {
          for (final item in manifestEl.childElements) {
            if (item.name.local.toLowerCase() != 'item') continue;
            final id = item.getAttribute('id');
            final href = item.getAttribute('href');
            if (href == null || href.trim().isEmpty) continue;
            final props = (item.getAttribute('properties') ?? '')
                .toLowerCase()
                .split(RegExp(r'\s+'));
            if (props.contains('cover-image') ||
                (coverMetaId != null && id == coverMetaId)) {
              final resolved =
                  SafeZipReader.resolveRelativePath(opfPath, href);
              if (resolved != null && reader.containsEntry(resolved)) {
                coverPathInZip = resolved;
                break;
              }
            }
          }
        }
      } on XmlException {
        // Fall through to filename heuristic.
      }
    }
  }

  coverPathInZip ??= _findFallbackCover(reader);
  if (coverPathInZip == null) return null;

  final bytes = reader.readBytes(coverPathInZip);
  if (bytes == null || bytes.isEmpty) return null;
  return (bytes: bytes, ext: _coverExtFromPath(coverPathInZip));
}

void _checkDrmEncryption(SafeZipReader reader) {
  if (!reader.containsEntry('meta-inf/encryption.xml')) return;
  final encText = reader.readText('meta-inf/encryption.xml');
  if (encText == null || encText.trim().isEmpty) return;

  try {
    final encDoc = XmlDocument.parse(encText);
    for (final el in encDoc.descendants.whereType<XmlElement>()) {
      if (el.name.local.toLowerCase() != 'encryptionmethod') continue;
      final algo = el.getAttribute('Algorithm') ?? el.getAttribute('algorithm');
      if (algo != null &&
          algo.isNotEmpty &&
          !_allowedEpubEncryptionAlgorithms.contains(algo)) {
        throw const DocumentException.encrypted(
          'This EPUB appears to be DRM-protected and cannot be opened.',
        );
      }
    }
  } on DocumentException {
    rethrow;
  } on XmlException {
    // Ignore malformed encryption metadata and proceed.
  }
}

String? _locateOpfPath(SafeZipReader reader) {
  if (reader.containsEntry('meta-inf/container.xml')) {
    final containerText = reader.readText('meta-inf/container.xml');
    if (containerText != null && containerText.trim().isNotEmpty) {
      try {
        final doc = XmlDocument.parse(containerText);
        for (final el in doc.descendants.whereType<XmlElement>()) {
          if (el.name.local.toLowerCase() != 'rootfile') continue;
          final fullPath = el.getAttribute('full-path');
          if (fullPath != null && fullPath.trim().isNotEmpty) {
            final normalized = SafeZipReader.normalizeEntryPath(fullPath);
            if (normalized != null && reader.containsEntry(normalized)) {
              return normalized;
            }
          }
        }
      } on XmlException {
        // Fallback to scanning for .opf below.
      }
    }
  }

  for (final name in reader.entryNames) {
    if (name.endsWith('.opf')) return name;
  }
  return null;
}

String? _findCoverMetaId(XmlElement? metadataEl) {
  if (metadataEl == null) return null;
  for (final child in metadataEl.childElements) {
    if (child.name.local.toLowerCase() != 'meta') continue;
    final name = child.getAttribute('name')?.toLowerCase();
    if (name == 'cover') {
      final content = child.getAttribute('content')?.trim();
      if (content != null && content.isNotEmpty) return content;
    }
  }
  return null;
}

String? _findFallbackCover(SafeZipReader reader) {
  for (final key in reader.entryNames) {
    if (_coverHeuristicRegex.hasMatch(key)) return key;
  }
  return null;
}

String _coverExtFromPath(String path) {
  if (path.endsWith('.png')) return 'png';
  if (path.endsWith('.webp')) return 'webp';
  return 'jpg';
}

void _parseNavToc(
  SafeZipReader reader,
  String navPath,
  Map<String, String> out,
) {
  final raw = reader.readText(navPath);
  if (raw == null || raw.isEmpty) return;

  final doc = html_parser.parse(raw);
  final links = doc.querySelectorAll('nav a[href]');
  for (final link in links) {
    final href = link.attributes['href'];
    final label = cleanWhitespace(link.text);
    if (href == null || label.isEmpty) continue;
    final resolved = SafeZipReader.resolveRelativePath(navPath, href);
    if (resolved != null) {
      out.putIfAbsent(resolved, () => label);
    }
  }
}

void _parseNcxToc(
  SafeZipReader reader,
  String ncxPath,
  Map<String, String> out,
) {
  final raw = reader.readText(ncxPath);
  if (raw == null || raw.isEmpty) return;

  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(raw);
  } on XmlException {
    return;
  }

  for (final el in doc.descendants.whereType<XmlElement>()) {
    if (el.name.local.toLowerCase() != 'navpoint') continue;
    final navLabel = _firstByLocalName(el, 'navlabel');
    final labelTextEl =
        navLabel != null ? _firstByLocalName(navLabel, 'text') : null;
    final contentEl = _firstByLocalName(el, 'content');
    final src = contentEl?.getAttribute('src');
    final label = cleanWhitespace(labelTextEl?.innerText ?? '');
    if (src == null || label.isEmpty) continue;

    final resolved = SafeZipReader.resolveRelativePath(ncxPath, src);
    if (resolved != null) {
      out.putIfAbsent(resolved, () => label);
    }
  }
}

XmlElement? _firstByLocalName(XmlElement parent, String localName) {
  final target = localName.toLowerCase();
  for (final el in parent.childElements) {
    if (el.name.local.toLowerCase() == target) return el;
  }
  return null;
}

String? _firstChildText(XmlElement parent, String localName) {
  final el = _firstByLocalName(parent, localName);
  if (el == null) return null;
  final text = cleanWhitespace(decodeHtmlEntities(el.innerText));
  return text.isEmpty ? null : text;
}
