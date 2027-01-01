import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import '../../domain/bookmark.dart';
import '../bookmarks_provider.dart';

class BookmarksSection extends ConsumerWidget {
  const BookmarksSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarksAsync = ref.watch(bookmarksProvider);
    final accent = Color(ref.watch(settingsProvider).orpColorValue);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'BOOKMARKS',
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 1.5,
                color: onSurface.withValues(alpha: 0.3),
                fontWeight: FontWeight.bold,
              ),
            ),
            TextButton(
              onPressed: () {
                AppHaptics.select();
                context.push('/bookmarks/all');
              },
              style: TextButton.styleFrom(
                foregroundColor: accent,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'View all',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(LucideIcons.arrowRight, size: 13),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        bookmarksAsync.when(
          data: (bookmarks) {
            if (bookmarks.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'No bookmarks yet.',
                    style: TextStyle(
                      color: onSurface.withValues(alpha: 0.25),
                      fontSize: 13,
                    ),
                  ),
                ),
              );
            }

            // Group by sessionId
            final Map<String, List<Bookmark>> grouped = {};
            for (final b in bookmarks) {
              grouped.putIfAbsent(b.sessionId, () => []).add(b);
            }

            return Column(
              children: grouped.entries.map((entry) {
                final sessionId = entry.key;
                final sessionBookmarks = entry.value;
                final title = sessionBookmarks.first.sessionTitle;

                return _buildSessionGroup(
                  context,
                  title,
                  sessionId,
                  sessionBookmarks,
                  onSurface,
                  accent,
                  isDark,
                );
              }).toList(),
            );
          },
          loading: () => const Center(child: LinearProgressIndicator()),
          error: (e, _) => Text('Error: $e'),
        ),
      ],
    );
  }

  Widget _buildSessionGroup(
    BuildContext context,
    String title,
    String sessionId,
    List<Bookmark> bookmarks,
    Color onSurface,
    Color accent,
    bool isDark,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: onSurface.withValues(alpha: 0.05)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          title: Text(
            title,
            style: TextStyle(
              color: onSurface,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${bookmarks.length} word${bookmarks.length > 1 ? 's' : ''}',
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.4),
              fontSize: 12,
            ),
          ),
          childrenPadding:
              const EdgeInsets.only(left: 16, right: 16, bottom: 16),
          expandedAlignment: Alignment.topLeft,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: bookmarks
                  .map((b) => _buildBookmarkChip(context, b, onSurface))
                  .toList(),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => context.push('/bookmarks/$sessionId'),
                icon: const Icon(LucideIcons.arrowRight, size: 14),
                label: const Text('Review Session'),
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookmarkChip(BuildContext context, Bookmark b, Color onSurface) {
    return GestureDetector(
      onTap: () => context.push('/bookmarks/${b.sessionId}'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: onSurface.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          b.word,
          style: TextStyle(
            color: onSurface.withValues(alpha: 0.8),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
