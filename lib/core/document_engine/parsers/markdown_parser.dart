import 'dart:typed_data';

import '../document_models.dart';
import '../text_decoding.dart';

final RegExp _fenceRegex = RegExp(r'^\s*(?:`{3,}|~{3,})');
final RegExp _atxHeadingRegex = RegExp(r'^\s{0,3}(#{1,6})\s+(.*?)(?:\s+#+\s*)?$');
final RegExp _setextUnderlineRegex = RegExp(r'^\s{0,3}(?:=+|-+)\s*$');
final RegExp _hrRegex = RegExp(r'^\s{0,3}(?:[-*_]\s*){3,}$');
final RegExp _blockquoteRegex = RegExp(r'^\s{0,3}(?:>\s?)+');
final RegExp _listMarkerRegex =
    RegExp(r'^\s*(?:[-*+]|\d{1,4}[\.\)])\s+(?:\[[ xX]\]\s+)?');
final RegExp _tableSepRegex = RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(?:\|\s*:?-{2,}:?\s*)*\|?\s*$');
final RegExp _refDefRegex = RegExp(r'^\s{0,3}\[[^\]]+\]:\s+\S+');

final RegExp _imageRegex = RegExp(r'!\[[^\]]*\]\([^)]*\)');
final RegExp _refImageRegex = RegExp(r'!\[[^\]]*\]\[[^\]]*\]');
final RegExp _inlineLinkRegex = RegExp(r'\[([^\]]+)\]\([^)]*\)');
final RegExp _refLinkRegex = RegExp(r'\[([^\]]+)\]\[[^\]]*\]');
final RegExp _inlineCodeRegex = RegExp(r'`([^`]+)`');
final RegExp _boldStarRegex = RegExp(r'\*\*([^*]+)\*\*');
final RegExp _boldUnderRegex = RegExp(r'__([^_]+)__');
final RegExp _strikeRegex = RegExp(r'~~([^~]+)~~');
final RegExp _italicStarRegex = RegExp(r'\*([^*\n]+)\*');
final RegExp _italicUnderRegex = RegExp(r'(?<![A-Za-z0-9])_([^_\n]+)_(?![A-Za-z0-9])');
final RegExp _frontmatterFieldRegex = RegExp(r'^(title|author)\s*:\s*(.+)$', caseSensitive: false);

RawParseOutput parseMarkdownBytes(Uint8List bytes, String fallbackTitle) {
  final raw = decodeBytesSmart(bytes);
  return parseMarkdownString(raw, fallbackTitle);
}

