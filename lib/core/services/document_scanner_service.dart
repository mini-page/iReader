import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';

import '../document_engine/document_engine.dart';

class ScannedDocument {
  final String path;
  final String name;
  final String extension;
  final int sizeBytes;
  final DateTime lastModified;

  ScannedDocument({
    required this.path,
    required this.name,
    required this.extension,
    required this.sizeBytes,
    required this.lastModified,
  });

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get cleanTitle {
    if (name.contains('.')) {
      return name.substring(0, name.lastIndexOf('.'));
    }
    return name;
  }
}

class DocumentScannerService {
  static const Set<String> supportedExtensions =
      DocumentEngine.supportedExtensions;

  static Future<bool> requestStoragePermission() async {
    if (!Platform.isAndroid) return true;

    // Check MANAGE_EXTERNAL_STORAGE on Android 11+ (API 30+)
    var status = await Permission.manageExternalStorage.status;
    if (status.isGranted) return true;

    status = await Permission.manageExternalStorage.request();
    if (status.isGranted) return true;

    // Fallback to legacy storage permission
    final legacyStatus = await Permission.storage.request();
    return legacyStatus.isGranted;
  }

  static Future<bool> hasStoragePermission() async {
    if (!Platform.isAndroid) return true;
    final manage = await Permission.manageExternalStorage.isGranted;
    if (manage) return true;
    return await Permission.storage.isGranted;
  }

  static Future<List<ScannedDocument>> scanDeviceDocuments() async {
    try {
      final appDocs = await getApplicationDocumentsDirectory();
      final isAndroid = Platform.isAndroid;
      final sep = Platform.pathSeparator;
      return await Isolate.run(() => _scanInIsolate(appDocs.path, isAndroid, sep));
    } catch (e) {
      debugPrint('Error scanning documents: $e');
      return const [];
    }
  }

  static List<ScannedDocument> _scanInIsolate(
    String appDocsPath,
    bool isAndroid,
    String sep,
  ) {
    final List<ScannedDocument> results = [];
    final Set<String> visitedFiles = {};
    final Set<String> scannedRoots = {};

    void addFileIfSupported(File file) {
      final filePath = file.path;
      if (!visitedFiles.add(filePath)) return;

      final name = filePath.split(sep).last;
      final dotIdx = name.lastIndexOf('.');
      if (dotIdx <= 0 || dotIdx == name.length - 1) return;

      final ext = name.substring(dotIdx + 1).toLowerCase();
      if (!supportedExtensions.contains(ext)) return;

      try {
        final stat = file.statSync();
        results.add(ScannedDocument(
          path: filePath,
          name: name,
          extension: ext,
          sizeBytes: stat.size,
          lastModified: stat.modified,
        ));
      } catch (_) {}
    }

    void scanDirectory(Directory dir, int currentDepth, int maxDepth,
        {Set<String> skipDirs = const {}}) {
      if (currentDepth > maxDepth) return;
      try {
        final entities = dir.listSync(followLinks: false);
        for (final entity in entities) {
          final baseName = entity.path.split(sep).last;
          if (baseName.startsWith('.') || baseName == 'Android') continue;

          if (entity is File) {
            addFileIfSupported(entity);
          } else if (entity is Directory) {
            if (skipDirs.contains(entity.path)) continue;
            scanDirectory(entity, currentDepth + 1, maxDepth);
          }
        }
      } catch (_) {}
    }

    // 1. Scan app's internal documents folder (always accessible)
    final appDocsDir = Directory(appDocsPath);
    if (appDocsDir.existsSync()) {
      scanDirectory(appDocsDir, 0, 3);
    }

    // 2. Scan Android standard public storage locations without duplicating subtrees
    if (isAndroid) {
      final priorityRoots = [
        '/storage/emulated/0/Download',
        '/storage/emulated/0/Documents',
        '/storage/emulated/0/Books',
      ];

      for (final rootPath in priorityRoots) {
        final rootDir = Directory(rootPath);
        if (rootDir.existsSync()) {
          scannedRoots.add(rootPath);
          scanDirectory(rootDir, 0, 4);
        }
      }

      final storageRoot = Directory('/storage/emulated/0');
      if (storageRoot.existsSync()) {
        scanDirectory(storageRoot, 0, 2, skipDirs: scannedRoots);
      }
    }

    results.sort((a, b) => b.lastModified.compareTo(a.lastModified));
    return results;
  }
}
