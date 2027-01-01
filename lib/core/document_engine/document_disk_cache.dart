import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'document_models.dart';

/// SHA-256 keyed JSON document cache and cover thumbnail cache with LRU
/// eviction under `getApplicationSupportDirectory()/doc_cache/`.
class DocumentDiskCache {
  static const int defaultMaxCacheBytes = 50 * 1024 * 1024;
  static const int defaultMaxEntries = 100;
  static const List<String> _coverExtensions = ['jpg', 'png', 'webp'];

  final Directory? _overrideBaseDir;
  final int maxCacheBytes;
  final int maxEntries;
  int _accessTick = 0;
  final Map<String, int> _accessOrder = {};
  DateTime _lastTouch = DateTime.fromMillisecondsSinceEpoch(0);

  void _recordAccess(String path) {
    _accessOrder[path] = ++_accessTick;
  }

  DateTime _nextTouchTime() {
    final now = DateTime.now();
    // Ensure monotonic timestamps even on filesystems with coarse mtime ticks.
    if (!now.isAfter(_lastTouch)) {
      _lastTouch = _lastTouch.add(const Duration(seconds: 2));
    } else {
      _lastTouch = now;
    }
    return _lastTouch;
  }

  DocumentDiskCache({
    Directory? baseDir,
    this.maxCacheBytes = defaultMaxCacheBytes,
    this.maxEntries = defaultMaxEntries,
  }) : _overrideBaseDir = baseDir;

  static String sha256Hex(String input) {
    return sha256.convert(utf8.encode(input)).toString();
  }

  static String computeKey(
    String filePath, {
    required int sizeBytes,
    required int modifiedMillis,
  }) {
    return sha256Hex('$filePath|$sizeBytes|$modifiedMillis');
  }

  Future<Directory> _baseDir() async {
    if (_overrideBaseDir != null) return _overrideBaseDir;
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}doc_cache');
  }

  Future<Directory> _docsDir() async {
    final base = await _baseDir();
    final dir = Directory('${base.path}${Platform.pathSeparator}v1');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _coversDir() async {
    final base = await _baseDir();
    final dir = Directory('${base.path}${Platform.pathSeparator}covers');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<ParsedDocument?> read(String key) async {
    try {
      final dir = await _docsDir();
      final file = File('${dir.path}${Platform.pathSeparator}$key.json');
      if (!await file.exists()) return null;

      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        await file.delete();
        return null;
      }

      // Touch mtime for cross-session LRU ordering and record in-process order
      // so coarse filesystem timestamps cannot evict freshly-read entries.
      _recordAccess(file.path);
      try {
        await file.setLastModified(_nextTouchTime());
      } catch (_) {}
      return ParsedDocument.fromJson(decoded);
    } catch (_) {
      try {
        final dir = await _docsDir();
        final file = File('${dir.path}${Platform.pathSeparator}$key.json');
        if (await file.exists()) await file.delete();
      } catch (_) {}
      return null;
    }
  }

  Future<void> write(String key, ParsedDocument document) async {
    try {
      final dir = await _docsDir();
      final targetPath = '${dir.path}${Platform.pathSeparator}$key.json';
      final tmpFile = File('$targetPath.tmp');
      final encoded = jsonEncode(document.toJson());
      await tmpFile.writeAsString(encoded, flush: true);

      final targetFile = File(targetPath);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tmpFile.rename(targetPath);
      _recordAccess(targetPath);
      try {
        await File(targetPath).setLastModified(_nextTouchTime());
      } catch (_) {}

      await _evictIfNeeded(dir);
    } catch (_) {
      // Cache failures must never break document opening.
    }
  }

  Future<String?> getCoverPath(String key) async {
    try {
      final dir = await _coversDir();
      for (final ext in _coverExtensions) {
        final candidate = File('${dir.path}${Platform.pathSeparator}$key.$ext');
        if (await candidate.exists()) {
          await candidate.setLastModified(DateTime.now());
          return candidate.path;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> saveCover(String key, Uint8List bytes, String ext) async {
    if (bytes.isEmpty) return null;
    final lower = ext.toLowerCase();
    final safeExt = _coverExtensions.contains(lower) ? lower : 'jpg';
    try {
      final dir = await _coversDir();
      final out = File('${dir.path}${Platform.pathSeparator}$key.$safeExt');
      await out.writeAsBytes(bytes, flush: true);
      await _evictIfNeeded(dir);
      return out.path;
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    try {
      final base = await _baseDir();
      if (await base.exists()) {
        await base.delete(recursive: true);
      }
    } catch (_) {}
  }

  Future<int> getTotalSizeBytes() async {
    var total = 0;
    try {
      final base = await _baseDir();
      if (!await base.exists()) return 0;
      await for (final entity in base.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          final stat = await entity.stat();
          total += stat.size;
        }
      }
    } catch (_) {}
    return total;
  }

  Future<void> _evictIfNeeded(Directory dir) async {
    final entries = <({File file, int size, DateTime modified})>[];
    var totalBytes = 0;

    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      if (entity.path.endsWith('.tmp')) continue;
      final stat = await entity.stat();
      totalBytes += stat.size;
      entries.add((file: entity, size: stat.size, modified: stat.modified));
    }

    if (totalBytes <= maxCacheBytes && entries.length <= maxEntries) return;

    entries.sort((a, b) {
      final tickA = _accessOrder[a.file.path] ?? 0;
      final tickB = _accessOrder[b.file.path] ?? 0;
      if (tickA != tickB) return tickA.compareTo(tickB);
      return a.modified.compareTo(b.modified);
    });
    var count = entries.length;
    for (final entry in entries) {
      if (totalBytes <= maxCacheBytes && count <= maxEntries) break;
      try {
        await entry.file.delete();
        _accessOrder.remove(entry.file.path);
        totalBytes -= entry.size;
        count--;
      } catch (_) {}
    }
  }
}
