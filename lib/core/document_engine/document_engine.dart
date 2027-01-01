import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'document_disk_cache.dart';
import 'document_models.dart';
import 'format_sniffer.dart';
import 'parsers/docx_parser.dart';
import 'parsers/epub_parser.dart';
import 'parsers/fb2_parser.dart';
import 'parsers/html_parser.dart';
import 'parsers/markdown_parser.dart';
import 'parsers/odt_parser.dart';
import 'parsers/pdf_parser.dart';
import 'parsers/plain_text_parser.dart';
import 'parsers/pptx_parser.dart';
import 'parsers/rtf_parser.dart';
import 'parsers/srt_parser.dart';

export 'document_disk_cache.dart';
export 'document_models.dart';
export 'format_sniffer.dart';
export 'pdf_layout_reflow.dart';
export 'safe_zip_reader.dart';

/// Top-level isolate worker: performs file reading, format sniffing, and
/// parsing completely off the UI isolate with only sendable values crossing.
RawParseOutput _parseFileInIsolate(String filePath, String effectiveName) {
  final file = File(filePath);
  if (!file.existsSync()) {
    throw DocumentException.ioError('File not found: $filePath');
  }

  final format = FormatSniffer.sniffFile(filePath, fileName: effectiveName);
  final fallbackTitle = fallbackTitleFromName(effectiveName);
  final ext = extensionFromName(effectiveName);

  switch (format) {
    case DocumentFormat.epub:
      return parseEpubFile(filePath, fallbackTitle);
    case DocumentFormat.docx:
      return parseDocxFile(filePath, fallbackTitle);
    case DocumentFormat.odt:
      return parseOdtFile(filePath, fallbackTitle);
    case DocumentFormat.pptx:
      return parsePptxFile(filePath, fallbackTitle);
    case DocumentFormat.fb2:
      if (effectiveName.toLowerCase().endsWith('.zip')) {
        return parseFb2File(filePath, fallbackTitle);
      }
      return parseFb2Bytes(_readFileBytes(file), fallbackTitle);
    case DocumentFormat.pdf:
      return parsePdfBytes(_readFileBytes(file), fallbackTitle);
    case DocumentFormat.rtf:
      return parseRtfBytes(_readFileBytes(file), fallbackTitle);
    case DocumentFormat.markdown:
      return parseMarkdownBytes(_readFileBytes(file), fallbackTitle);
    case DocumentFormat.html:
      return parseHtmlBytes(_readFileBytes(file), fallbackTitle);
    case DocumentFormat.srt:
      return parseSrtBytes(_readFileBytes(file), fallbackTitle);
    case DocumentFormat.json:
    case DocumentFormat.plainText:
      return parsePlainTextBytes(
        _readFileBytes(file),
        fallbackTitle,
        format: format,
        extension: ext,
      );
  }
}

Uint8List _readFileBytes(File file) {
  try {
    return file.readAsBytesSync();
  } catch (e) {
    throw DocumentException.ioError(
      'Unable to read file contents: ${file.path}',
      cause: e,
    );
  }
}

({Uint8List bytes, String ext})? _extractEpubCoverInIsolate(String filePath) {
  try {
    return extractEpubCoverFromFile(filePath);
  } catch (_) {
    return null;
  }
}

/// Unified multi-format document parsing facade for iReader.
class DocumentEngine {
  DocumentEngine._();

  static const Set<String> supportedExtensions = {
    'pdf',
    'epub',
    'docx',
    'odt',
    'pptx',
    'fb2',
    'rtf',
    'md',
    'markdown',
    'html',
    'htm',
    'srt',
    'txt',
    'lrc',
    'csv',
    'json',
    'log',
  };

  static final DocumentDiskCache _cache = DocumentDiskCache();

  /// Opens, sniffs, parses (in a background isolate), and optionally caches
  /// any supported document file.
  static Future<ParsedDocument> open(
    String filePath, {
    String? fileName,
    bool useCache = true,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw DocumentException.ioError('File not found: $filePath');
    }

    final effectiveName =
        (fileName != null && fileName.trim().isNotEmpty)
            ? fileName.trim()
            : fileNameFromPath(filePath);

    final FileStat stat;
    try {
      stat = await file.stat();
    } catch (e) {
      throw DocumentException.ioError('Unable to stat file: $filePath', cause: e);
    }

    final cacheKey = DocumentDiskCache.computeKey(
      filePath,
      sizeBytes: stat.size,
      modifiedMillis: stat.modified.millisecondsSinceEpoch,
    );

    if (useCache) {
      final cached = await _cache.read(cacheKey);
      if (cached != null) {
        final coverPath = cached.metadata.coverPath;
        if (coverPath != null && !await File(coverPath).exists()) {
          final recovered = await _cache.getCoverPath(cacheKey);
          return cached.copyWith(
            metadata: DocumentMetadata(
              title: cached.metadata.title,
              author: cached.metadata.author,
              coverPath: recovered,
              format: cached.metadata.format,
              pageOrSectionCount: cached.metadata.pageOrSectionCount,
              isReflowable: cached.metadata.isReflowable,
            ),
          );
        }
        return cached;
      }
    }

    final raw = await Isolate.run(
      () => _parseFileInIsolate(filePath, effectiveName),
    );

    var document = raw.document;
    if (raw.coverBytes != null && raw.coverBytes!.isNotEmpty) {
      final savedCoverPath = await _cache.saveCover(
        cacheKey,
        raw.coverBytes!,
        raw.coverExt,
      );
      if (savedCoverPath != null) {
        document = document.copyWith(
          metadata: document.metadata.copyWith(coverPath: savedCoverPath),
        );
      }
    }

    if (useCache) {
      await _cache.write(cacheKey, document);
    }

    return document;
  }

  /// Extracts reflowed, sanitized text from a PDF (in a background isolate
  /// backed by the shared SHA-256 disk cache).
  static Future<String> extractPdfText(
    String filePath, {
    bool useCache = true,
  }) async {
    final doc = await open(filePath, useCache: useCache);
    return doc.fullText;
  }

  /// Lazily returns a SHA-256 cached EPUB cover thumbnail path, or `null`.
  static Future<String?> getEpubCoverPath(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;

      final stat = await file.stat();
      final cacheKey = DocumentDiskCache.computeKey(
        filePath,
        sizeBytes: stat.size,
        modifiedMillis: stat.modified.millisecondsSinceEpoch,
      );

      final cachedPath = await _cache.getCoverPath(cacheKey);
      if (cachedPath != null) return cachedPath;

      final extracted = await Isolate.run(
        () => _extractEpubCoverInIsolate(filePath),
      );
      if (extracted == null || extracted.bytes.isEmpty) return null;

      return _cache.saveCover(cacheKey, extracted.bytes, extracted.ext);
    } catch (_) {
      return null;
    }
  }

  /// Clears all cached parsed documents and cover thumbnails.
  static Future<void> clearCache() => _cache.clear();
}
