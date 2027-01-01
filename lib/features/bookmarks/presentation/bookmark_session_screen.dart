import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:red_reader/core/services/dictionary_provider.dart';
import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/home/data/sessions_provider.dart';
import 'package:red_reader/features/reader/domain/reader_engine.dart';
import 'package:red_reader/features/reader/domain/smart_chunk.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart'
    hide sessionRepositoryProvider;
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/shared/models/session.dart';
import 'package:red_reader/shared/widgets/unified_search_bar.dart';

import '../domain/bookmark.dart';
import '../domain/bookmark_markdown.dart';
import '../presentation/bookmarks_provider.dart';

const MethodChannel _exportChannel = MethodChannel('com.ireader.app/export');

String _normalizeLookupWord(String raw) => raw
    .replaceAll(RegExp(r'^[^a-zA-Z0-9]+|[^a-zA-Z0-9]+$'), '')
    .trim()
    .toLowerCase();

String? _extractSnippetFromSession(Session? session, int tokenIndex) {
  if (session == null || session.content.trim().isEmpty) return null;
  final paragraphs = paragraphize(session.content);
  if (paragraphs.isEmpty) return null;
  for (final p in paragraphs) {
    if (tokenIndex >= p.globalStartIndex &&
        tokenIndex < p.globalStartIndex + p.tokens.length) {
      final offset = tokenIndex - p.globalStartIndex;
      final sentence = extractActiveSentence(p, offset).trim();
      return sentence.isEmpty ? null : sentence;
    }
  }
  return null;
}

enum BookmarkSortType { recent, word, session, position }

String _shortSessionPillLabel(String title) {
  final trimmed = title.trim();
  if (trimmed.isEmpty) return 'Untitled';
  if (trimmed.length <= 10) return trimmed;
  return '${trimmed.substring(0, 10).trimRight()}…';
}

class BookmarkSessionScreen extends ConsumerStatefulWidget {
  final String sessionId;

  const BookmarkSessionScreen({super.key, required this.sessionId});

  @override
  ConsumerState<BookmarkSessionScreen> createState() =>
      _BookmarkSessionScreenState();
}

class _BookmarkSessionScreenState extends ConsumerState<BookmarkSessionScreen> {
  static const String _allFilter = 'all';
  late String _selectedSessionId;
  String _searchQuery = '';
  BookmarkSortType _sortType = BookmarkSortType.recent;
  bool _sortAscending = false;

  @override
  void initState() {
    super.initState();
    _selectedSessionId =
        widget.sessionId.trim().isEmpty ? _allFilter : widget.sessionId;
  }

  Future<String> _buildMarkdown(
    String exportTitle,
    List<Bookmark> bookmarks, {
    required bool isAll,
  }) async {
    final needsFallback = bookmarks.any(
      (b) => b.contextSnippet == null || b.contextSnippet!.trim().isEmpty,
    );
    Map<String, String>? fallbacks;
    if (needsFallback) {
      final sessions = await ref.read(sessionRepositoryProvider).all();
      final byId = <String, Session>{for (final s in sessions) s.id: s};
      fallbacks = <String, String>{};
      for (final b in bookmarks) {
        if (b.contextSnippet == null || b.contextSnippet!.trim().isEmpty) {
          final snippet = _extractSnippetFromSession(byId[b.sessionId], b.index);
          if (snippet != null) fallbacks[b.id] = snippet;
        }
      }
    }
    if (isAll) {
      return formatAllBookmarksMarkdown(
        bookmarks,
        fallbackSnippets: fallbacks,
      );
    }
    return formatSessionBookmarksMarkdown(
      exportTitle,
      bookmarks,
      fallbackSnippets: fallbacks,
    );
  }

