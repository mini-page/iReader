import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';

/// Opens the redesigned keyboard-aware bottom sheet for "Search Topics via AI".
Future<String?> showAiTopicSearchSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _AiTopicSearchSheet(),
  );
}

class _AiTopicSearchSheet extends ConsumerStatefulWidget {
  const _AiTopicSearchSheet();

  @override
  ConsumerState<_AiTopicSearchSheet> createState() =>
      _AiTopicSearchSheetState();
}

class _AiTopicSearchSheetState extends ConsumerState<_AiTopicSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  bool _hasText = false;

  static const List<String> _suggestions = [
    'Cognitive Psychology',
    'Stoicism',
    'Quantum Computing',
    'Deep Work',
    'Behavioral Economics',
    'History of AI',
  ];

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final nonEmpty = _controller.text.trim().isNotEmpty;
      if (nonEmpty != _hasText) {
        setState(() => _hasText = nonEmpty);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit([String? overrideTopic]) {
    final topic = (overrideTopic ?? _controller.text).trim();
    if (topic.isEmpty) return;
    AppHaptics.confirm();
    Navigator.pop(context, topic);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final accent = Color(settings.orpColorValue);
    final onAccent =
        accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    final sheetColor = isDark
        ? (settings.showOledBlack
            ? const Color(0xFF141416)
            : const Color(0xFF1C1C1E))
        : Colors.white;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsetsBottom),
      child: Container(
        decoration: BoxDecoration(
          color: sheetColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border(
            top: BorderSide(color: onSurface.withValues(alpha: 0.08)),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.6 : 0.16),
              blurRadius: 40,
              offset: const Offset(0, -10),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Handle pill
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: onSurface.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Header
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.sparkles,
                        color: accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Search Topics via AI',
                            style: GoogleFonts.lexend(
                              color: onSurface,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Generate a clean, speed-read ready guide',
                            style: TextStyle(
                              color: onSurface.withValues(alpha: 0.5),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(
                        Icons.close_rounded,
                        color: onSurface.withValues(alpha: 0.5),
                        size: 22,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Topic Input
                TextField(
                  controller: _controller,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _submit(),
                  style: TextStyle(
                    color: onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                  cursorColor: accent,
                  decoration: InputDecoration(
                    hintText: 'What do you want to learn today?',
                    hintStyle: TextStyle(
                      color: onSurface.withValues(alpha: 0.35),
                      fontWeight: FontWeight.normal,
                    ),
                    prefixIcon: Icon(
                      LucideIcons.search,
                      color: accent,
                      size: 19,
                    ),
                    suffixIcon: _hasText
                        ? IconButton(
                            icon: Icon(
                              Icons.clear_rounded,
                              color: onSurface.withValues(alpha: 0.45),
                              size: 18,
                            ),
                            onPressed: () => _controller.clear(),
                          )
                        : null,
                    filled: true,
                    fillColor: onSurface.withValues(alpha: 0.05),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(color: accent, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Quick ideas label
                Text(
                  'TRY A TOPIC',
                  style: TextStyle(
                    color: onSurface.withValues(alpha: 0.35),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 10),

                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _suggestions.map((topic) {
                    return ActionChip(
                      label: Text(
                        topic,
                        style: TextStyle(
                          color: onSurface.withValues(alpha: 0.8),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor: onSurface.withValues(alpha: 0.05),
                      side: BorderSide(
                        color: onSurface.withValues(alpha: 0.08),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      onPressed: () {
                        AppHaptics.select();
                        _controller.text = topic;
                        _controller.selection = TextSelection.collapsed(
                          offset: topic.length,
                        );
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 22),

                // Primary CTA
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    disabledBackgroundColor: onSurface.withValues(alpha: 0.08),
                    foregroundColor: onAccent,
                    disabledForegroundColor: onSurface.withValues(alpha: 0.3),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    elevation: _hasText ? 2 : 0,
                  ),
                  onPressed: _hasText ? () => _submit() : null,
                  icon: const Icon(LucideIcons.zap, size: 18),
                  label: Text(
                    'Search & Read',
                    style: GoogleFonts.lexend(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
