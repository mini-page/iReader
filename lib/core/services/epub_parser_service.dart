import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:path_provider/path_provider.dart';

class EpubChapter {
  final String title;
  final String text;

  const EpubChapter({
    required this.title,
    required this.text,
  });
}

class EpubBook {
  final String title;
  final String? author;
  final List<EpubChapter> chapters;
  final String? coverPath;

  const EpubBook({
    required this.title,
    this.author,
    required this.chapters,
    this.coverPath,
  });

  String get fullText => chapters
      .map((c) => c.title.isEmpty ? c.text : '${c.title}\n\n${c.text}')
      .where((s) => s.trim().isNotEmpty)
      .join('\n\n');
}

class _RawEpubResult {
  final String title;
  final String? author;
  final List<EpubChapter> chapters;
  final Uint8List? coverBytes;
  final String coverExt;

  const _RawEpubResult({
    required this.title,
    required this.author,
    required this.chapters,
    required this.coverBytes,
    required this.coverExt,
  });
}

/// Top-level isolate worker so Dart never captures non-sendable objects.
_RawEpubResult _parseEpubBytesIsolate(Uint8List bytes, String fallbackTitle) {
  final archive = ZipDecoder().decodeBytes(bytes);

  final fileMap = <String, ArchiveFile>{};
  for (final file in archive.files) {
    if (file.isFile) {
      fileMap[_normalizeZipPath(file.name)] = file;
    }
  }

  // 1. Locate OPF package document via META-INF/container.xml.
  String? opfPath;
  final containerFile = fileMap['meta-inf/container.xml'];
  if (containerFile != null) {
    final xml = _decodeTextSafe(_safeBytes(containerFile));
    final match = RegExp(r'full-path\s*=\s*["\x27]([^"\x27]+)["\x27]',
            caseSensitive: false)
        .firstMatch(xml);
    if (match != null) {
      opfPath = _normalizeZipPath(_safeUriDecode(match.group(1)!));
    }
  }

  // Fallback: locate the first .opf entry in the archive.
  if (opfPath == null || !fileMap.containsKey(opfPath)) {
    opfPath = fileMap.keys.firstWhere(
      (k) => k.endsWith('.opf'),
      orElse: () => '',
    );
  }

  String bookTitle = fallbackTitle;
  String? bookAuthor;
  final orderedHrefs = <String>[];
  final tocTitlesByPath = <String, String>{};
  String? coverPathInZip;

  if (opfPath.isNotEmpty && fileMap.containsKey(opfPath)) {
    final opfDir = opfPath.contains('/')
        ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1)
        : '';
    final opfXml = _decodeTextSafe(_safeBytes(fileMap[opfPath]!));

    // Title
    final titleMatch = RegExp(
      r'<(?:dc:)?title[^>]*>([\s\S]*?)</(?:dc:)?title>',
      caseSensitive: false,
    ).firstMatch(opfXml);
    if (titleMatch != null) {
      final candidate = _cleanWhitespace(
        html_parser.parseFragment(titleMatch.group(1)!).text ?? '',
      );
      if (candidate.isNotEmpty) bookTitle = candidate;
    }

    // Author
    final authorMatch = RegExp(
      r'<(?:dc:)?creator[^>]*>([\s\S]*?)</(?:dc:)?creator>',
      caseSensitive: false,
    ).firstMatch(opfXml);
    if (authorMatch != null) {
      final candidate = _cleanWhitespace(
        html_parser.parseFragment(authorMatch.group(1)!).text ?? '',
      );
      if (candidate.isNotEmpty) bookAuthor = candidate;
    }

    // Cover meta id (EPUB 2)
    String? coverMetaId;
    final coverMetaMatch = RegExp(
      r'<meta\b[^>]*name\s*=\s*["\x27]cover["\x27][^>]*content\s*=\s*["\x27]([^"\x27]+)["\x27][^>]*>',
      caseSensitive: false,
    ).firstMatch(opfXml);
    if (coverMetaMatch != null) {
      coverMetaId = coverMetaMatch.group(1);
    } else {
      final altCoverMeta = RegExp(
        r'<meta\b[^>]*content\s*=\s*["\x27]([^"\x27]+)["\x27][^>]*name\s*=\s*["\x27]cover["\x27][^>]*>',
        caseSensitive: false,
      ).firstMatch(opfXml);
      coverMetaId = altCoverMeta?.group(1);
    }

    // Manifest parsing
    final manifestHtml = <String, String>{};
    final manifestAll = <String, String>{};
    String? ncxPath;
    String? navPath;

    final itemMatches =
        RegExp(r'<item\b([^>]+?)/?>', caseSensitive: false).allMatches(opfXml);
    for (final m in itemMatches) {
      final attrs = m.group(1) ?? '';
      final id = _attr(attrs, 'id');
      final href = _attr(attrs, 'href');
      final mediaType = (_attr(attrs, 'media-type') ?? '').toLowerCase();
      final props = (_attr(attrs, 'properties') ?? '').toLowerCase();
      if (href == null) continue;

      final decodedHref = _safeUriDecode(href.split('#').first);
      final normalized = _normalizeZipPath('$opfDir$decodedHref');
      if (id != null) {
        manifestAll[id] = normalized;
      }

      if (props.contains('cover-image') ||
          (coverMetaId != null && id == coverMetaId)) {
        if (fileMap.containsKey(normalized)) {
          coverPathInZip = normalized;
        }
      }

      if (props.contains('nav') && fileMap.containsKey(normalized)) {
        navPath = normalized;
      }

      if ((mediaType.contains('dtbncx') || normalized.endsWith('.ncx')) &&
          fileMap.containsKey(normalized)) {
        ncxPath = normalized;
      }

      if (id != null &&
          (mediaType.contains('html') ||
              normalized.endsWith('.xhtml') ||
              normalized.endsWith('.html') ||
              normalized.endsWith('.htm'))) {
        manifestHtml[id] = normalized;
      }
    }

    // Parse EPUB 3 nav.xhtml TOC
    if (navPath != null && fileMap.containsKey(navPath)) {
      _parseNavToc(
        fileMap[navPath]!,
        navPath,
        tocTitlesByPath,
      );
    }

    // Parse EPUB 2 toc.ncx TOC (fills any missing titles)
    if (ncxPath != null && fileMap.containsKey(ncxPath)) {
      _parseNcxToc(
        fileMap[ncxPath]!,
        ncxPath,
        tocTitlesByPath,
      );
    }

    // Fallback cover heuristic
    if (coverPathInZip == null) {
      for (final key in fileMap.keys) {
        if (RegExp(r'cover\.(jpe?g|png|webp)$', caseSensitive: false)
            .hasMatch(key)) {
          coverPathInZip = key;
          break;
        }
      }
    }

    // Spine reading order
    final spineMatches = RegExp(
      r'<itemref\b([^>]+?)/?>',
      caseSensitive: false,
    ).allMatches(opfXml);
    for (final m in spineMatches) {
      final idref = _attr(m.group(1) ?? '', 'idref');
      final resolved = idref != null ? manifestHtml[idref] : null;
      if (resolved != null && fileMap.containsKey(resolved)) {
        orderedHrefs.add(resolved);
      }
    }
  }

  // Fallback: if OPF/spine produced nothing, read all HTML/XHTML files sorted.
  if (orderedHrefs.isEmpty) {
    final htmlKeys = fileMap.keys
        .where((k) =>
            k.endsWith('.xhtml') || k.endsWith('.html') || k.endsWith('.htm'))
        .toList()
      ..sort();
    orderedHrefs.addAll(htmlKeys);
  }

  final chapters = <EpubChapter>[];
  for (final key in orderedHrefs) {
    final entry = fileMap[key];
    if (entry == null) continue;

    final raw = _decodeTextSafe(_safeBytes(entry));
    final doc = html_parser.parse(raw);

    for (final tag in ['script', 'style', 'nav', 'head', 'svg', 'noscript']) {
      doc.querySelectorAll(tag).forEach((el) => el.remove());
    }

    final bodyText = _extractParagraphs(doc.body);
    if (bodyText.trim().isEmpty) continue;

    final title = tocTitlesByPath[key] ??
        _extractHeading(doc) ??
        'Chapter ${chapters.length + 1}';

    chapters.add(EpubChapter(title: title, text: bodyText));
  }

  Uint8List? coverBytes;
  var coverExt = 'jpg';
  if (coverPathInZip != null && fileMap.containsKey(coverPathInZip)) {
    coverBytes = _safeBytes(fileMap[coverPathInZip]!);
    if (coverPathInZip.endsWith('.png')) {
      coverExt = 'png';
    } else if (coverPathInZip.endsWith('.webp')) {
      coverExt = 'webp';
    }
  }

  return _RawEpubResult(
    title: bookTitle,
    author: bookAuthor,
    chapters: chapters,
    coverBytes: coverBytes,
    coverExt: coverExt,
  );
}

