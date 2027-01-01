import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:red_reader/core/document_engine/document_engine.dart';
import 'package:red_reader/core/services/ai_service.dart';
import 'package:red_reader/core/services/document_storage_service.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/features/home/data/sessions_provider.dart';
import 'package:red_reader/shared/widgets/ai_key_required_dialog.dart';
import 'package:red_reader/shared/widgets/ai_topic_search_sheet.dart';
import 'package:red_reader/shared/widgets/app_ui_helpers.dart';

mixin ReadingActionMixin<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool isProcessing = false;
  String processingLabel = 'PROCESSING';

  void setProcessing(bool value, [String label = 'PROCESSING']) {
    if (mounted) {
      setState(() {
        isProcessing = value;
        processingLabel = label;
      });
    }
  }

  void _showThemedSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    final accent = Color(ref.read(settingsProvider).orpColorValue);
    AppToast.show(context, message, isError: isError, accent: accent);
  }

  /// Opens the in-app Documents hub when the user enables it in Settings;
  /// otherwise (default OFF) opens Android's system file picker directly
  /// with zero broad storage permissions.
  Future<void> pickFiles() async {
    if (!mounted) return;
    final settings = ref.read(settingsProvider);
    if (settings.useInAppDocumentBrowser) {
      context.push('/documents');
      return;
    }

    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: DocumentEngine.supportedExtensions.toList()..sort(),
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final path = picked.path;
      final name = picked.name;
      if (path == null) {
        _showThemedSnackBar(
          'Could not access that file path. Please choose a local file.',
          isError: true,
        );
        return;
      }
      if (mounted) {
        context.push('/document-viewer', extra: {
          'filePath': path,
          'fileName': name,
        });
      }
    } catch (e) {
      _showThemedSnackBar('Error picking file: $e', isError: true);
    }
  }

  Future<void> handleAiTopicSearch(String topic) async {
    final aiService = ref.read(aiServiceProvider);
    final accent = Color(ref.read(settingsProvider).orpColorValue);
    var provider = await aiService.getProvider();
    if (provider == null) {
      if (!mounted) return;
      final saved = await showAiKeyRequiredDialog(context, accent: accent);
      if (!saved || !mounted) return;
      provider = await aiService.getProvider();
      if (provider == null) return;
    }

    setProcessing(true, 'RESEARCHING TOPIC WITH AI');
    try {
      final res = await provider.generateTopicWithTitle(topic);
      final title = res['title'] ?? topic;
      final content = res['content'] ?? '';

      if (content.trim().isEmpty) {
        throw const AiException('No content was generated for this topic.');
      }

      try {
        await DocumentStorageService.saveAsTxt(title, content);
      } catch (_) {}

      if (mounted) {
        final settings = ref.read(settingsProvider);
        await ref.read(readerProvider.notifier).loadText(
              title,
              content,
              wpm: settings.defaultWpm,
              chunkSize: settings.defaultChunkSize,
            );

        if (mounted) {
          context.push('/reader');
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              ref.read(sessionsProvider.notifier).refresh();
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        _showThemedSnackBar(
          AiErrorMapper.friendly(e, providerName: provider.meta.name),
          isError: true,
        );
      }
    } finally {
      setProcessing(false);
    }
  }

  Future<void> showTopicDialog() async {
    final topic = await showAiTopicSearchSheet(context);
    if (topic != null && topic.trim().isNotEmpty && mounted) {
      handleAiTopicSearch(topic.trim());
    }
  }
}
