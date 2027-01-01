import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EpubReadingPosition {
  final int chapterIndex;
  final double scrollOffset;

  const EpubReadingPosition({
    required this.chapterIndex,
    required this.scrollOffset,
  });
}

/// Persists last-read EPUB chapter index and scroll offset per file path using
/// SHA-256 keys (with fallback read from legacy `hashCode` keys).
class EpubProgressService {
  EpubProgressService._();

  static String _keyFor(String filePath) {
    final digest = sha256.convert(utf8.encode(filePath)).toString();
    return 'epub_pos_v2_$digest';
  }

  static String _legacyKeyFor(String filePath) => 'epub_pos_${filePath.hashCode}';

  static EpubReadingPosition? _decode(String? raw) {
    if (raw == null) return null;
    final parts = raw.split('|');
    if (parts.length != 2) return null;
    final ch = int.tryParse(parts[0]) ?? 0;
    final offset = double.tryParse(parts[1]) ?? 0.0;
    return EpubReadingPosition(chapterIndex: ch, scrollOffset: offset);
  }

  static Future<EpubReadingPosition?> load(String filePath) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _keyFor(filePath);
    final raw = prefs.getString(key);
    if (raw != null) return _decode(raw);

    final legacyRaw = prefs.getString(_legacyKeyFor(filePath));
    final legacyPos = _decode(legacyRaw);
    if (legacyPos != null && legacyRaw != null) {
      // Quietly migrate legacy entry to stable SHA-256 key.
      await prefs.setString(key, legacyRaw);
    }
    return legacyPos;
  }

  static Future<void> save(
    String filePath, {
    required int chapterIndex,
    required double scrollOffset,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyFor(filePath),
      '$chapterIndex|${scrollOffset.clamp(0.0, 1000000.0).toStringAsFixed(1)}',
    );
  }
}
