import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/main/presentation/main_scaffold.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/shared/models/session.dart';
import 'package:red_reader/shared/widgets/expandable_fab.dart';
import 'package:red_reader/shared/widgets/pressable_scale.dart';
import 'package:red_reader/shared/widgets/reading_action_mixin.dart';
import 'package:red_reader/shared/widgets/skeleton_loaders.dart';
import 'package:red_reader/shared/widgets/unified_search_bar.dart';
import 'package:red_reader/features/home/presentation/widgets/home_widgets.dart';
import 'package:red_reader/features/home/data/sessions_provider.dart';

enum LibrarySortType { size, progress, title, date }

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> with ReadingActionMixin {
  String _searchQuery = '';
  LibrarySortType _sortType = LibrarySortType.date;
  bool _isAscending = false;

  List<Session> _getFilteredSessions(List<Session> sessions) {
    List<Session> filtered = sessions.where((s) {
      final query = _searchQuery.toLowerCase();
      return s.title.toLowerCase().contains(query) ||
          s.content.toLowerCase().contains(query);
    }).toList();

    filtered.sort((a, b) {
      int cmp;
      switch (_sortType) {
        case LibrarySortType.size:
          cmp = a.content.length.compareTo(b.content.length);
          break;
        case LibrarySortType.progress:
          final progressA = a.position / (a.content.split(RegExp(r'\s+')).length.clamp(1, 9999999));
          final progressB = b.position / (b.content.split(RegExp(r'\s+')).length.clamp(1, 9999999));
          cmp = progressA.compareTo(progressB);
          break;
        case LibrarySortType.title:
          cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
          break;
        case LibrarySortType.date:
          cmp = a.updatedAt.compareTo(b.updatedAt);
          break;
      }
      return _isAscending ? cmp : -cmp;
    });

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(sessionsProvider);
    final settings = ref.watch(settingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final isNavVisible = ref.watch(navBarVisibilityProvider);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final bottomPadding = bottomInset + (settings.showNavLabels ? 124 : 110);
    final fabBottomOffset = isNavVisible
        ? bottomInset + (settings.showNavLabels ? 94 : 82)
        : bottomInset + 20;

    return Scaffold(
      backgroundColor: isDark
          ? (settings.showOledBlack ? Colors.black : const Color(0xFF121212))
          : const Color(0xFFF6F6F6),
      appBar: AppBar(
        title: Text('Your Library', style: GoogleFonts.lexend(fontWeight: FontWeight.bold, fontSize: 20)),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: UnifiedSearchBar(
                  hintText: 'Search library...',
                  query: _searchQuery,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  onSortTapDown: _showSortPopup,
                  sortTooltip: 'Sort library',
                ),
              ),
              Expanded(
                child: sessionsAsync.when(
                  data: (sessions) {
                    final filtered = _getFilteredSessions(sessions);
                    if (filtered.isEmpty) return _buildEmptyState(onSurface);
                    return ListView.builder(
                      padding: EdgeInsets.only(
                        left: 20,
                        right: 20,
                        top: 16,
                        bottom: bottomPadding,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) => _buildSessionCard(filtered[index], onSurface, isDark),
                    );
                  },
                  loading: () => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: SkeletonList(count: 4, isDark: isDark),
                  ),
                  error: (e, _) => Center(child: Text('Error: $e')),
                ),
              ),
            ],
          ),
          if (isProcessing) ProcessingOverlay(label: processingLabel),
          ExpandableFab(
            distance: 66,
            bottomOffset: fabBottomOffset,
            rightOffset: 20,
            children: [
              ActionButton(
                onPressed: () => context.push(
                  '/preview',
                  extra: {'title': '', 'content': '', 'id': null},
                ),
                icon: const Icon(
                  LucideIcons.clipboardSignature,
                  color: Color(0xFFFF3B3B),
                  size: 20,
                ),
                label: 'Paste to Read',
              ),
              ActionButton(
                onPressed: pickFiles,
                icon: const Icon(
                  LucideIcons.fileText,
                  color: Color(0xFFFF3B3B),
                  size: 20,
                ),
                label: 'Open Documents',
              ),
              ActionButton(
                onPressed: showTopicDialog,
                icon: const Icon(
                  LucideIcons.sparkles,
                  color: Color(0xFFFF3B3B),
                  size: 20,
                ),
                label: 'Search via AI',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(Color onSurface) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.library_books_rounded, size: 64, color: onSurface.withValues(alpha: 0.1)),
          const SizedBox(height: 16),
          Text('Library is empty', style: TextStyle(color: onSurface.withValues(alpha: 0.4), fontSize: 18, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildSessionCard(Session session, Color onSurface, bool isDark) {
    final totalWords = session.content.split(RegExp(r'\s+')).length;
    final progress = ((session.position + 1) / totalWords).clamp(0.0, 1.0);
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(24),
        boxShadow: isDark ? [] : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Slidable(
        key: ValueKey(session.id),
        endActionPane: ActionPane(
          motion: const ScrollMotion(),
          extentRatio: 0.4,
          children: [
            CustomSlidableAction(
              onPressed: (context) async {
                await context.push('/preview', extra: {'id': session.id, 'title': session.title, 'content': session.content});
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) ref.read(sessionsProvider.notifier).refresh();
                });
              },
              backgroundColor: const Color(0xFF2196F3).withValues(alpha: 0.08),
              foregroundColor: const Color(0xFF2196F3),
              child: const Icon(Icons.edit_rounded, size: 28),
            ),
            CustomSlidableAction(
              onPressed: (context) => _showDeleteDialog(session),
              backgroundColor: const Color(0xFFFF3B3B).withValues(alpha: 0.08),
              foregroundColor: const Color(0xFFFF3B3B),
              child: const Icon(Icons.delete_rounded, size: 28),
            ),
          ],
        ),
        child: PressableScale(
          pressedScale: 0.985,
          onTap: () async {
            await ref.read(readerProvider.notifier).loadSession(session);
            if (mounted) {
              await context.push(
                '/reader',
                extra: {'heroTag': 'session_title_library_${session.id}'},
              );
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) ref.read(sessionsProvider.notifier).refresh();
              });
            }
          },
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Hero(
                            tag: 'session_title_library_${session.id}',
                            child: Material(
                              color: Colors.transparent,
                              child: Text(
                                session.title,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: onSurface,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('${(progress * 100).toInt()}% • $totalWords words', style: TextStyle(fontSize: 13, color: onSurface.withValues(alpha: 0.5))),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(color: Color(0xFFFF3B3B), shape: BoxShape.circle),
                      child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 24, right: 24, bottom: 20),
                child: Container(
                  height: 6,
                  width: double.infinity,
                  decoration: BoxDecoration(color: onSurface.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(3)),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progress,
                    child: Container(decoration: BoxDecoration(color: const Color(0xFFFF3B3B), borderRadius: BorderRadius.circular(3))),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSortPopup(Offset tapPosition) {
    final accent = Color(ref.read(settingsProvider).orpColorValue);
    showUnifiedSortPopup<LibrarySortType>(
      context,
      anchorGlobalPosition: tapPosition,
      selected: _sortType,
      ascending: _isAscending,
      accent: accent,
      options: const [
        UnifiedSortOption(value: LibrarySortType.title, label: 'Title'),
        UnifiedSortOption(value: LibrarySortType.date, label: 'Date'),
        UnifiedSortOption(value: LibrarySortType.size, label: 'Words Count'),
        UnifiedSortOption(value: LibrarySortType.progress, label: 'Progress'),
      ],
      onSelected: (type) {
        setState(() {
          if (_sortType == type) {
            _isAscending = !_isAscending;
          } else {
            _sortType = type;
            _isAscending = true;
          }
        });
      },
    );
  }

  void _showDeleteDialog(Session session) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Delete Session?'),
        content: Text('Are you sure you want to delete "${session.title}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF3B3B), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            onPressed: () async {
              AppHaptics.confirm();
              final nav = Navigator.of(context);
              await ref.read(sessionsProvider.notifier).deleteSession(session.id);
              nav.pop();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
