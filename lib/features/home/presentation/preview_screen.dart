import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/services/ai_service.dart';
import '../../../core/services/article_service.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../shared/widgets/ai_hub_popup.dart';
import '../../../shared/widgets/ai_key_required_dialog.dart';
import '../../../shared/widgets/app_ui_helpers.dart';
import '../../reader/presentation/reader_controller.dart';
import '../../settings/presentation/settings_controller.dart';

class PreviewScreen extends ConsumerStatefulWidget {
  final String? sessionId;
  final String initialTitle;
  final String initialContent;

  const PreviewScreen({
    super.key,
    this.sessionId,
    required this.initialTitle,
    required this.initialContent,
  });

  @override
  ConsumerState<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends ConsumerState<PreviewScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  final _articleService = ArticleService();
  bool _isBusy = false;
  bool _showAiPopup = false;
  String _busyLabel = 'PROCESSING...';
  String? _detectedUrl;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle);
    _contentController = TextEditingController(text: widget.initialContent);
    _contentController.addListener(_detectUrl);
    _detectUrl();
  }

  void _detectUrl() {
    final text = _contentController.text;
    final url = ArticleService.extractFirstUrl(text);
    final next = (url != null && ArticleService.isStandaloneUrl(text))
        ? url
        : null;
    if (next != _detectedUrl && mounted) {
      setState(() => _detectedUrl = next);
    }
  }

  @override
  void dispose() {
    _contentController.removeListener(_detectUrl);
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _fetchArticle(String url) async {
    setState(() {
      _isBusy = true;
      _busyLabel = 'EXTRACTING ARTICLE...';
    });
    final res = await _articleService.extractResultFromUrl(url);
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (res.isSuccess && res.article != null) {
      final a = res.article!;
      setState(() {
        if (_titleController.text.trim().isEmpty ||
            _titleController.text.trim() == 'Shared Text') {
          _titleController.text = a.title;
        }
        _contentController.text = a.content;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Extracted ${a.wordCount} words (${a.estimatedMinutes} min read).',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error ?? 'Could not extract article text.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleTransform(
    Future<String> Function(AIProvider p) action,
  ) async {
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

    setState(() {
      _isBusy = true;
      _busyLabel = 'RUNNING AI...';
    });
    try {
      final result = await action(provider);
      if (result.isNotEmpty && mounted) {
        setState(() {
          _contentController.text = result;
          _isBusy = false;
        });
      } else if (mounted) {
        setState(() => _isBusy = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isBusy = false);
        AppToast.show(
          context,
          AiErrorMapper.friendly(e, providerName: provider.meta.name),
          isError: true,
          accent: accent,
        );
      }
    }
  }

  Future<void> _saveSession(bool startReading) async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    final settings = ref.read(settingsProvider);

    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please provide a title.')),
      );
      return;
    }

    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Content cannot be empty.')),
      );
      return;
    }

    if (widget.sessionId != null) {
      await ref
          .read(sessionRepositoryProvider)
          .update(widget.sessionId!, title: title, content: content);
    }

    if (startReading) {
      await ref
          .read(readerProvider.notifier)
          .loadText(title, content, wpm: settings.defaultWpm);
      if (mounted) context.pushReplacement('/reader');
    } else {
      if (widget.sessionId == null) {
        await ref
            .read(sessionRepositoryProvider)
            .create(title: title, content: content, wpm: settings.defaultWpm);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Session saved to library.')),
        );
        context.pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final accent = Color(settings.orpColorValue);
    final popupSurface = isDark
        ? (settings.showOledBlack
            ? const Color(0xFF141416)
            : const Color(0xFF1C1C1E))
        : Colors.white;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final popupBottom = bottomSafe + 148;

    return PopScope(
      canPop: !_showAiPopup,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showAiPopup) {
          setState(() => _showAiPopup = false);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Scaffold(
            backgroundColor: isDark
                ? (settings.showOledBlack
                    ? Colors.black
                    : const Color(0xFF121212))
                : const Color(0xFFF6F6F6),
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              leading: Padding(
                padding: const EdgeInsets.all(8.0),
                child: _buildCircleButton(
                  context,
                  Icons.chevron_left_rounded,
                  () => context.pop(),
                  isDark,
                ),
              ),
              title: Text(
                widget.sessionId != null ? 'Edit Document' : 'Paste or Fetch URL',
                style: TextStyle(
                  color: onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              centerTitle: true,
              actions: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
                  child: _buildCircleButton(
                    context,
                    Icons.check_rounded,
                    () => _saveSession(false),
                    isDark,
                  ),
                ),
              ],
            ),
            body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'TITLE',
                    style: TextStyle(
                      color: onSurface.withValues(alpha: 0.5),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _titleController,
                    style: TextStyle(
                      color: onSurface,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Auto-filled when fetching a URL',
                      hintStyle:
                          TextStyle(color: onSurface.withValues(alpha: 0.25)),
                      filled: true,
                      fillColor: onSurface.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                    ),
                  ),
                  if (_detectedUrl != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF3B3B).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color:
                              const Color(0xFFFF3B3B).withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.globe,
                            color: Color(0xFFFF3B3B),
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Web link detected — extract clean article text',
                              style: TextStyle(
                                color: onSurface,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFFF3B3B),
                              visualDensity: VisualDensity.compact,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () => _fetchArticle(_detectedUrl!),
                            child: const Text(
                              'Fetch',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    'CONTENT OR ARTICLE URL',
                    style: TextStyle(
                      color: onSurface.withValues(alpha: 0.5),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: TextField(
                            controller: _contentController,
                            maxLines: null,
                            expands: true,
                            textAlignVertical: TextAlignVertical.top,
                            style: TextStyle(
                              color: onSurface,
                              fontSize: 16,
                              height: 1.5,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Paste text or an https:// article link...',
                              hintStyle: TextStyle(
                                  color: onSurface.withValues(alpha: 0.25)),
                              filled: true,
                              fillColor: onSurface.withValues(alpha: 0.05),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding:
                                  const EdgeInsets.fromLTRB(16, 16, 16, 76),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 12,
                          bottom: 12,
                          child: AiHubIconButton(
                            size: 50,
                            iconSize: 20,
                            elevated: true,
                            isOpen: _showAiPopup,
                            onSurface: onSurface,
                            accent: accent,
                            surfaceColor: popupSurface,
                            tooltip: 'AI & Actions',
                            onTap: () {
                              AppHaptics.select();
                              FocusScope.of(context).unfocus();
                              setState(() => _showAiPopup = !_showAiPopup);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: () => _saveSession(true),
                    child: Text(
                      'Start Reading',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: accent.computeLuminance() > 0.55
                            ? Colors.black
                            : Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_isBusy)
              Container(
                color: Colors.black.withValues(alpha: 0.65),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(
                        color: Color(0xFFFF3B3B),
                        strokeWidth: 4,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _busyLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
    if (_showAiPopup)
      AnchoredAiPopupOverlay(
        onDismiss: () {
          AppHaptics.tap();
          setState(() => _showAiPopup = false);
        },
        scaleAlignment: Alignment.bottomRight,
        bottom: popupBottom,
        right: 20,
        isDark: isDark,
        surfaceColor: popupSurface,
        onSurface: onSurface,
        maxHeightFactor: 0.60,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AiPopupSectionTitle(
                'AI ACTIONS',
                color: onSurface.withValues(alpha: 0.45),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 70,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    AiPopupActionCircle(
                      icon: LucideIcons.fileText,
                      label: 'Summarize',
                      onSurface: onSurface,
                      accent: accent,
                      onTap: () {
                        setState(() => _showAiPopup = false);
                        _handleTransform(
                          (p) => p.summarize(_contentController.text),
                        );
                      },
                    ),
                    AiPopupActionCircle(
                      icon: LucideIcons.wand2,
                      label: 'Simplify',
                      onSurface: onSurface,
                      accent: accent,
                      onTap: () {
                        setState(() => _showAiPopup = false);
                        _handleTransform(
                          (p) => p.simplify(_contentController.text),
                        );
                      },
                    ),
                    AiPopupActionCircle(
                      icon: LucideIcons.languages,
                      label: 'Translate',
                      onSurface: onSurface,
                      accent: accent,
                      onTap: () async {
                        setState(() => _showAiPopup = false);
                        final lang = await showLanguagePickerSheet(
                          context,
                          surfaceColor: popupSurface,
                          onSurface: onSurface,
                          accent: accent,
                        );
                        if (lang != null && mounted) {
                          _handleTransform(
                            (p) => p.translate(_contentController.text, lang),
                          );
                        }
                      },
                    ),
                    AiPopupActionCircle(
                      icon: LucideIcons.listChecks,
                      label: 'Key Points',
                      onSurface: onSurface,
                      accent: accent,
                      onTap: () {
                        setState(() => _showAiPopup = false);
                        _handleTransform(
                          (p) => p.transformCustom(
                            _contentController.text,
                            'Extract the key takeaways and main points cleanly for speed reading.',
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              AiPopupSectionTitle(
                'PASTE & OPTIONS',
                color: onSurface.withValues(alpha: 0.45),
              ),
              const SizedBox(height: 6),
              AiPopupOptionRow(
                icon: LucideIcons.clipboardPaste,
                title: 'Paste from clipboard',
                subtitle: 'Append or replace editor content',
                onSurface: onSurface,
                accent: accent,
                onTap: () {
                  setState(() => _showAiPopup = false);
                  _pasteFromClipboard();
                },
              ),
              if (_detectedUrl != null)
                AiPopupOptionRow(
                  icon: LucideIcons.globe,
                  title: 'Fetch clean article',
                  subtitle: _detectedUrl,
                  onSurface: onSurface,
                  accent: accent,
                  onTap: () {
                    final url = _detectedUrl!;
                    setState(() => _showAiPopup = false);
                    _fetchArticle(url);
                  },
                ),
              AiPopupOptionRow(
                icon: LucideIcons.bookmarkPlus,
                title: 'Save to library',
                subtitle: 'Store without starting reader',
                onSurface: onSurface,
                accent: accent,
                onTap: () {
                  setState(() => _showAiPopup = false);
                  _saveSession(false);
                },
              ),
              AiPopupOptionRow(
                icon: LucideIcons.trash2,
                title: 'Clear text',
                subtitle: 'Reset title and content fields',
                onSurface: onSurface,
                accent: accent,
                onTap: () {
                  setState(() {
                    _showAiPopup = false;
                    _titleController.clear();
                    _contentController.clear();
                  });
                },
              ),
            ],
          ),
        ),
      ),
    ],
    ),
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      AppToast.show(context, 'Clipboard is empty.');
      return;
    }
    setState(() {
      _contentController.text = text;
    });
    _detectUrl();
  }

  Widget _buildCircleButton(
    BuildContext context,
    IconData icon,
    VoidCallback onTap,
    bool isDark, {
    Color? color,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.1)
            : Colors.black.withValues(alpha: 0.05),
        shape: BoxShape.circle,
      ),
      child: IconButton(
        icon: Icon(
          icon,
          color: color ?? (isDark ? Colors.white : Colors.black),
          size: 20,
        ),
        onPressed: onTap,
      ),
    );
  }
}
