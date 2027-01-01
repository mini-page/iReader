import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import 'package:red_reader/core/document_engine/document_engine.dart';
import 'package:red_reader/core/services/ai_service.dart';
import 'package:red_reader/core/services/document_storage_service.dart';
import 'package:red_reader/core/services/epub_progress_service.dart';
import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/features/home/data/sessions_provider.dart';
import 'package:red_reader/shared/widgets/ai_hub_popup.dart';
import 'package:red_reader/shared/widgets/ai_key_required_dialog.dart';
import 'package:red_reader/shared/widgets/app_ui_helpers.dart';
import 'package:red_reader/shared/widgets/bionic_text.dart';

class DocumentViewerScreen extends ConsumerStatefulWidget {
  final String filePath;
  final String? fileName;
  final String? initialContent;

  const DocumentViewerScreen({
    super.key,
    required this.filePath,
    this.fileName,
    this.initialContent,
  });

  @override
  ConsumerState<DocumentViewerScreen> createState() => _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends ConsumerState<DocumentViewerScreen> {
  bool _isLoading = true;
  bool _isExtractingPdfText = false;
  bool _isPdf = false;
  bool _isEpub = false;
  String _title = '';
  String? _author;
  String _content = '';
  String _fullBookText = '';
  String _formatBadge = '';
  List<String> _paragraphs = const [];
  List<DocumentSection> _sections = const [];
  int _selectedSectionIndex = 0;
  String? _errorMessage;
  double _readerFontSize = 16.0;
  String? _pdfExtractNote;
  bool _isSavedAsTxt = false;
  bool _showAiPopup = false;
  late final PdfViewerController _pdfViewerController;
  final ScrollController _textScrollController = ScrollController();
  DateTime? _lastProgressSaveAt;

  bool get _hasMultiSections => !_isPdf && _sections.length > 1;

  void _setContent(String text) {
    _content = text;
    _paragraphs = text
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
  }

  void _onTextScroll() {
    if (!_hasMultiSections || !_textScrollController.hasClients) return;
    final now = DateTime.now();
    if (_lastProgressSaveAt != null &&
        now.difference(_lastProgressSaveAt!) < const Duration(milliseconds: 800)) {
      return;
    }
    _lastProgressSaveAt = now;
    EpubProgressService.save(
      widget.filePath,
      chapterIndex: _selectedSectionIndex,
      scrollOffset: _textScrollController.offset,
    );
  }

  @override
  void initState() {
    super.initState();
    _pdfViewerController = PdfViewerController();
    _textScrollController.addListener(_onTextScroll);
    _initDocument();
  }

  @override
  void dispose() {
    if (_hasMultiSections && _textScrollController.hasClients) {
      EpubProgressService.save(
        widget.filePath,
        chapterIndex: _selectedSectionIndex,
        scrollOffset: _textScrollController.offset,
      );
    }
    _textScrollController.removeListener(_onTextScroll);
    _textScrollController.dispose();
    _pdfViewerController.dispose();
    super.dispose();
  }

  Future<void> _initDocument() async {
    final name = widget.fileName ?? widget.filePath.split(Platform.pathSeparator).last;
    _title = name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;

    final dotIdx = name.lastIndexOf('.');
    final ext = (dotIdx >= 0 && dotIdx < name.length - 1)
        ? name.substring(dotIdx + 1).toLowerCase()
        : widget.filePath.split('.').last.toLowerCase();
    _formatBadge = ext.toUpperCase();
    _isPdf = ext == 'pdf';
    _isEpub = ext == 'epub';

    if (widget.initialContent != null && widget.initialContent!.isNotEmpty) {
      if (!mounted) return;
      setState(() {
        _setContent(widget.initialContent!);
        _fullBookText = widget.initialContent!;
        _isLoading = false;
      });
      return;
    }

    try {
      final file = File(widget.filePath);
      if (!await file.exists()) {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'File not found at: ${widget.filePath}';
          _isLoading = false;
        });
        return;
      }

      if (_isPdf) {
        // Render PDF visually immediately; extract layout-reflowed text lazily
        // (2-col order + header/footer stripping + hyphen de-wrap) in isolate.
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isExtractingPdfText = true;
        });
        _extractPdfTextInBackground(widget.filePath);
        return;
      }

      final doc = await DocumentEngine.open(
        widget.filePath,
        fileName: widget.fileName,
      );
      if (!mounted) return;

      _isEpub = doc.metadata.format == DocumentFormat.epub;
      _formatBadge = doc.metadata.format.label;

      if (doc.metadata.format == DocumentFormat.pdf) {
        _isPdf = true;
        setState(() {
          _title = doc.metadata.title;
          _author = doc.metadata.author;
          _setContent(doc.fullText);
          _fullBookText = doc.fullText;
          _pdfExtractNote = doc.extractNote;
          _isLoading = false;
        });
        return;
      }

      final sections = doc.sections.isNotEmpty
          ? doc.sections
          : [DocumentSection(title: doc.metadata.title, text: doc.fullText)];

      if (sections.length > 1) {
        final saved = await EpubProgressService.load(widget.filePath);
        final startIdx = saved != null
            ? saved.chapterIndex.clamp(0, sections.length - 1)
            : 0;
        final startOffset = saved?.scrollOffset ?? 0.0;

        setState(() {
          _title = doc.metadata.title;
          _author = doc.metadata.author;
          _sections = sections;
          _selectedSectionIndex = startIdx;
          _fullBookText = doc.fullText;
          _setContent(sections[startIdx].text);
          _isLoading = false;
        });

        if (startOffset > 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_textScrollController.hasClients) {
              _textScrollController.jumpTo(
                startOffset.clamp(
                  0.0,
                  _textScrollController.position.maxScrollExtent,
                ),
              );
            }
          });
        }
      } else {
        setState(() {
          _title = doc.metadata.title;
          _author = doc.metadata.author;
          _sections = sections;
          _selectedSectionIndex = 0;
          _fullBookText = doc.fullText;
          _setContent(doc.fullText);
          _isLoading = false;
        });
      }
    } on DocumentException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Failed to load document: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _extractPdfTextInBackground(String filePath) async {
    String extractedText = '';
    String? pdfNote;
    try {
      extractedText = await DocumentEngine.extractPdfText(filePath);
    } on DocumentException catch (e) {
      pdfNote = e.message;
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('password') || msg.contains('encrypt')) {
        pdfNote = 'This PDF is password-protected, so text extraction is unavailable.';
      } else {
        pdfNote = 'Could not extract selectable text from this PDF.';
      }
    }
    if (!mounted) return;
    setState(() {
      _setContent(extractedText);
      _fullBookText = extractedText;
      _pdfExtractNote = pdfNote;
      _isExtractingPdfText = false;
    });
  }

  void _showSectionSheet() {
    if (_sections.length <= 1) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final sheetColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final label = _isEpub ? 'Chapters' : 'Sections';

    AppHaptics.select();
    showModalBottomSheet(
      context: context,
      backgroundColor: sheetColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: onSurface.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Text(
                    '$label (${_sections.length})',
                    style: GoogleFonts.lexend(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: onSurface,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _sections.length,
                itemBuilder: (ctx, i) {
                  final sec = _sections[i];
                  final selected = i == _selectedSectionIndex;
                  return ListTile(
                    title: Text(
                      sec.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? const Color(0xFFFF3B3B) : onSurface,
                        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    trailing: selected
                        ? const Icon(Icons.check_rounded, color: Color(0xFFFF3B3B))
                        : null,
                    onTap: () {
                      AppHaptics.select();
                      setState(() {
                        _selectedSectionIndex = i;
                        _setContent(sec.text);
                      });
                      EpubProgressService.save(
                        widget.filePath,
                        chapterIndex: i,
                        scrollOffset: 0.0,
                      );
                      if (_textScrollController.hasClients) {
                        _textScrollController.jumpTo(0.0);
                      }
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  int get _wordCount {
    if (_content.trim().isEmpty) return 0;
    return _content.trim().split(RegExp(r'\s+')).length;
  }

  int get _estimatedMinutes {
    return (_wordCount / 220).ceil();
  }

  Future<void> _saveAsTxtFile({bool showPrompt = true}) async {
    if (_content.trim().isEmpty) {
      _showNoTextDialog();
      return;
    }

    if (showPrompt) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Save to App Storage?'),
          content: Text(
            'Save "$_title" as a .txt document into iReader storage for offline access?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF3B3B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save .txt'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;
    }

    try {
      final savedFile = await DocumentStorageService.saveAsTxt(_title, _content);
      setState(() {
        _isSavedAsTxt = true;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved to: ${savedFile.path.split(Platform.pathSeparator).last}'),
            backgroundColor: const Color(0xFF34C759),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save file: $e'),
            backgroundColor: const Color(0xFFFF3B3B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _copyAllText() {
    if (_content.trim().isEmpty) {
      _showNoTextDialog();
      return;
    }
    Clipboard.setData(ClipboardData(text: _content));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Copied document text to clipboard!'),
        backgroundColor: Color(0xFF34C759),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showNoTextDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('No Selectable Text'),
        content: Text(
          _isPdf
              ? (_pdfExtractNote ??
                  'This PDF appears to be a scanned document or form without digital selectable text. You can view the document visually, but speed reading and AI text features require extractable text.')
              : 'This document does not contain readable text content.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _startFastReading({String? overrideContent, String? overrideTitle}) async {
    String textToRead = overrideContent ?? _content;
    String titleToRead = overrideTitle ?? _title;

    if (overrideContent == null && _hasMultiSections) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1C1C1E)
            : Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Start Fast Reading',
                  style: GoogleFonts.lexend(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(LucideIcons.bookmark, color: Color(0xFFFF3B3B)),
                  title: Text(
                    'Current ${_isEpub ? 'Chapter' : 'Section'} (${_selectedSectionIndex + 1}/${_sections.length})',
                  ),
                  subtitle: Text(
                    _sections[_selectedSectionIndex].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(ctx, 'section'),
                ),
                ListTile(
                  leading: const Icon(LucideIcons.bookOpen, color: Color(0xFFFF3B3B)),
                  title: const Text('Full Document'),
                  subtitle: Text('${_sections.length} sections combined'),
                  onTap: () => Navigator.pop(ctx, 'full'),
                ),
              ],
            ),
          ),
        ),
      );
      if (choice == null) return;
      if (choice == 'full') {
        textToRead = _fullBookText;
        titleToRead = _title;
      } else {
        titleToRead = '$_title — ${_sections[_selectedSectionIndex].title}';
      }
    }

    if (textToRead.trim().isEmpty) {
      _showNoTextDialog();
      return;
    }

    final settings = ref.read(settingsProvider);

    await ref.read(readerProvider.notifier).loadText(
      titleToRead,
      textToRead,
      wpm: settings.defaultWpm,
      chunkSize: settings.defaultChunkSize,
    );

    if (mounted) {
      await context.push('/reader');
      ref.read(sessionsProvider.notifier).refresh();
    }
  }

  void _toggleAiPopup() {
    AppHaptics.select();
    setState(() => _showAiPopup = !_showAiPopup);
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
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final ext = _formatBadge.isNotEmpty
        ? _formatBadge
        : widget.filePath.split('.').last.toUpperCase();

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
              backgroundColor: isDark
                  ? (settings.showOledBlack
                      ? Colors.black
                      : const Color(0xFF1C1C1E))
                  : Colors.white,
              elevation: 0,
              leading: IconButton(
                icon:
                    Icon(Icons.chevron_left_rounded, color: onSurface, size: 30),
                onPressed: () => Navigator.pop(context),
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.lexend(
                      color: onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          ext,
                          style: TextStyle(
                            color: accent,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _isPdf
                              ? (_isExtractingPdfText
                                  ? 'Visual PDF • reflowing text...'
                                  : (_wordCount > 0
                                      ? '$_wordCount words • Reflowed PDF'
                                      : 'Visual PDF Viewer'))
                              : (_hasMultiSections
                                  ? '${_isEpub ? 'Ch' : 'Sec'} ${_selectedSectionIndex + 1}/${_sections.length}${_author != null ? ' • $_author' : ' • $_wordCount words'}'
                                  : '$_wordCount words • $_estimatedMinutes min read'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: onSurface.withValues(alpha: 0.5),
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            body: _isLoading
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: accent),
                        const SizedBox(height: 16),
                        const Text('Loading document in-app...'),
                      ],
                    ),
                  )
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.error_outline_rounded,
                                  color: accent, size: 48),
                              const SizedBox(height: 16),
                              Text(_errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: onSurface)),
                              const SizedBox(height: 24),
                              FilledButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Go Back'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : Stack(
                        children: [
                          // Document Viewport: PDF Viewer if PDF, else virtualized paragraph ListView
                          Positioned.fill(
                            child: _isPdf
                                ? SfPdfViewer.file(
                                    File(widget.filePath),
                                    controller: _pdfViewerController,
                                    canShowScrollHead: true,
                                    canShowScrollStatus: true,
                                    onDocumentLoadFailed: (details) {
                                      setState(() {
                                        _errorMessage =
                                            'PDF render error: ${details.description}';
                                      });
                                    },
                                  )
                                : _paragraphs.isEmpty
                                    ? Center(
                                        child: Text(
                                          '(No text content)',
                                          style: TextStyle(
                                            color: onSurface.withValues(
                                                alpha: 0.5),
                                            fontSize: _readerFontSize,
                                          ),
                                        ),
                                      )
                                    : SelectionArea(
                                        child: ListView.builder(
                                          controller: _textScrollController,
                                          padding: EdgeInsets.fromLTRB(
                                              24, 20, 24, bottomInset + 96),
                                          itemCount: _paragraphs.length,
                                          itemBuilder: (context, index) {
                                            final pStyle = TextStyle(
                                              color: onSurface,
                                              fontSize: _readerFontSize,
                                              height: 1.7,
                                              fontFamily: settings.fontFamily,
                                            );
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 16),
                                              child: settings.bionicReading
                                                  ? BionicParagraphText(
                                                      text: _paragraphs[index],
                                                      style: pStyle,
                                                    )
                                                  : Text(
                                                      _paragraphs[index],
                                                      style: pStyle,
                                                    ),
                                            );
                                          },
                                        ),
                                      ),
                          ),
                          // Floating AI Hub button in bottom-right corner
                          Positioned(
                            right: 20,
                            bottom: bottomInset + 20,
                            child: AiHubIconButton(
                              size: 54,
                              iconSize: 21,
                              elevated: true,
                              isOpen: _showAiPopup,
                              onSurface: onSurface,
                              accent: accent,
                              surfaceColor: popupSurface,
                              tooltip: 'AI, Options & Fast Read',
                              onTap: _toggleAiPopup,
                            ),
                          ),
                        ],
                      ),
          ),
          if (_showAiPopup && !_isLoading && _errorMessage == null)
            AnchoredAiPopupOverlay(
              onDismiss: () {
                AppHaptics.tap();
                setState(() => _showAiPopup = false);
              },
              scaleAlignment: Alignment.bottomRight,
              bottom: bottomInset + 84,
              right: 16,
              isDark: isDark,
              surfaceColor: popupSurface,
              onSurface: onSurface,
              maxHeightFactor: 0.68,
              child: _DocumentPopupContent(
                documentTitle: _title,
                documentContent: _content,
                isPdf: _isPdf,
                isEpub: _isEpub,
                hasMultiSections: _hasMultiSections,
                currentSectionLabel: _hasMultiSections
                    ? '${_selectedSectionIndex + 1}/${_sections.length} • ${_sections[_selectedSectionIndex].title}'
                    : null,
                wordCount: _wordCount,
                estimatedMinutes: _estimatedMinutes,
                fontSize: _readerFontSize,
                isSavedAsTxt: _isSavedAsTxt,
                onSurface: onSurface,
                accent: accent,
                onFontSizeChanged: (newSize) {
                  setState(() => _readerFontSize = newSize);
                },
                onOpenSections: () {
                  setState(() => _showAiPopup = false);
                  _showSectionSheet();
                },
                onSaveAsTxt: () => _saveAsTxtFile(showPrompt: false),
                onCopyText: _copyAllText,
                onStartFastRead: () {
                  setState(() => _showAiPopup = false);
                  _startFastReading();
                },
                onOpenInReader: (title, content) {
                  setState(() => _showAiPopup = false);
                  _startFastReading(
                    overrideTitle: title,
                    overrideContent: content,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _DocumentPopupContent extends ConsumerStatefulWidget {
  final String documentTitle;
  final String documentContent;
  final bool isPdf;
  final bool isEpub;
  final bool hasMultiSections;
  final String? currentSectionLabel;
  final int wordCount;
  final int estimatedMinutes;
  final double fontSize;
  final bool isSavedAsTxt;
  final Color onSurface;
  final Color accent;
  final ValueChanged<double> onFontSizeChanged;
  final VoidCallback onOpenSections;
  final VoidCallback onSaveAsTxt;
  final VoidCallback onCopyText;
  final VoidCallback onStartFastRead;
  final Function(String title, String content) onOpenInReader;

  const _DocumentPopupContent({
    required this.documentTitle,
    required this.documentContent,
    required this.isPdf,
    required this.isEpub,
    required this.hasMultiSections,
    required this.currentSectionLabel,
    required this.wordCount,
    required this.estimatedMinutes,
    required this.fontSize,
    required this.isSavedAsTxt,
    required this.onSurface,
    required this.accent,
    required this.onFontSizeChanged,
    required this.onOpenSections,
    required this.onSaveAsTxt,
    required this.onCopyText,
    required this.onStartFastRead,
    required this.onOpenInReader,
  });

  @override
  ConsumerState<_DocumentPopupContent> createState() =>
      _DocumentPopupContentState();
}

class _DocumentPopupContentState extends ConsumerState<_DocumentPopupContent> {
  bool _isProcessing = false;
  String _activeActionName = '';
  String _aiResult = '';
  String? _errorMessage;
  late double _currentFontSize;
  late bool _saved;

  @override
  void initState() {
    super.initState();
    _currentFontSize = widget.fontSize;
    _saved = widget.isSavedAsTxt;
  }

  Future<void> _executeAiAction(
    String actionLabel,
    Future<String> Function(AIProvider provider) action,
  ) async {
    if (widget.documentContent.trim().isEmpty) {
      setState(() {
        _errorMessage = widget.isPdf
            ? 'This PDF has no selectable text for AI transformation.'
            : 'No document text found to process.';
      });
      return;
    }

    final aiService = ref.read(aiServiceProvider);
    var provider = await aiService.getProvider();

    if (provider == null) {
      if (!mounted) return;
      final saved =
          await showAiKeyRequiredDialog(context, accent: widget.accent);
      if (!saved || !mounted) return;
      provider = await aiService.getProvider();
      if (provider == null) return;
    }

    setState(() {
      _isProcessing = true;
      _activeActionName = actionLabel;
      _errorMessage = null;
    });

    try {
      final result = await action(provider);
      if (!mounted) return;
      setState(() {
        _aiResult = result;
        _isProcessing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            AiErrorMapper.friendly(e, providerName: provider!.meta.name);
        _isProcessing = false;
      });
    }
  }

  void _copyResult() {
    if (_aiResult.isEmpty) return;
    Clipboard.setData(ClipboardData(text: _aiResult));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Copied AI result to clipboard!'),
        backgroundColor: Color(0xFF34C759),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _saveResultTxt() async {
    if (_aiResult.isEmpty) return;
    try {
      final title = '${widget.documentTitle} ($_activeActionName)';
      await DocumentStorageService.saveAsTxt(title, _aiResult);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Saved AI result as .txt into app storage!'),
            backgroundColor: Color(0xFF34C759),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Save error: $e'),
            backgroundColor: const Color(0xFFFF3B3B),
          ),
        );
      }
    }
  }

  Future<void> _showLanguageSelector() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = await showLanguagePickerSheet(
      context,
      surfaceColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
      onSurface: widget.onSurface,
      accent: widget.accent,
      title: 'Translate Document To',
    );
    if (lang != null && mounted) {
      _executeAiAction(
        'Translate to $lang',
        (p) => p.translate(widget.documentContent, lang),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final onSurface = widget.onSurface;
    final accent = widget.accent;
    final onAccent =
        accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    final muted = onSurface.withValues(alpha: 0.45);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Primary CTA: Start Fast Reading (merged from old bottom pill)
          GestureDetector(
            onTap: widget.onStartFastRead,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.30),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: onAccent.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(LucideIcons.zap, color: onAccent, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Start Fast Reading',
                          style: TextStyle(
                            color: onAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '${settings.defaultWpm} WPM • ${settings.defaultChunkSize == 3 ? 'Smart' : '1 Word'}',
                          style: TextStyle(
                            color: onAccent.withValues(alpha: 0.82),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward_rounded, color: onAccent, size: 18),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),
          AiPopupSectionTitle('AI ACTIONS', color: muted),
          const SizedBox(height: 10),
          SizedBox(
            height: 70,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                AiPopupActionCircle(
                  icon: LucideIcons.fileText,
                  label: 'Summarize',
                  isSelected: _activeActionName == 'Summary',
                  onSurface: onSurface,
                  accent: accent,
                  onTap: () => _executeAiAction(
                    'Summary',
                    (p) => p.summarize(widget.documentContent),
                  ),
                ),
                AiPopupActionCircle(
                  icon: LucideIcons.wand2,
                  label: 'Simplify',
                  isSelected: _activeActionName == 'Simplified',
                  onSurface: onSurface,
                  accent: accent,
                  onTap: () => _executeAiAction(
                    'Simplified',
                    (p) => p.simplify(widget.documentContent),
                  ),
                ),
                AiPopupActionCircle(
                  icon: LucideIcons.languages,
                  label: 'Translate',
                  isSelected: _activeActionName.startsWith('Translate'),
                  onSurface: onSurface,
                  accent: accent,
                  onTap: _showLanguageSelector,
                ),
                AiPopupActionCircle(
                  icon: LucideIcons.listChecks,
                  label: 'Insights',
                  isSelected: _activeActionName == 'Key Insights',
                  onSurface: onSurface,
                  accent: accent,
                  onTap: () => _executeAiAction(
                    'Key Insights',
                    (p) => p.transformCustom(
                      widget.documentContent,
                      'Extract the most important insights, crucial facts, and bullet action items from this document in clean markdown.',
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_isProcessing) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: onSurface.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: accent, strokeWidth: 3),
                  const SizedBox(height: 10),
                  Text(
                    'Running $_activeActionName...',
                    style: TextStyle(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline_rounded, color: accent, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(color: accent, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_aiResult.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: onSurface.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accent.withValues(alpha: 0.22)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        _activeActionName.toUpperCase(),
                        style: TextStyle(
                          color: accent,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => setState(() {
                          _aiResult = '';
                          _activeActionName = '';
                        }),
                        child: Icon(Icons.close_rounded,
                            size: 16, color: muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 150),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        _aiResult,
                        style: TextStyle(
                          color: onSurface,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Copy',
                        onPressed: _copyResult,
                        icon: Icon(LucideIcons.copy, size: 16, color: onSurface),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Save .txt',
                        onPressed: _saveResultTxt,
                        icon: Icon(LucideIcons.save, size: 16, color: onSurface),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: onAccent,
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(LucideIcons.zap, size: 14),
                          label: const Text(
                            'Read in RSVP',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onPressed: () => widget.onOpenInReader(
                            '${widget.documentTitle} ($_activeActionName)',
                            _aiResult,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          if (!widget.isPdf) ...[
            const SizedBox(height: 16),
            AiPopupSectionTitle(
              'FONT SIZE (${_currentFontSize.toInt()}PX)',
              color: muted,
            ),
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.remove_circle_outline_rounded,
                    color: onSurface.withValues(alpha: 0.35),
                    size: 20,
                  ),
                  onPressed: () {
                    final n = (_currentFontSize - 2).clamp(12.0, 32.0);
                    setState(() => _currentFontSize = n);
                    widget.onFontSizeChanged(n);
                  },
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderThemeData(
                      trackHeight: 8,
                      activeTrackColor: onSurface,
                      inactiveTrackColor: onSurface.withValues(alpha: 0.08),
                      thumbColor: accent,
                      overlayColor: accent.withValues(alpha: 0.14),
                      thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 7, elevation: 3),
                    ),
                    child: Slider(
                      value: _currentFontSize.clamp(12.0, 32.0),
                      min: 12,
                      max: 32,
                      divisions: 10,
                      onChanged: (v) {
                        setState(() => _currentFontSize = v);
                        widget.onFontSizeChanged(v);
                      },
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.add_circle_outline_rounded,
                    color: onSurface.withValues(alpha: 0.35),
                    size: 20,
                  ),
                  onPressed: () {
                    final n = (_currentFontSize + 2).clamp(12.0, 32.0);
                    setState(() => _currentFontSize = n);
                    widget.onFontSizeChanged(n);
                  },
                ),
              ],
            ),
          ],

          const SizedBox(height: 12),
          AiPopupSectionTitle('DOCUMENT TOOLS', color: muted),
          const SizedBox(height: 6),
          if (widget.hasMultiSections)
            AiPopupOptionRow(
              icon: LucideIcons.list,
              title: widget.isEpub ? 'Chapters' : 'Sections',
              subtitle: widget.currentSectionLabel,
              onSurface: onSurface,
              accent: accent,
              onTap: widget.onOpenSections,
            ),
          AiPopupOptionRow(
            icon: _saved ? Icons.bookmark_added_rounded : Icons.save_alt_rounded,
            title: _saved ? 'Saved to library' : 'Save as .txt',
            subtitle: '${widget.wordCount} words • ${widget.estimatedMinutes} min read',
            onSurface: onSurface,
            accent: accent,
            onTap: () {
              widget.onSaveAsTxt();
              setState(() => _saved = true);
            },
          ),
          AiPopupOptionRow(
            icon: LucideIcons.copy,
            title: 'Copy document text',
            onSurface: onSurface,
            accent: accent,
            onTap: widget.onCopyText,
          ),
        ],
      ),
    );
  }
}
