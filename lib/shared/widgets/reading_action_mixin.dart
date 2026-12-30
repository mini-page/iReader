import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:red_reader/core/services/ai_service.dart';
import 'package:red_reader/core/services/document_storage_service.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/features/home/data/sessions_provider.dart';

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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message, 
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black, 
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
        backgroundColor: isError 
            ? const Color(0xFFFF3B3B) 
            : (isDark ? const Color(0xFF2C2C2E) : Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 10,
        margin: const EdgeInsets.all(20),
      ),
    );
  }

  Future<void> pickFiles() async {
    if (mounted) {
      context.push('/documents');
    }
  }

  Future<void> handleAiTopicSearch(String topic) async {
    final aiService = ref.read(aiServiceProvider);
    final provider = await aiService.getProvider();
    if (provider == null) {
      if (mounted) {
        _showThemedSnackBar(
          'Gemini API key is required. Please set it in Settings.',
          isError: true,
        );
      }
      return;
    }

    setProcessing(true, 'RESEARCHING TOPIC WITH AI');
    try {
      final res = await provider.generateTopicWithTitle(topic);
      final title = res['title'] ?? topic;
      final content = res['content'] ?? '';

      if (content.trim().isEmpty) {
        throw Exception('No content was generated for this topic.');
      }

      // Automatically save as .txt document into iReader storage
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
      if (mounted) _showThemedSnackBar('AI Error: $e', isError: true);
    } finally {
      setProcessing(false);
    }
  }

  void showTopicDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Search Topics via AI', style: TextStyle(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Enter topic (e.g. Cognitive Psychology)...',
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF3B3B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              final val = controller.text.trim();
              Navigator.pop(ctx);
              if (val.isNotEmpty) {
                handleAiTopicSearch(val);
              }
            },
            child: const Text('Search & Read'),
          ),
        ],
      ),
    );
  }
}
