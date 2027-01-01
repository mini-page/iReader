import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart' hide ZLibDecoder;

import 'document_models.dart';
import 'text_decoding.dart';

/// Zip-bomb-guarded, traversal-safe ZIP reader backed by `package:archive`.
///
/// Only reads the Central Directory and local headers on open; entries are
/// decompressed lazily via chunked raw DEFLATE with strict byte and compression
/// ratio ceilings.
class SafeZipReader {
  static const int defaultMaxInputBytes = 100 * 1024 * 1024;
  static const int defaultMaxEntries = 5000;
  static const int defaultMaxEntryBytes = 25 * 1024 * 1024;
  static const int defaultMaxTotalUncompressedBytes = 150 * 1024 * 1024;
  static const double defaultMaxCompressionRatio = 100.0;
  static const int ratioCheckThresholdBytes = 1024 * 1024;

  static final RegExp _drivePrefixRegex = RegExp(r'^[a-zA-Z]:');

  final int maxEntryBytes;
  final int maxTotalUncompressedBytes;
  final double maxCompressionRatio;

  final InputStreamBase _input;
  final bool _ownsInput;
  final Map<String, ZipFile> _entries;
  final Map<String, int> _extractedSizes = {};
  int _totalExtractedBytes = 0;

  SafeZipReader._({
    required this._input,
    required this._ownsInput,
    required this._entries,
    required this.maxEntryBytes,
    required this.maxTotalUncompressedBytes,
    required this.maxCompressionRatio,
  });

  /// Normalizes a ZIP entry path and rejects path traversal, absolute paths,
  /// drive prefixes, or null bytes by returning `null`.
  static String? normalizeEntryPath(String raw) {
    if (raw.contains('\u0000')) return null;
    final slashPath = raw.replaceAll('\\', '/').trim();
    if (slashPath.isEmpty) return null;
    if (slashPath.startsWith('/')) return null;
    if (_drivePrefixRegex.hasMatch(slashPath)) return null;

    final parts = <String>[];
    for (final segment in slashPath.split('/')) {
      if (segment.isEmpty || segment == '.') continue;
      if (segment == '..') return null;
      parts.add(segment);
    }
    if (parts.isEmpty) return null;
    return parts.join('/').toLowerCase();
  }

  /// Resolves a relative URI/href (e.g. from OPF/NCX/nav documents) against
  /// [basePath] within the archive, returning `null` if it escapes the root.
  static String? resolveRelativePath(String basePath, String relativeRef) {
    final cleanedRef = relativeRef.split('#').first.split('?').first;
    final decodedRef = _safeUriDecode(cleanedRef).replaceAll('\\', '/').trim();
    if (decodedRef.isEmpty || decodedRef.contains('\u0000')) return null;
    if (decodedRef.startsWith('/')) return null;
    if (_drivePrefixRegex.hasMatch(decodedRef)) return null;

    final normalizedBase = basePath.replaceAll('\\', '/');
    final baseDir = normalizedBase.contains('/')
        ? normalizedBase.substring(0, normalizedBase.lastIndexOf('/'))
        : '';

    final combined = baseDir.isEmpty ? decodedRef : '$baseDir/$decodedRef';
    final parts = <String>[];
    for (final segment in combined.split('/')) {
      if (segment.isEmpty || segment == '.') continue;
      if (segment == '..') {
        if (parts.isEmpty) return null;
        parts.removeLast();
      } else {
        parts.add(segment);
      }
    }
    if (parts.isEmpty) return null;
    return parts.join('/').toLowerCase();
  }

  factory SafeZipReader.fromBytes(
    Uint8List bytes, {
    int maxInputBytes = defaultMaxInputBytes,
    int maxEntries = defaultMaxEntries,
    int maxEntryBytes = defaultMaxEntryBytes,
    int maxTotalUncompressedBytes = defaultMaxTotalUncompressedBytes,
    double maxCompressionRatio = defaultMaxCompressionRatio,
  }) {
    if (bytes.length > maxInputBytes) {
      throw DocumentException.archiveLimitExceeded(
        'Archive exceeds maximum input size ($maxInputBytes bytes).',
      );
    }
    return _openStream(
      InputStream(bytes),
      ownsInput: false,
      maxEntries: maxEntries,
      maxEntryBytes: maxEntryBytes,
      maxTotalUncompressedBytes: maxTotalUncompressedBytes,
      maxCompressionRatio: maxCompressionRatio,
    );
  }