Uint8List? _extractCoverOnlyIsolate(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final fileMap = <String, ArchiveFile>{};
  for (final file in archive.files) {
    if (file.isFile) {
      fileMap[_normalizeZipPath(file.name)] = file;
    }
  }

  // Try OPF cover metadata first
  final opfPath = fileMap.keys.firstWhere(
    (k) => k.endsWith('.opf'),
    orElse: () => '',
  );
  if (opfPath.isNotEmpty) {
    final opfDir = opfPath.contains('/')
        ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1)
        : '';
    final opfXml = _decodeTextSafe(_safeBytes(fileMap[opfPath]!));
    final coverMeta = RegExp(
      r'<meta\b[^>]*name\s*=\s*["\x27]cover["\x27][^>]*content\s*=\s*["\x27]([^"\x27]+)["\x27][^>]*>',
      caseSensitive: false,
    ).firstMatch(opfXml);
    final coverId = coverMeta?.group(1);

    for (final m in RegExp(r'<item\b([^>]+?)/?>', caseSensitive: false)
        .allMatches(opfXml)) {
      final attrs = m.group(1) ?? '';
      final id = _attr(attrs, 'id');
      final href = _attr(attrs, 'href');
      final props = (_attr(attrs, 'properties') ?? '').toLowerCase();
      if (href == null) continue;
      if (props.contains('cover-image') || (coverId != null && id == coverId)) {
        final target =
            _normalizeZipPath('$opfDir${_safeUriDecode(href.split('#').first)}');
        if (fileMap.containsKey(target)) {
          return _safeBytes(fileMap[target]!);
        }
      }
    }
  }

  // Fallback heuristic
  for (final key in fileMap.keys) {
    if (RegExp(r'cover\.(jpe?g|png|webp)$', caseSensitive: false).hasMatch(key)) {
      return _safeBytes(fileMap[key]!);
    }
  }
  return null;
}

