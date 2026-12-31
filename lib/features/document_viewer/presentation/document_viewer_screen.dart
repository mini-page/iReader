import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:archive/archive.dart';
import 'package:docx_to_text/docx_to_text.dart';
import 'package:html/parser.dart' as html_parser;

import 'package:red_reader/core/services/ai_service.dart';
import 'package:red_reader/core/services/document_storage_service.dart';
import 'package:red_reader/core/services/epub_parser_service.dart';
import 'package:red_reader/core/services/epub_progress_service.dart';
import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/reader/domain/reader_engine.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/features/home/data/sessions_provider.dart';
import 'package:red_reader/shared/widgets/bionic_text.dart';

/// Decodes UTF-16 LE/BE, UTF-8 (stripping BOM), or Latin-1 safely.
String _decodeTextBytes(Uint8List bytes) {
  if (bytes.length >= 2) {
    if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
      final units = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        units.add(bytes[i] | (bytes[i + 1] << 8));
      }
      return String.fromCharCodes(units);
    }
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
      final units = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        units.add((bytes[i] << 8) | bytes[i + 1]);
      }
      return String.fromCharCodes(units);
    }
  }
  try {
    final text = utf8.decode(bytes);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  } on FormatException {
    return latin1.decode(bytes, allowInvalid: true);
  }
}

/// Pure-Dart fallback extractor for `.docx` files when `docx_to_text` throws
/// on strict or unusual Office XML structures.
String _extractDocxFallback(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final docXmlFile = archive.files.firstWhere(
    (f) => f.isFile && f.name.replaceAll('\\', '/').toLowerCase() == 'word/document.xml',
    orElse: () => ArchiveFile('', 0, Uint8List(0)),
  );
  if (docXmlFile.size == 0) return '';
  final raw = docXmlFile.content;
  final xmlBytes = raw is Uint8List
      ? raw
      : (raw is List<int> ? Uint8List.fromList(raw) : Uint8List(0));
  final xml = _decodeTextBytes(xmlBytes);

  final paragraphs = xml.split(RegExp(r'</w:p\s*>', caseSensitive: false));
  final buffer = StringBuffer();
  final textTag = RegExp(r'<w:t(?:\s[^>]*)?>([\s\S]*?)</w:t>', caseSensitive: false);
  for (final p in paragraphs) {
    final runs = textTag.allMatches(p).map((m) => m.group(1) ?? '').join();
    final decoded = html_parser.parseFragment(runs).text?.trim() ?? '';
    if (decoded.isNotEmpty) {
      buffer.writeln(decoded);
      buffer.writeln();
    }
  }
  return buffer.toString();
}