  factory SafeZipReader.openFile(
    String filePath, {
    int maxInputBytes = defaultMaxInputBytes,
    int maxEntries = defaultMaxEntries,
    int maxEntryBytes = defaultMaxEntryBytes,
    int maxTotalUncompressedBytes = defaultMaxTotalUncompressedBytes,
    double maxCompressionRatio = defaultMaxCompressionRatio,
  }) {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw DocumentException.ioError('File not found: $filePath');
    }
    final length = file.lengthSync();
    if (length > maxInputBytes) {
      throw DocumentException.archiveLimitExceeded(
        'Archive exceeds maximum input size ($maxInputBytes bytes).',
      );
    }
    final input = InputFileStream(filePath);
    try {
      return _openStream(
        input,
        ownsInput: true,
        maxEntries: maxEntries,
        maxEntryBytes: maxEntryBytes,
        maxTotalUncompressedBytes: maxTotalUncompressedBytes,
        maxCompressionRatio: maxCompressionRatio,
      );
    } catch (_) {
      input.closeSync();
      rethrow;
    }
  }

  static SafeZipReader _openStream(
    InputStreamBase input, {
    required bool ownsInput,
    required int maxEntries,
    required int maxEntryBytes,
    required int maxTotalUncompressedBytes,
    required double maxCompressionRatio,
  }) {
    if (input.length < 22) {
      throw const DocumentException.corrupted('Archive is truncated or invalid.');
    }

    final ZipDirectory directory;
    try {
      directory = ZipDirectory.read(input);
    } on DocumentException {
      rethrow;
    } catch (e) {
      throw DocumentException.corrupted(
        'Failed to read ZIP directory structure.',
        cause: e,
      );
    }

    if (directory.fileHeaders.length > maxEntries) {
      throw DocumentException.archiveLimitExceeded(
        'Archive contains too many entries '
        '(${directory.fileHeaders.length} > $maxEntries).',
      );
    }

    final entries = <String, ZipFile>{};
    var totalDeclared = 0;

    for (final header in directory.fileHeaders) {
      final zipFile = header.file;
      if (zipFile == null) continue;

      final isUnix = (header.versionMadeBy >> 8) == 3;
      final fileMode = (header.externalFileAttributes ?? 0) >> 16;
      final fileType = fileMode & 0xF000;

      // Skip symbolic links and directory entries.
      if (isUnix && fileType == 0xA000) continue;
      if (header.filename.endsWith('/') || (isUnix && fileType == 0x4000)) {
        continue;
      }

      final normalized = normalizeEntryPath(header.filename);
      if (normalized == null) {
        throw DocumentException.corrupted(
          'Unsafe archive entry path rejected: ${header.filename}',
        );
      }

      final declaredUncompressed = header.uncompressedSize ?? 0;
      final declaredCompressed = header.compressedSize ?? 0;
      if (declaredUncompressed < 0 || declaredCompressed < 0) {
        throw DocumentException.corrupted(
          'Invalid negative entry size for: ${header.filename}',
        );
      }
      if (declaredUncompressed > maxEntryBytes) {
        throw DocumentException.archiveLimitExceeded(
          'Archive entry exceeds single-file limit: ${header.filename}',
        );
      }
      totalDeclared += declaredUncompressed;
      if (totalDeclared > maxTotalUncompressedBytes) {
        throw const DocumentException.archiveLimitExceeded(
          'Archive exceeds total uncompressed size limit.',
        );
      }
      if (declaredUncompressed > ratioCheckThresholdBytes) {
        final denom = declaredCompressed > 0 ? declaredCompressed : 1;
        final ratio = declaredUncompressed / denom;
        if (ratio > maxCompressionRatio) {
          throw DocumentException.archiveLimitExceeded(
            'Archive entry compression ratio too high: ${header.filename}',
          );
        }
      }

      entries[normalized] = zipFile;
    }

    return SafeZipReader._(
      input: input,
      ownsInput: ownsInput,
      entries: entries,
      maxEntryBytes: maxEntryBytes,
      maxTotalUncompressedBytes: maxTotalUncompressedBytes,
      maxCompressionRatio: maxCompressionRatio,
    );
  }

  Iterable<String> get entryNames => _entries.keys;

  int get entryCount => _entries.length;

  bool containsEntry(String path) {
    final normalized = normalizeEntryPath(path);
    return normalized != null && _entries.containsKey(normalized);
  }

  Uint8List? readBytes(String path) {
    final normalized = normalizeEntryPath(path);
    if (normalized == null) return null;
    final zipFile = _entries[normalized];
    if (zipFile == null) return null;

    if ((zipFile.flags & 0x1) != 0) {
      throw const DocumentException.encrypted(
        'Encrypted or password-protected archive is not supported.',
      );
    }

    final rawStream = zipFile.rawContent;
    if (rawStream == null) return Uint8List(0);

    final previouslyCounted = _extractedSizes[normalized] ?? 0;
    final remainingBudget =
        maxTotalUncompressedBytes - (_totalExtractedBytes - previouslyCounted);
    final effectiveEntryCap =
        remainingBudget < maxEntryBytes ? remainingBudget : maxEntryBytes;
    if (effectiveEntryCap < 0) {
      throw const DocumentException.archiveLimitExceeded(
        'Archive exceeds total uncompressed size limit.',
      );
    }

    rawStream.reset();
    final rawBytes = rawStream.toUint8List();
    final compressedDenom = rawBytes.isEmpty ? 1 : rawBytes.length;

    final Uint8List output;
    if (zipFile.compressionMethod == ZipFile.zipCompressionStore) {
      _checkSizeAndRatio(rawBytes.length, compressedDenom, effectiveEntryCap,
          normalized);
      output = rawBytes;
    } else if (zipFile.compressionMethod == ZipFile.zipCompressionDeflate) {
      output = _inflateGuarded(
        rawBytes,
        entryName: normalized,
        compressedSize: compressedDenom,
        maxBytes: effectiveEntryCap,
      );
    } else if (zipFile.compressionMethod == ZipFile.zipCompressionBZip2) {
      try {
        final decoded = Uint8List.fromList(zipFile.content);
        _checkSizeAndRatio(
            decoded.length, compressedDenom, effectiveEntryCap, normalized);
        output = decoded;
      } on DocumentException {
        rethrow;
      } catch (e) {
        throw DocumentException.corrupted(
          'Failed to decompress entry: $normalized',
          cause: e,
        );
      }
    } else {
      throw DocumentException.unsupported(
        'Unsupported ZIP compression method (${zipFile.compressionMethod}) '
        'for entry: $normalized',
      );
    }

    _totalExtractedBytes =
        _totalExtractedBytes - previouslyCounted + output.length;
    _extractedSizes[normalized] = output.length;
    return output;
  }

  String? readText(String path) {
    final bytes = readBytes(path);
    if (bytes == null) return null;
    return decodeBytesSmart(bytes);
  }

  void close() {
    if (_ownsInput) {
      _input.closeSync();
    }
  }

  void _checkSizeAndRatio(
    int actualBytes,
    int compressedDenom,
    int effectiveEntryCap,
    String entryName,
  ) {
    if (actualBytes > maxEntryBytes) {
      throw DocumentException.archiveLimitExceeded(
        'Archive entry exceeds single-file limit: $entryName',
      );
    }
    if (actualBytes > effectiveEntryCap) {
      throw const DocumentException.archiveLimitExceeded(
        'Archive exceeds total uncompressed size limit.',
      );
    }
    if (actualBytes > ratioCheckThresholdBytes &&
        (actualBytes / compressedDenom) > maxCompressionRatio) {
      throw DocumentException.archiveLimitExceeded(
        'Archive entry compression ratio too high: $entryName',
      );
    }
  }

  Uint8List _inflateGuarded(
    Uint8List compressed, {
    required String entryName,
    required int compressedSize,
    required int maxBytes,
  }) {
    final collector = _GuardedByteSink(
      entryName: entryName,
      compressedSize: compressedSize,
      maxEntryBytes: maxEntryBytes,
      effectiveCap: maxBytes,
      maxCompressionRatio: maxCompressionRatio,
    );
    try {
      final sink = ZLibDecoder(raw: true).startChunkedConversion(collector);
      sink.add(compressed);
      sink.close();
      return collector.takeBytes();
    } on DocumentException {
      rethrow;
    } catch (e) {
      throw DocumentException.corrupted(
        'Corrupted deflate stream for entry: $entryName',
        cause: e,
      );
    }
  }

  static String _safeUriDecode(String value) {
    try {
      return Uri.decodeFull(value);
    } catch (_) {
      return value;
    }
  }
}

class _GuardedByteSink implements Sink<List<int>> {
  final String entryName;
  final int compressedSize;
  final int maxEntryBytes;
  final int effectiveCap;
  final double maxCompressionRatio;

  final BytesBuilder _builder = BytesBuilder(copy: false);
  int _total = 0;

  _GuardedByteSink({
    required this.entryName,
    required this.compressedSize,
    required this.maxEntryBytes,
    required this.effectiveCap,
    required this.maxCompressionRatio,
  });

  @override
  void add(List<int> data) {
    _total += data.length;
    if (_total > maxEntryBytes) {
      throw DocumentException.archiveLimitExceeded(
        'Decompressed entry exceeds single-file limit: $entryName',
      );
    }
    if (_total > effectiveCap) {
      throw const DocumentException.archiveLimitExceeded(
        'Archive exceeds total uncompressed size limit.',
      );
    }
    if (_total > SafeZipReader.ratioCheckThresholdBytes &&
        (_total / compressedSize) > maxCompressionRatio) {
      throw DocumentException.archiveLimitExceeded(
        'Decompressed compression ratio too high: $entryName',
      );
    }
    _builder.add(data);
  }

  @override
  void close() {}

  Uint8List takeBytes() => _builder.takeBytes();
}