RawParseOutput parseMarkdownString(String raw, String fallbackTitle) {
  var content = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  var title = fallbackTitle;
  String? author;

  // Strip YAML frontmatter when present at start of file.
  if (content.startsWith('---\n')) {
    final endIdx = content.indexOf('\n---', 4);
    if (endIdx > 0) {
      final fm = content.substring(4, endIdx);
      for (final line in fm.split('\n')) {
        final match = _frontmatterFieldRegex.firstMatch(line.trim());
        if (match == null) continue;
        final key = match.group(1)!.toLowerCase();
        var value = match.group(2)!.trim();
        if ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'"))) {
          if (value.length >= 2) {
            value = value.substring(1, value.length - 1).trim();
          }
        }
        if (key == 'title' && value.isNotEmpty) {
          title = value;
        } else if (key == 'author' && value.isNotEmpty) {
          author = value;
        }
      }
      final after = content.indexOf('\n', endIdx + 4);
      content = after >= 0 ? content.substring(after + 1) : '';
    }
  }

  final lines = content.split('\n');
  final sections = <DocumentSection>[];
  var currentTitle = title;
  final currentLines = <String>[];
  var inCodeFence = false;

  void flushSection() {
    final text = normalizeParagraphs(currentLines.join('\n'));
    currentLines.clear();
    if (text.isEmpty) return;
    sections.add(DocumentSection(title: currentTitle, text: text));
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];

    if (_fenceRegex.hasMatch(line)) {
      inCodeFence = !inCodeFence;
      currentLines.add('');
      continue;
    }

    if (inCodeFence) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        currentLines.add(trimmed);
      }
      continue;
    }

    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      currentLines.add('');
      continue;
    }

    // Setext heading underline beneath the preceding line.
    if (_setextUnderlineRegex.hasMatch(trimmed) &&
        currentLines.isNotEmpty &&
        currentLines.last.trim().isNotEmpty) {
      final isH1 = trimmed.startsWith('=');
      if (isH1) {
        final headingText = currentLines.removeLast().trim();
        flushSection();
        currentTitle = headingText;
        if (title == fallbackTitle && sections.isEmpty) {
          title = headingText;
        }
      }
      continue;
    }

    if (_hrRegex.hasMatch(trimmed) ||
        _refDefRegex.hasMatch(trimmed) ||
        _tableSepRegex.hasMatch(trimmed)) {
      currentLines.add('');
      continue;
    }

    final headingMatch = _atxHeadingRegex.firstMatch(line);
    if (headingMatch != null) {
      final level = headingMatch.group(1)!.length;
      final headingText = _stripInlineMarkdown(headingMatch.group(2)!.trim());
      if (headingText.isNotEmpty) {
        if (level <= 2) {
          flushSection();
          currentTitle = headingText;
          if (level == 1 && title == fallbackTitle && sections.isEmpty) {
            title = headingText;
          }
        } else {
          currentLines.add('');
          currentLines.add(headingText);
          currentLines.add('');
        }
      }
      continue;
    }

    var processed = line.replaceFirst(_blockquoteRegex, '');
    processed = processed.replaceFirst(_listMarkerRegex, '');

    if (processed.contains('|')) {
      final strippedPipes = _stripTablePipes(processed);
      if (strippedPipes != null) processed = strippedPipes;
    }

    processed = _stripInlineMarkdown(processed).trim();
    if (processed.isEmpty) {
      currentLines.add('');
    } else {
      currentLines.add(processed);
    }
  }

  flushSection();

  final fullText = joinSectionsText(sections);
  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: title,
        author: author,
        format: DocumentFormat.markdown,
        pageOrSectionCount: sections.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: fullText,
      wordCount: countWords(fullText),
      extractNote: fullText.isEmpty
          ? 'No readable text was found in this Markdown file.'
          : null,
    ),
  );
}

String? _stripTablePipes(String line) {
  final trimmed = line.trim();
  if (!trimmed.startsWith('|') && !trimmed.contains(' | ')) return null;
  final cells = trimmed
      .split('|')
      .map((c) => _stripInlineMarkdown(c.trim()))
      .where((c) => c.isNotEmpty)
      .toList(growable: false);
  return cells.isEmpty ? '' : cells.join(' ');
}

String _stripInlineMarkdown(String input) {
  var text = input;
  text = text.replaceAll(_refImageRegex, '');
  text = text.replaceAll(_imageRegex, '');
  text = text.replaceAllMapped(_inlineLinkRegex, (m) => m.group(1)!);
  text = text.replaceAllMapped(_refLinkRegex, (m) => m.group(1)!);
  text = text.replaceAllMapped(_inlineCodeRegex, (m) => m.group(1)!);
  text = text.replaceAllMapped(_boldStarRegex, (m) => m.group(1)!);
  text = text.replaceAllMapped(_boldUnderRegex, (m) => m.group(1)!);
  text = text.replaceAllMapped(_strikeRegex, (m) => m.group(1)!);
  text = text.replaceAllMapped(_italicStarRegex, (m) => m.group(1)!);
  text = text.replaceAllMapped(_italicUnderRegex, (m) => m.group(1)!);
  return text.replaceAll(RegExp(r'\s+'), ' ');
}