void _parseNavToc(
  ArchiveFile navFile,
  String navPath,
  Map<String, String> out,
) {
  final dir = navPath.contains('/')
      ? navPath.substring(0, navPath.lastIndexOf('/') + 1)
      : '';
  final doc = html_parser.parse(_decodeTextSafe(_safeBytes(navFile)));
  final links = doc.querySelectorAll('nav a[href]');
  for (final a in links) {
    final href = a.attributes['href'];
    final label = _cleanWhitespace(a.text);
    if (href == null || label.isEmpty) continue;
    final cleanHref = _safeUriDecode(href.split('#').first);
    final normalized = _normalizeZipPath('$dir$cleanHref');
    out.putIfAbsent(normalized, () => label);
  }
}

void _parseNcxToc(
  ArchiveFile ncxFile,
  String ncxPath,
  Map<String, String> out,
) {
  final dir = ncxPath.contains('/')
      ? ncxPath.substring(0, ncxPath.lastIndexOf('/') + 1)
      : '';
  final xml = _decodeTextSafe(_safeBytes(ncxFile));
  final points = RegExp(
    r'<navPoint\b[\s\S]*?</navPoint>',
    caseSensitive: false,
  ).allMatches(xml);

  for (final p in points) {
    final block = p.group(0) ?? '';
    final labelMatch = RegExp(
      r'<text[^>]*>([\s\S]*?)</text>',
      caseSensitive: false,
    ).firstMatch(block);
    final srcMatch = RegExp(
      r'<content\b[^>]*src\s*=\s*["\x27]([^"\x27]+)["\x27]',
      caseSensitive: false,
    ).firstMatch(block);
    if (labelMatch == null || srcMatch == null) continue;
    final label = _cleanWhitespace(
      html_parser.parseFragment(labelMatch.group(1)!).text ?? '',
    );
    if (label.isEmpty) continue;
    final cleanSrc = _safeUriDecode(srcMatch.group(1)!.split('#').first);
    final normalized = _normalizeZipPath('$dir$cleanSrc');
    out.putIfAbsent(normalized, () => label);
  }
}

Uint8List _safeBytes(ArchiveFile file) {
  final content = file.content;
  if (content is Uint8List) return content;
  if (content is List<int>) return Uint8List.fromList(content);
  return Uint8List(0);
}

