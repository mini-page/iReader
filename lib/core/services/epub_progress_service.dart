import 'package:shared_preferences/shared_preferences.dart';

class EpubReadingPosition {
  final int chapterIndex;
  final double scrollOffset;

  const EpubReadingPosition({
    required this.chapterIndex,
    required this.scrollOffset,
  });
}

/// Persists last-read EPUB chapter index and scroll offset per file path.
class EpubProgressService {
  EpubProgressService._();

  static String _keyFor(String filePath) => 'epub_pos_${filePath.hashCode}';

  static Future<EpubReadingPosition?> load(String filePath) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyFor(filePath));
    if (raw == null) return null;
    final parts = raw.split('|');
    if (parts.length != 2) return null;
    final ch = int.tryParse(parts[0]) ?? 0;
    final offset = double.tryParse(parts[1]) ?? 0.0;
    return EpubReadingPosition(chapterIndex: ch, scrollOffset: offset);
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