/// Lightweight RTF-to-plain-text stripper for `.rtf` documents.
String _stripRtf(String rtf) {
  var text = rtf;
  text = text.replaceAll(
    RegExp(r'\{\\(?:fonttbl|colortbl|stylesheet|info|pict|\*)[^{}]*(?:\{[^{}]*\}[^{}]*)*\}'),
    '',
  );
  text = text.replaceAll(RegExp(r'\\par[d]?\b'), '\n\n');
  text = text.replaceAll(RegExp(r'\\line\b'), '\n');
  text = text.replaceAll(RegExp(r'\\tab\b'), ' ');
  text = text.replaceAllMapped(
    RegExp(r"\\'([0-9a-fA-F]{2})"),
    (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
  );
  text = text.replaceAll(RegExp(r'\\[a-zA-Z]+-?\d* ?'), '');
  text = text.replaceAll('{', '').replaceAll('}', '');
  return text;
}

/// Top-level isolate worker for all non-PDF, non-EPUB files so Dart never
/// captures widget `State` or `WidgetsFlutterBinding` in the isolate closure.
String _decodeAndSanitizeDocument(Uint8List bytes, String ext) {
  String extractedText = '';
  switch (ext) {
    case 'docx':
      try {
        extractedText = docxToText(bytes);
      } catch (_) {
        extractedText = _extractDocxFallback(bytes);
      }
      if (extractedText.trim().isEmpty) {
        extractedText = _extractDocxFallback(bytes);
      }
      break;
    case 'html':
    case 'htm':
      final rawHtml = _decodeTextBytes(bytes);
      final doc = html_parser.parse(rawHtml);
      for (final tag in ['script', 'style', 'nav', 'head', 'svg', 'noscript']) {
        doc.querySelectorAll(tag).forEach((el) => el.remove());
      }
      extractedText = doc.body?.text ?? rawHtml;
      break;
    case 'rtf':
      extractedText = _stripRtf(_decodeTextBytes(bytes));
      break;
    case 'json':
      final rawJson = _decodeTextBytes(bytes);
      try {
        final decoded = jsonDecode(rawJson);
        extractedText = const JsonEncoder.withIndent('  ').convert(decoded);
      } catch (_) {
        extractedText = rawJson;
      }
      break;
    default:
      extractedText = _decodeTextBytes(bytes);
  }
  return sanitizeText(extractedText);
}

/// Top-level isolate worker for PDF text extraction.
String _extractPdfTextIsolate(Uint8List bytes) {
  final PdfDocument document = PdfDocument(inputBytes: bytes);
  try {
    return sanitizeText(PdfTextExtractor(document).extractText());
  } finally {
    document.dispose();
  }
}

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
  List<String> _paragraphs = const [];
  List<EpubChapter> _chapters = const [];
  int _selectedChapterIndex = 0;
  String? _errorMessage;
  double _readerFontSize = 16.0;
  String? _pdfExtractNote;
  bool _isSavedAsTxt = false;
  late final PdfViewerController _pdfViewerController;
  final ScrollController _textScrollController = ScrollController();
  DateTime? _lastProgressSaveAt;

  void _setContent(String text) {
    _content = text;
    _paragraphs = text
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
  }

  void _onTextScroll() {
    if (!_isEpub || !_textScrollController.hasClients) return;
    final now = DateTime.now();
    if (_lastProgressSaveAt != null &&
        now.difference(_lastProgressSaveAt!) < const Duration(milliseconds: 800)) {
      return;
    }
    _lastProgressSaveAt = now;
    EpubProgressService.save(
      widget.filePath,
      chapterIndex: _selectedChapterIndex,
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
    if (_isEpub && _textScrollController.hasClients) {
      EpubProgressService.save(
        widget.filePath,
        chapterIndex: _selectedChapterIndex,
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
    _isPdf = ext == 'pdf';
    _isEpub = ext == 'epub';

    if (widget.initialContent != null && widget.initialContent!.isNotEmpty) {
      if (!mounted) return;
      setState(() {
        _setContent(widget.initialContent!);
        _isLoading = false;
      });
      return;
    }

    if (ext == 'doc') {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Legacy binary .doc files are not supported. Please save or convert the file to .docx or .pdf to read in iReader.';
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
        // Render PDF immediately; extract selectable text lazily in background
        // so large PDFs never block initial page rendering.
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isExtractingPdfText = true;
        });
        _extractPdfTextInBackground(file);
        return;
      }

      if (_isEpub) {
        final book = await EpubParserService.parseFile(widget.filePath);
        if (!mounted) return;
        if (book.chapters.isEmpty) {
          setState(() {
            _errorMessage = 'No readable chapters found inside this EPUB file.';
            _isLoading = false;
          });
          return;
        }
        final saved = await EpubProgressService.load(widget.filePath);
        final startChapter = saved != null
            ? saved.chapterIndex.clamp(0, book.chapters.length - 1)
            : 0;
        final startOffset = saved?.scrollOffset ?? 0.0;

        setState(() {
          _title = book.title;
          _author = book.author;
          _chapters = book.chapters;
          _selectedChapterIndex = startChapter;
          _setContent(book.chapters[startChapter].text);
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
        return;
      }

      final bytes = await file.readAsBytes();
      final sanitized = await Isolate.run(
        () => _decodeAndSanitizeDocument(bytes, ext),
      );

      if (!mounted) return;
      setState(() {
        _setContent(sanitized);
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

  Future<void> _extractPdfTextInBackground(File file) async {
    String extractedText = '';
    String? pdfNote;
    try {
      final bytes = await file.readAsBytes();
      extractedText = await Isolate.run(() => _extractPdfTextIsolate(bytes));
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
      _pdfExtractNote = pdfNote;
      _isExtractingPdfText = false;
    });
  }

  void _showChapterSheet() {
    if (_chapters.isEmpty) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final sheetColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;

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
                    'Chapters (${_chapters.length})',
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
                itemCount: _chapters.length,
                itemBuilder: (ctx, i) {
                  final ch = _chapters[i];
                  final selected = i == _selectedChapterIndex;
                  return ListTile(
                    title: Text(
                      ch.title,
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
                        _selectedChapterIndex = i;
                        _setContent(ch.text);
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

    // For multi-chapter EPUBs, let user pick Current Chapter vs Full Book.
    if (overrideContent == null && _isEpub && _chapters.length > 1) {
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
                  title: Text('Current Chapter (${_selectedChapterIndex + 1}/${_chapters.length})'),
                  subtitle: Text(_chapters[_selectedChapterIndex].title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(ctx, 'chapter'),
                ),
                ListTile(
                  leading: const Icon(LucideIcons.bookOpen, color: Color(0xFFFF3B3B)),
                  title: const Text('Full Book'),
                  subtitle: Text('${_chapters.length} chapters combined'),
                  onTap: () => Navigator.pop(ctx, 'book'),
                ),
              ],
            ),
          ),
        ),
      );
      if (choice == null) return;
      if (choice == 'book') {
        textToRead = EpubBook(title: _title, chapters: _chapters).fullText;
        titleToRead = _title;
      } else {
        titleToRead = '$_title — ${_chapters[_selectedChapterIndex].title}';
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

  void _showDocumentOptionsModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _DocumentOptionsModal(
        documentTitle: _title,
        documentContent: _content,
        isPdf: _isPdf,
        wordCount: _wordCount,
        estimatedMinutes: _estimatedMinutes,
        fontSize: _readerFontSize,
        isSavedAsTxt: _isSavedAsTxt,
        onFontSizeChanged: (newSize) {
          setState(() => _readerFontSize = newSize);
        },
        onSaveAsTxt: () => _saveAsTxtFile(showPrompt: false),
        onCopyText: _copyAllText,
        onOpenInReader: (title, content) {
          Navigator.pop(ctx);
          _startFastReading(overrideTitle: title, overrideContent: content);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final ext = widget.filePath.split('.').last.toUpperCase();

    return Scaffold(
      backgroundColor: isDark
          ? (settings.showOledBlack ? Colors.black : const Color(0xFF121212))
          : const Color(0xFFF6F6F6),
      appBar: AppBar(
        backgroundColor: isDark
            ? (settings.showOledBlack ? Colors.black : const Color(0xFF1C1C1E))
            : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.chevron_left_rounded, color: onSurface, size: 30),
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
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF3B3B).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    ext,
                    style: const TextStyle(
                      color: Color(0xFFFF3B3B),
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
                            ? 'Visual PDF • indexing text...'
                            : (_wordCount > 0
                                ? '$_wordCount words • PDF Viewer'
                                : 'Visual PDF Viewer'))
                        : (_isEpub && _chapters.isNotEmpty
                            ? 'Ch ${_selectedChapterIndex + 1}/${_chapters.length}${_author != null ? ' • $_author' : ' • $_wordCount words'}'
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
        actions: [
          if (_isEpub && _chapters.length > 1)
            IconButton(
              tooltip: 'Chapters',
              icon: Icon(LucideIcons.list, color: onSurface, size: 20),
              onPressed: _showChapterSheet,
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFFF3B3B).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                tooltip: 'AI Actions & Settings',
                icon: const Icon(LucideIcons.sparkles, color: Color(0xFFFF3B3B), size: 20),
                onPressed: _showDocumentOptionsModal,
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Color(0xFFFF3B3B)),
                  SizedBox(height: 16),
                  Text('Loading document in-app...'),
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
                        const Icon(Icons.error_outline_rounded, color: Color(0xFFFF3B3B), size: 48),
                        const SizedBox(height: 16),
                        Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: onSurface)),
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
                                  _errorMessage = 'PDF render error: ${details.description}';
                                });
                              },
                            )
                          : _paragraphs.isEmpty
                              ? Center(
                                  child: Text(
                                    '(No text content)',
                                    style: TextStyle(
                                      color: onSurface.withValues(alpha: 0.5),
                                      fontSize: _readerFontSize,
                                    ),
                                  ),
                                )
                              : SelectionArea(
                                  child: ListView.builder(
                                    controller: _textScrollController,
                                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 128),
                                    itemCount: _paragraphs.length,
                                    itemBuilder: (context, index) {
                                      final pStyle = TextStyle(
                                        color: onSurface,
                                        fontSize: _readerFontSize,
                                        height: 1.7,
                                        fontFamily: settings.fontFamily,
                                      );
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 16),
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

                    // Floating Bottom Action Pill
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 24,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: isDark ? 0.6 : 0.12),
                              blurRadius: 30,
                              offset: const Offset(0, 10),
                            ),
                          ],
                          border: Border.all(color: onSurface.withValues(alpha: 0.08)),
                        ),
                        child: Row(
                          children: [
                            // Button 1: Sparkle Options & AI
                            Expanded(
                              flex: 4,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  side: const BorderSide(color: Color(0xFFFF3B3B), width: 1.5),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                ),
                                icon: const Icon(LucideIcons.sparkles, color: Color(0xFFFF3B3B), size: 18),
                                label: const Text(
                                  'AI & Options',
                                  style: TextStyle(
                                    color: Color(0xFFFF3B3B),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                onPressed: _showDocumentOptionsModal,
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Button 2: Start Fast Reading (RSVP)
                            Expanded(
                              flex: 5,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFFF3B3B),
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                ),
                                icon: const Icon(LucideIcons.zap, color: Colors.white, size: 18),
                                label: const Text(
                                  'Start Fast Reading',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                onPressed: () => _startFastReading(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _DocumentOptionsModal extends ConsumerStatefulWidget {
  final String documentTitle;
  final String documentContent;
  final bool isPdf;
  final int wordCount;
  final int estimatedMinutes;
  final double fontSize;
  final bool isSavedAsTxt;
  final ValueChanged<double> onFontSizeChanged;
  final VoidCallback onSaveAsTxt;
  final VoidCallback onCopyText;
  final Function(String title, String content) onOpenInReader;

  const _DocumentOptionsModal({
    required this.documentTitle,
    required this.documentContent,
    required this.isPdf,
    required this.wordCount,
    required this.estimatedMinutes,
    required this.fontSize,
    required this.isSavedAsTxt,
    required this.onFontSizeChanged,
    required this.onSaveAsTxt,
    required this.onCopyText,
    required this.onOpenInReader,
  });

  @override
  ConsumerState<_DocumentOptionsModal> createState() => _DocumentOptionsModalState();
}

class _DocumentOptionsModalState extends ConsumerState<_DocumentOptionsModal> {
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

  Future<void> _executeAiAction(String actionLabel, Future<String> Function(AIProvider provider) action) async {
    if (widget.documentContent.trim().isEmpty) {
      setState(() {
        _errorMessage = widget.isPdf
            ? 'This PDF has no selectable text for AI transformation.'
            : 'No document text found to process.';
      });
      return;
    }

    final aiService = ref.read(aiServiceProvider);
    final provider = await aiService.getProvider();

    if (provider == null) {
      setState(() {
        _errorMessage = 'Gemini API key is required. Please set your API key in Settings.';
      });
      return;
    }

    setState(() {
      _isProcessing = true;
      _activeActionName = actionLabel;
      _errorMessage = null;
    });

    try {
      final result = await action(provider);
      setState(() {
        _aiResult = result;
        _isProcessing = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'AI error: $e';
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
          SnackBar(content: Text('Save error: $e'), backgroundColor: const Color(0xFFFF3B3B)),
        );
      }
    }
  }

  void _showLanguageSelector() {
    final languages = [
      'English',
      'Hindi',
      'Spanish',
      'French',
      'German',
      'Japanese',
      'Chinese',
      'Arabic',
      'Russian',
      'Portuguese'
    ];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Translate Document To'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: languages.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (ctx, i) => ListTile(
              title: Text(languages[i]),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
              onTap: () {
                Navigator.pop(ctx);
                _executeAiAction('Translate to ${languages[i]}', (p) => p.translate(widget.documentContent, languages[i]));
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final settings = ref.watch(settingsProvider);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 40, offset: const Offset(0, -10)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: onSurface.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF3B3B).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(LucideIcons.sparkles, color: Color(0xFFFF3B3B), size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Document & AI Studio',
                        style: GoogleFonts.lexend(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      Text(
                        widget.documentTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: onSurface.withValues(alpha: 0.5),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Scrollable Content
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Fast Reading Hero Action Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFFFF3B3B),
                          const Color(0xFFFF3B3B).withValues(alpha: 0.85),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF3B3B).withValues(alpha: 0.3),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: InkWell(
                      onTap: () {
                        widget.onOpenInReader(widget.documentTitle, widget.documentContent);
                      },
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(LucideIcons.zap, color: Colors.white, size: 22),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Start Fast Reading (RSVP)',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${settings.defaultWpm} WPM • ${settings.defaultChunkSize == 3 ? "3 words" : "1 word"} chunk • Anchor ORP',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Section 1: Document Settings & Tools
                  Text(
                    'DOCUMENT SETTINGS & TOOLS',
                    style: TextStyle(
                      color: onSurface.withValues(alpha: 0.45),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 10),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: onSurface.withValues(alpha: 0.06)),
                    ),
                    child: Column(
                      children: [
                        // Font size control row (for text documents)
                        if (!widget.isPdf) ...[
                          Row(
                            children: [
                              Icon(Icons.format_size_rounded, size: 18, color: onSurface.withValues(alpha: 0.6)),
                              const SizedBox(width: 10),
                              Text(
                                'Reading Font Size',
                                style: TextStyle(color: onSurface, fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                              const Spacer(),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                                onPressed: () {
                                  final n = (_currentFontSize - 2).clamp(12.0, 32.0);
                                  setState(() => _currentFontSize = n);
                                  widget.onFontSizeChanged(n);
                                },
                              ),
                              Text(
                                '${_currentFontSize.toInt()} px',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                                onPressed: () {
                                  final n = (_currentFontSize + 2).clamp(12.0, 32.0);
                                  setState(() => _currentFontSize = n);
                                  widget.onFontSizeChanged(n);
                                },
                              ),
                            ],
                          ),
                          const Divider(height: 16),
                        ],

                        // Quick tool buttons
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: Icon(_saved ? Icons.bookmark_added_rounded : Icons.save_alt_rounded, size: 16),
                                label: Text(_saved ? 'Saved' : 'Save .txt', style: const TextStyle(fontSize: 12)),
                                onPressed: () {
                                  widget.onSaveAsTxt();
                                  setState(() => _saved = true);
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(LucideIcons.copy, size: 16),
                                label: const Text('Copy Text', style: TextStyle(fontSize: 12)),
                                onPressed: widget.onCopyText,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  // Section 2: AI Capabilities
                  Text(
                    'AI TRANSFORMATIONS (GEMINI)',
                    style: TextStyle(
                      color: onSurface.withValues(alpha: 0.45),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 4 AI Action Cards Grid
                  Row(
                    children: [
                      _buildAiCard(
                        icon: LucideIcons.fileText,
                        title: 'Summarize',
                        subtitle: 'Key takeaways',
                        onTap: () => _executeAiAction('Summary', (p) => p.summarize(widget.documentContent)),
                        isSelected: _activeActionName == 'Summary',
                        onSurface: onSurface,
                      ),
                      const SizedBox(width: 10),
                      _buildAiCard(
                        icon: LucideIcons.wand2,
                        title: 'Simplify',
                        subtitle: 'Plain English',
                        onTap: () => _executeAiAction('Simplified', (p) => p.simplify(widget.documentContent)),
                        isSelected: _activeActionName == 'Simplified',
                        onSurface: onSurface,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _buildAiCard(
                        icon: LucideIcons.languages,
                        title: 'Translate',
                        subtitle: 'Multi-language',
                        onTap: _showLanguageSelector,
                        isSelected: _activeActionName.startsWith('Translate'),
                        onSurface: onSurface,
                      ),
                      const SizedBox(width: 10),
                      _buildAiCard(
                        icon: LucideIcons.checkSquare,
                        title: 'Key Insights',
                        subtitle: 'Bullet points',
                        onTap: () => _executeAiAction(
                          'Key Insights',
                          (p) => p.transformCustom(
                            widget.documentContent,
                            'Extract the most important insights, crucial facts, and bullet action items from this document in clean markdown.',
                          ),
                        ),
                        isSelected: _activeActionName == 'Key Insights',
                        onSurface: onSurface,
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // AI Result Container / Loading / Error
                  if (_isProcessing)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(color: Color(0xFFFF3B3B)),
                          const SizedBox(height: 16),
                          Text(
                            'Running $_activeActionName with Gemini AI...',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Processing document content',
                            style: TextStyle(color: onSurface.withValues(alpha: 0.4), fontSize: 12),
                          ),
                        ],
                      ),
                    )
                  else if (_errorMessage != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF3B3B).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFFF3B3B).withValues(alpha: 0.2)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, color: Color(0xFFFF3B3B)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: Color(0xFFFF3B3B), fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (_aiResult.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFFF3B3B).withValues(alpha: 0.2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF3B3B).withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _activeActionName.toUpperCase(),
                                  style: const TextStyle(
                                    color: Color(0xFFFF3B3B),
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${_aiResult.split(RegExp(r'\s+')).length} words',
                                style: TextStyle(color: onSurface.withValues(alpha: 0.4), fontSize: 11),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SelectableText(
                            _aiResult,
                            style: TextStyle(
                              color: onSurface,
                              fontSize: 14,
                              height: 1.6,
                            ),
                          ),
                          const Divider(height: 20),
                          Row(
                            children: [
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(LucideIcons.copy, size: 14),
                                label: const Text('Copy', style: TextStyle(fontSize: 12)),
                                onPressed: _copyResult,
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(LucideIcons.save, size: 14),
                                label: const Text('Save .txt', style: TextStyle(fontSize: 12)),
                                onPressed: _saveResultTxt,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFFFF3B3B),
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  icon: const Icon(LucideIcons.zap, size: 14),
                                  label: const Text(
                                    'Read in RSVP',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                  onPressed: () {
                                    widget.onOpenInReader(
                                      '${widget.documentTitle} ($_activeActionName)',
                                      _aiResult,
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required bool isSelected,
    required Color onSurface,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFFF3B3B).withValues(alpha: 0.15)
                : onSurface.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? const Color(0xFFFF3B3B) : onSurface.withValues(alpha: 0.06),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: isSelected ? const Color(0xFFFF3B3B) : onSurface.withValues(alpha: 0.7),
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: isSelected ? const Color(0xFFFF3B3B) : onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: onSurface.withValues(alpha: 0.4),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