String _safeUriDecode(String value) {
  try {
    return Uri.decodeFull(value);
  } catch (_) {
    return value;
  }
}

String? _extractHeading(dom.Document doc) {
  for (final tag in ['h1', 'h2', 'h3', 'title']) {
    final el = doc.querySelector(tag);
    final txt = _cleanWhitespace(el?.text ?? '');
    if (txt.isNotEmpty && txt.length <= 140) return txt;
  }
  return null;
}

String _extractParagraphs(dom.Element? body) {
  if (body == null) return '';

  final buffer = StringBuffer();
  const blockTags = {
    'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
    'li', 'blockquote', 'section', 'article',
  };

  void visit(dom.Node node) {
    if (node is dom.Element) {
      final tag = node.localName?.toLowerCase() ?? '';
      if (tag == 'br') {
        buffer.write('\n');
        return;
      }
      final isBlock = blockTags.contains(tag);
      if (isBlock && buffer.isNotEmpty) {
        buffer.write('\n\n');
      }
      for (final child in node.nodes) {
        visit(child);
      }
      if (isBlock) {
        buffer.write('\n\n');
      }
    } else if (node is dom.Text) {
      buffer.write(node.text);
    }
  }

  visit(body);

  return buffer
      .toString()
      .split(RegExp(r'\n{2,}'))
      .map(_cleanWhitespace)
      .where((p) => p.isNotEmpty)
      .join('\n\n');
}

String? _attr(String attrs, String name) {
  final m = RegExp('$name\\s*=\\s*["\x27]([^"\x27]+)["\x27]',
          caseSensitive: false)
      .firstMatch(attrs);
  return m?.group(1);
}

String _normalizeZipPath(String raw) {
  final normalized = raw.replaceAll('\\', '/').trim();
  final parts = <String>[];
  for (final part in normalized.split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else {
      parts.add(part);
    }
  }
  return parts.join('/').toLowerCase();
}

String _decodeTextSafe(Uint8List bytes) {
  if (bytes.length >= 2) {
    // UTF-16 LE BOM
    if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
      final units = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        units.add(bytes[i] | (bytes[i + 1] << 8));
      }
      return String.fromCharCodes(units);
    }
    // UTF-16 BE BOM
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
      final units = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        units.add((bytes[i] << 8) | bytes[i + 1]);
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

String _cleanWhitespace(String input) {
  return input.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Lightweight, pure-Dart EPUB parser supporting EPUB2 (`toc.ncx`), EPUB3
/// (`nav.xhtml`), author metadata, and cached cover thumbnails.
class EpubParserService {
  EpubParserService._();

  static Future<Directory> _coverCacheDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}epub_covers');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<String?> _saveCover(String filePath, Uint8List bytes, String ext) async {
    if (bytes.isEmpty) return null;
    try {
      final dir = await _coverCacheDir();
      final out = File('${dir.path}${Platform.pathSeparator}${filePath.hashCode}.$ext');
      await out.writeAsBytes(bytes, flush: true);
      return out.path;
    } catch (_) {
      return null;
    }
  }

  /// Lazily returns a cached cover thumbnail path for an EPUB file (or null).
  static Future<String?> getCoverThumbnailPath(String filePath) async {
    try {
      final dir = await _coverCacheDir();
      for (final ext in ['jpg', 'png', 'webp']) {
        final candidate =
            File('${dir.path}${Platform.pathSeparator}${filePath.hashCode}.$ext');
        if (await candidate.exists()) return candidate.path;
      }

      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final coverBytes = await Isolate.run(() => _extractCoverOnlyIsolate(bytes));
      if (coverBytes == null || coverBytes.isEmpty) return null;
      return _saveCover(filePath, coverBytes, 'jpg');
    } catch (_) {
      return null;
    }
  }

  static Future<EpubBook> parseFile(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final name = filePath.split(Platform.pathSeparator).last;
    final dot = name.lastIndexOf('.');
    final fallbackTitle = dot > 0 ? name.substring(0, dot) : name;

    final raw = await Isolate.run(
      () => _parseEpubBytesIsolate(bytes, fallbackTitle),
    );

    String? coverPath;
    if (raw.coverBytes != null && raw.coverBytes!.isNotEmpty) {
      coverPath = await _saveCover(filePath, raw.coverBytes!, raw.coverExt);
    }

    return EpubBook(
      title: raw.title,
      author: raw.author,
      chapters: raw.chapters,
      coverPath: coverPath,
    );
  }
}
