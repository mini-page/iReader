import 'bookmark.dart';

/// Formats a session's bookmarks as clean, portable Markdown.
String formatSessionBookmarksMarkdown(
  String title,
  List<Bookmark> bookmarks, {
  Map<String, String>? fallbackSnippets,
}) {
  final cleanTitle = title.trim().isEmpty ? 'Untitled Session' : title.trim();
  final count = bookmarks.length;
  final buffer = StringBuffer()
    ..writeln('# $cleanTitle')
    ..writeln()
    ..writeln(
        '> Exported from iReader — $count bookmark${count == 1 ? '' : 's'}')
    ..writeln();

  final sorted = List<Bookmark>.from(bookmarks)
    ..sort((a, b) => a.index.compareTo(b.index));

  for (final b in sorted) {
    final storedSnippet = b.contextSnippet?.trim();
    final fallback = fallbackSnippets?[b.id]?.trim();
    final snippet = (storedSnippet != null && storedSnippet.isNotEmpty)
        ? storedSnippet
        : fallback;
    final wordLabel = b.word.trim().isEmpty ? 'Bookmark' : b.word.trim();

    buffer.writeln('- **$wordLabel** _(word #${b.index + 1})_');
    if (snippet != null && snippet.isNotEmpty) {
      buffer.writeln('  > $snippet');
    }
  }

  return '${buffer.toString().trimRight()}\n';
}

/// Formats bookmarks across multiple sessions into a single grouped Markdown doc.
String formatAllBookmarksMarkdown(
  List<Bookmark> bookmarks, {
  Map<String, String>? fallbackSnippets,
}) {
  final total = bookmarks.length;
  final buffer = StringBuffer()
    ..writeln('# All Bookmarks')
    ..writeln()
    ..writeln(
        '> Exported from iReader — $total bookmark${total == 1 ? '' : 's'}')
    ..writeln();

  final grouped = <String, List<Bookmark>>{};
  for (final b in bookmarks) {
    grouped.putIfAbsent(b.sessionId, () => []).add(b);
  }

  for (final entry in grouped.entries) {
    final group = List<Bookmark>.from(entry.value)
      ..sort((a, b) => a.index.compareTo(b.index));
    final title = group.first.sessionTitle.trim().isEmpty
        ? 'Untitled Session'
        : group.first.sessionTitle.trim();
    buffer
      ..writeln('## $title')
      ..writeln();

    for (final b in group) {
      final storedSnippet = b.contextSnippet?.trim();
      final fallback = fallbackSnippets?[b.id]?.trim();
      final snippet = (storedSnippet != null && storedSnippet.isNotEmpty)
          ? storedSnippet
          : fallback;
      final wordLabel = b.word.trim().isEmpty ? 'Bookmark' : b.word.trim();

      buffer.writeln('- **$wordLabel** _(word #${b.index + 1})_');
      if (snippet != null && snippet.isNotEmpty) {
        buffer.writeln('  > $snippet');
      }
    }
    buffer.writeln();
  }

  return '${buffer.toString().trimRight()}\n';
}

/// Builds a safe `.md` filename from a session title.
String sanitizeMarkdownFileName(String title) {
  final base = title
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final safe = base.isEmpty ? 'ireader_bookmarks' : '${base}_bookmarks';
  return safe.length > 60 ? '${safe.substring(0, 60)}.md' : '$safe.md';
}
