import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppBuildConfig {
  final bool allowFullScan;
  final String flavor;

  const AppBuildConfig({
    required this.allowFullScan,
    required this.flavor,
  });

  bool get isGitHubBuild => allowFullScan;
  bool get isPlayStoreBuild => !allowFullScan;

  static const fallback = AppBuildConfig(
    allowFullScan: false,
    flavor: 'playstore',
  );
}

class SafLinkedDocument {
  final String uri;
  final String name;
  final String extension;
  final int sizeBytes;
  final DateTime lastModified;

  const SafLinkedDocument({
    required this.uri,
    required this.name,
    required this.extension,
    required this.sizeBytes,
    required this.lastModified,
  });

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get cleanTitle {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }
}

/// Bridges Android build flavor flags (`playstore` vs `github`) and
/// zero-permission Storage Access Framework (`ACTION_OPEN_DOCUMENT_TREE`) APIs.
class AppConfigService {
  AppConfigService._();

  static const _channel = MethodChannel('com.ireader.app/app_config');
  static AppBuildConfig? _cached;

  static Future<AppBuildConfig> getBuildConfig() async {
    if (_cached != null) return _cached!;
    if (!Platform.isAndroid) {
      return _cached = AppBuildConfig.fallback;
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getBuildConfig');
      if (raw != null) {
        return _cached = AppBuildConfig(
          allowFullScan: raw['allowFullScan'] == true,
          flavor: raw['flavor']?.toString() ?? 'playstore',
        );
      }
    } catch (_) {}
    return _cached = AppBuildConfig.fallback;
  }

  static Future<String?> pickSafFolder() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('pickSafFolder');
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>> getLinkedFolders() async {
    if (!Platform.isAndroid) return const [];
    try {
      final raw = await _channel.invokeListMethod<dynamic>('getLinkedFolders');
      return raw?.map((e) => e.toString()).toList(growable: false) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<bool> removeLinkedFolder(String uri) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>(
            'removeLinkedFolder',
            {'uri': uri},
          )) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<SafLinkedDocument>> scanLinkedFolders() async {
    if (!Platform.isAndroid) return const [];
    try {
      final raw = await _channel.invokeListMethod<dynamic>('scanLinkedFolders');
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map((m) => SafLinkedDocument(
                uri: m['uri']?.toString() ?? '',
                name: m['name']?.toString() ?? '',
                extension: m['extension']?.toString() ?? '',
                sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
                lastModified: DateTime.fromMillisecondsSinceEpoch(
                  (m['lastModifiedMs'] as num?)?.toInt() ?? 0,
                ),
              ))
          .where((d) => d.uri.isNotEmpty && d.name.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Future<Map<String, String>?> copyContentUriToCache(
    String uri, {
    String? fileName,
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'copyContentUriToCache',
        {'uri': uri, 'fileName': fileName},
      );
      if (raw == null) return null;
      final path = raw['value']?.toString();
      if (path == null || path.isEmpty) return null;
      return {
        'filePath': path,
        'fileName': raw['fileName']?.toString() ?? fileName ?? 'document',
      };
    } catch (_) {
      return null;
    }
  }
}

final appBuildConfigProvider = FutureProvider<AppBuildConfig>(
  (ref) => AppConfigService.getBuildConfig(),
);