  void _showExportSheet(
    BuildContext context,
    String title,
    List<Bookmark> bookmarks, {
    required bool isAll,
    required bool isDark,
    required Color onSurface,
    required Color accent,
  }) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    Text(
                      isAll ? 'Export All Bookmarks' : 'Export Markdown',
                      style: GoogleFonts.lexend(
                        color: onSurface,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '.md',
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              ListTile(
                leading: Icon(LucideIcons.copy, color: accent, size: 19),
                title: Text('Copy Markdown', style: TextStyle(color: onSurface)),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  final md = await _buildMarkdown(title, bookmarks, isAll: isAll);
                  await Clipboard.setData(ClipboardData(text: md));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Markdown copied to clipboard.')),
                    );
                  }
                },
              ),
              ListTile(
                leading: Icon(LucideIcons.share2, color: accent, size: 19),
                title:
                    Text('Share Markdown', style: TextStyle(color: onSurface)),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  final md = await _buildMarkdown(title, bookmarks, isAll: isAll);
                  try {
                    await _exportChannel.invokeMethod('shareMarkdown', {
                      'title': title,
                      'content': md,
                    });
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Unable to open share sheet.')),
                      );
                    }
                  }
                },
              ),
              ListTile(
                leading: Icon(LucideIcons.download, color: accent, size: 19),
                title:
                    Text('Save .md File', style: TextStyle(color: onSurface)),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  final md = await _buildMarkdown(title, bookmarks, isAll: isAll);
                  final fileName = sanitizeMarkdownFileName(
                    isAll ? 'all_ireader' : title,
                  );
                  try {
                    final saved =
                        await _exportChannel.invokeMethod<bool>('saveMarkdown', {
                      'fileName': fileName,
                      'content': md,
                    });
                    if (context.mounted && saved == true) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Saved $fileName')),
                      );
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Failed to save file.')),
                      );
                    }
                  }
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bookmarksAsync = ref.watch(bookmarksProvider);
    final accent = Color(ref.watch(settingsProvider).orpColorValue);
    final onAccent =
        accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;

    final allBookmarks = bookmarksAsync.asData?.value ?? const <Bookmark>[];
    final sessionMeta = <String, ({String id, String title, int count})>{};
    for (final b in allBookmarks) {
      final existing = sessionMeta[b.sessionId];
      if (existing == null) {
        sessionMeta[b.sessionId] = (
          id: b.sessionId,
          title: b.sessionTitle,
          count: 1,
        );
      } else {
        sessionMeta[b.sessionId] = (
          id: existing.id,
          title: existing.title,
          count: existing.count + 1,
        );
      }
    }
    final sessionsList = sessionMeta.values.toList(growable: false);

    final activeFilter = (_selectedSessionId != _allFilter &&
            sessionMeta.containsKey(_selectedSessionId))
        ? _selectedSessionId
        : _allFilter;
    final isAll = activeFilter == _allFilter;

    final q = _searchQuery.trim().toLowerCase();
    final filtered = (isAll
            ? allBookmarks
            : allBookmarks.where((b) => b.sessionId == activeFilter))
        .where((b) {
      if (q.isEmpty) return true;
      return b.word.toLowerCase().contains(q) ||
          b.sessionTitle.toLowerCase().contains(q) ||
          (b.contextSnippet?.toLowerCase().contains(q) ?? false);
    }).toList();

    filtered.sort((a, b) {
      int cmp;
      switch (_sortType) {
        case BookmarkSortType.recent:
          cmp = a.createdAt.compareTo(b.createdAt);
          break;
        case BookmarkSortType.word:
          cmp = a.word.toLowerCase().compareTo(b.word.toLowerCase());
          break;
        case BookmarkSortType.session:
          cmp = a.sessionTitle
              .toLowerCase()
              .compareTo(b.sessionTitle.toLowerCase());
          break;
        case BookmarkSortType.position:
          cmp = a.index.compareTo(b.index);
          break;
      }
      return _sortAscending ? cmp : -cmp;
    });
    final visibleBookmarks = filtered;
    final exportTitle = isAll
        ? 'All Bookmarks'
        : (sessionMeta[activeFilter]?.title ?? 'Session Review');

    return Scaffold(
      backgroundColor: isDark ? Colors.black : const Color(0xFFF6F6F6),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(LucideIcons.chevronLeft, color: onSurface, size: 24),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Session Review',
          style: GoogleFonts.lexend(
            color: onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          if (visibleBookmarks.isNotEmpty)
            IconButton(
              tooltip: 'Export .md',
              icon: Icon(LucideIcons.fileDown, color: onSurface, size: 21),
              onPressed: () => _showExportSheet(
                context,
                exportTitle,
                visibleBookmarks,
                isAll: isAll,
                isDark: isDark,
                onSurface: onSurface,
                accent: accent,
              ),
            ),
        ],
      ),
      body: bookmarksAsync.when(
        data: (bookmarks) {
          if (bookmarks.isEmpty) {
            return const Center(
              child: Text('No bookmarks yet.'),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Unified full-width search bar with integrated sort above pills
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: UnifiedSearchBar(
                  hintText: 'Search bookmarks...',
                  query: _searchQuery,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  sortTooltip: 'Sort bookmarks',
                  onSortTapDown: (pos) => showUnifiedSortPopup<BookmarkSortType>(
                    context,
                    anchorGlobalPosition: pos,
                    selected: _sortType,
                    ascending: _sortAscending,
                    accent: accent,
                    options: const [
                      UnifiedSortOption(
                          value: BookmarkSortType.recent, label: 'Date Added'),
                      UnifiedSortOption(
                          value: BookmarkSortType.word, label: 'Word (A–Z)'),
                      UnifiedSortOption(
                          value: BookmarkSortType.session, label: 'Session'),
                      UnifiedSortOption(
                          value: BookmarkSortType.position,
                          label: 'Word Position'),
                    ],
                    onSelected: (type) {
                      setState(() {
                        if (_sortType == type) {
                          _sortAscending = !_sortAscending;
                        } else {
                          _sortType = type;
                          _sortAscending = type == BookmarkSortType.word ||
                              type == BookmarkSortType.position;
                        }
                      });
                    },
                  ),
                ),
              ),
              // Horizontal filter pills: "All" + max-10-char session titles
              SizedBox(
                height: 46,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  itemCount: sessionsList.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final bool selected;
                    final String label;
                    final int count;
                    final String targetId;

                    if (i == 0) {
                      selected = isAll;
                      label = 'All';
                      count = bookmarks.length;
                      targetId = _allFilter;
                    } else {
                      final meta = sessionsList[i - 1];
                      selected = !isAll && activeFilter == meta.id;
                      label = _shortSessionPillLabel(meta.title);
                      count = meta.count;
                      targetId = meta.id;
                    }

                    return GestureDetector(
                      onTap: () {
                        AppHaptics.select();
                        setState(() => _selectedSessionId = targetId);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? accent
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : Colors.black.withValues(alpha: 0.05)),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              style: TextStyle(
                                color: selected
                                    ? onAccent
                                    : onSurface.withValues(alpha: 0.75),
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? onAccent.withValues(alpha: 0.22)
                                    : onSurface.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$count',
                                style: TextStyle(
                                  color: selected
                                      ? onAccent
                                      : onSurface.withValues(alpha: 0.55),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Expanded(
                child: visibleBookmarks.isEmpty
                    ? Center(
                        child: Text(
                          'No bookmarks match "$_searchQuery".',
                          style: TextStyle(
                            color: onSurface.withValues(alpha: 0.45),
                            fontSize: 13.5,
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                        children: [
                          Text(
                            isAll
                                ? 'ALL SESSIONS • ${visibleBookmarks.length} WORD${visibleBookmarks.length == 1 ? '' : 'S'}'
                                : '${exportTitle.toUpperCase()} • ${visibleBookmarks.length} WORD${visibleBookmarks.length == 1 ? '' : 'S'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: onSurface.withValues(alpha: 0.35),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 18),
                          ...visibleBookmarks.map((b) => _BookmarkDetailCard(
                                key: ValueKey(b.id),
                                bookmark: b,
                                onSurface: onSurface,
                                accent: accent,
                                isDark: isDark,
                                showSessionBadge: isAll,
                              )),
                        ],
                      ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}

class _BookmarkDetailCard extends ConsumerWidget {
  final Bookmark bookmark;
  final Color onSurface;
  final Color accent;
  final bool isDark;
  final bool showSessionBadge;

  const _BookmarkDetailCard({
    super.key,
    required this.bookmark,
    required this.onSurface,
    required this.accent,
    required this.isDark,
    this.showSessionBadge = false,
  });

  Future<void> _showUsageContext(BuildContext context, WidgetRef ref) async {
    String? snippet = bookmark.contextSnippet?.trim();
    if (snippet == null || snippet.isEmpty) {
      final sessions = await ref.read(sessionRepositoryProvider).all();
      Session? match;
      for (final s in sessions) {
        if (s.id == bookmark.sessionId) {
          match = s;
          break;
        }
      }
      snippet = _extractSnippetFromSession(match, bookmark.index);
    }

    if (!context.mounted) return;
    if (snippet == null || snippet.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No saved context sentence for this bookmark.')),
      );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          bookmark.word,
          style: GoogleFonts.lexend(
            color: onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 19,
          ),
        ),
        content: Text(
          '"$snippet"',
          style: TextStyle(
            color: onSurface.withValues(alpha: 0.78),
            fontSize: 14.5,
            height: 1.5,
            fontStyle: FontStyle.italic,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Close', style: TextStyle(color: accent)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final normalized = _normalizeLookupWord(bookmark.word);
    final wordInfoAsync = ref.watch(wordLookupProvider(normalized));

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: onSurface.withValues(alpha: 0.05)),
        boxShadow: isDark
            ? []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: wordInfoAsync.when(
        data: (info) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showSessionBadge) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  bookmark.sessionTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bookmark.word,
                        style: GoogleFonts.lexend(
                          color: onSurface,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (info?.phonetic != null)
                        Text(
                          info!.phonetic!,
                          style: TextStyle(
                            color: accent,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ),
                _buildActionIcon(LucideIcons.volume2, () {
                  ref.read(readerProvider.notifier).speakWords(bookmark.word);
                }, onSurface: onSurface),
              ],
            ),
            const SizedBox(height: 20),
            if (info != null && info.meanings.isNotEmpty) ...[
              _buildLearningField(
                'Meaning',
                info.meanings[0].definitions[0].definition,
                onSurface,
              ),
              const SizedBox(height: 16),
              if (info.meanings[0].synonyms.isNotEmpty)
                _buildLearningField(
                  'Synonyms',
                  info.meanings[0].synonyms.take(3).join(', '),
                  onSurface,
                ),
              const SizedBox(height: 16),
              if (info.meanings[0].definitions[0].example != null)
                _buildLearningField(
                  'Example',
                  info.meanings[0].definitions[0].example!,
                  onSurface,
                ),
            ] else
              Text(
                'No detailed info found for this word.',
                style: TextStyle(
                  color: onSurface.withValues(alpha: 0.3),
                  fontSize: 13,
                ),
              ),
            const SizedBox(height: 24),
            Row(
              children: [
                _buildLearningAction(
                  LucideIcons.bookOpen,
                  'Usage',
                  onSurface,
                  onTap: () => _showUsageContext(context, ref),
                ),
                const Spacer(),
                _buildActionIcon(LucideIcons.trash2, () {
                  ref
                      .read(bookmarksProvider.notifier)
                      .deleteBookmark(bookmark.id);
                }, color: accent, onSurface: onSurface),
              ],
            ),
          ],
        ),
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: CircularProgressIndicator(),
          ),
        ),
        error: (e, _) => Text(
          'Error loading word details',
          style: TextStyle(color: onSurface.withValues(alpha: 0.3)),
        ),
      ),
    );
  }

  Widget _buildLearningField(String label, String value, Color onSurface) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            color: accent.withValues(alpha: 0.72),
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: onSurface.withValues(alpha: 0.65),
            fontSize: 14,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildLearningAction(
    IconData icon,
    String label,
    Color onSurface, {
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: onSurface.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: onSurface.withValues(alpha: 0.55)),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: onSurface.withValues(alpha: 0.75),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionIcon(
    IconData icon,
    VoidCallback onTap, {
    Color? color,
    required Color onSurface,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: (color ?? onSurface).withValues(alpha: 0.05),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 18,
          color: color ?? onSurface.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}
