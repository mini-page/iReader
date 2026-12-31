import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/bookmarks/domain/bookmark.dart';
import '../../features/bookmarks/data/bookmark_repository.dart';
import '../../features/library/data/session_repository.dart';
import '../../shared/models/session.dart';

final smartBackupServiceProvider = Provider((ref) => SmartBackupService());

class BackupInfo {
  final bool exists;
  final DateTime? lastBackupAt;
  final int sizeBytes;
  final int sessionsCount;
  final int bookmarksCount;

  const BackupInfo({
    required this.exists,
    this.lastBackupAt,
    this.sizeBytes = 0,
    this.sessionsCount = 0,
    this.bookmarksCount = 0,
  });

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}

/// Lightweight, smart automatic local backup service.
///
/// Writes compact JSON snapshots of sessions & bookmarks to
/// `ireader_auto_backup.json` in the app's documents directory with a debounce
/// so frequent reading progress updates never thrash disk I/O.
class SmartBackupService {
  static const _fileName = 'ireader_auto_backup.json';
  Timer? _debounceTimer;
  int _lastFingerprint = 0;

  Future<File> _backupFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}${Platform.pathSeparator}$_fileName');
  }

  /// Debounced smart backup — skips writing if content fingerprint is unchanged.
  void scheduleAutoBackup({Duration delay = const Duration(seconds: 4)}) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () {
      createBackup(skipIfUnchanged: true);
    });
  }

  Future<BackupInfo> createBackup({bool skipIfUnchanged = false}) async {
    try {
      final sessionRepo = SessionRepository();
      final bookmarkRepo = BookmarkRepository();

      final sessions = await sessionRepo.all();
      final bookmarks = await bookmarkRepo.getAll();

      final payload = jsonEncode({
        'version': 1,
        'createdAt': DateTime.now().toIso8601String(),
        'sessions': sessions.map((s) => s.toJson()).toList(),
        'bookmarks': bookmarks.map((b) => b.toJson()).toList(),
      });

      final fingerprint = payload.length ^ sessions.length ^ (bookmarks.length << 4);
      final file = await _backupFile();
      if (skipIfUnchanged && fingerprint == _lastFingerprint && await file.exists()) {
        return getBackupInfo();
      }

      await file.writeAsString(payload, flush: true);
      _lastFingerprint = fingerprint;

      return BackupInfo(
        exists: true,
        lastBackupAt: DateTime.now(),
        sizeBytes: payload.length,
        sessionsCount: sessions.length,
        bookmarksCount: bookmarks.length,
      );
    } catch (e) {
      debugPrint('SmartBackupService.createBackup failed: $e');
      return const BackupInfo(exists: false);
    }
  }

  Future<BackupInfo> getBackupInfo() async {
    try {
      final file = await _backupFile();
      if (!await file.exists()) return const BackupInfo(exists: false);

      final raw = await file.readAsString();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final createdAt = DateTime.tryParse(decoded['createdAt'] as String? ?? '');
      final sessions = decoded['sessions'] as List? ?? const [];
      final bookmarks = decoded['bookmarks'] as List? ?? const [];
      final stat = await file.stat();

      return BackupInfo(
        exists: true,
        lastBackupAt: createdAt ?? stat.modified,
        sizeBytes: stat.size,
        sessionsCount: sessions.length,
        bookmarksCount: bookmarks.length,
      );
    } catch (_) {
      return const BackupInfo(exists: false);
    }
  }

  Future<({int sessions, int bookmarks})?> restoreLatest() async {
    try {
      final file = await _backupFile();
      if (!await file.exists()) return null;

      final raw = await file.readAsString();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final sessionsJson = decoded['sessions'] as List? ?? const [];
      final bookmarksJson = decoded['bookmarks'] as List? ?? const [];

      final sessionRepo = SessionRepository();
      final bookmarkRepo = BookmarkRepository();

      var sCount = 0;
      for (final item in sessionsJson) {
        final s = Session.fromJson(Map<dynamic, dynamic>.from(item as Map));
        await sessionRepo.save(s);
        sCount++;
      }

      var bCount = 0;
      for (final item in bookmarksJson) {
        final b = Bookmark.fromJson(Map<dynamic, dynamic>.from(item as Map));
        await bookmarkRepo.add(b);
        bCount++;
      }

      return (sessions: sCount, bookmarks: bCount);
    } catch (e) {
      debugPrint('SmartBackupService.restoreLatest failed: $e');
      return null;
    }
  }
}
