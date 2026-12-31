import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/services/ai_service.dart';
import '../../../../core/services/dictionary_provider.dart';
import '../../../../core/utils/app_haptics.dart';

/// Shows an inline Define & Explain bottom sheet for a word.
/// Returns after the user dismisses the sheet so the caller can resume reading.
Future<void> showWordDefineSheet(
  BuildContext context, {
  required String rawWord,
  String? contextSentence,
  VoidCallback? onSpeak,
}) {
  final cleanWord = rawWord.replaceAll(RegExp(r'^[^a-zA-Z0-9]+|[^a-zA-Z0-9]+$'), '').trim();
  if (cleanWord.isEmpty) return Future.value();

  AppHaptics.confirm();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _WordDefineSheet(
      word: cleanWord,
      contextSentence: contextSentence,
      onSpeak: onSpeak,
    ),
  );
}

class _WordDefineSheet extends ConsumerStatefulWidget {
  final String word;
  final String? contextSentence;
  final VoidCallback? onSpeak;

  const _WordDefineSheet({
    required this.word,
    this.contextSentence,
    this.onSpeak,
  });

  @override
  ConsumerState<_WordDefineSheet> createState() => _WordDefineSheetState();
}

class _WordDefineSheetState extends ConsumerState<_WordDefineSheet> {
  String? _aiExplanation;
  bool _loadingAi = false;
  String? _aiError;

  Future<void> _explainWithAi() async {
    AppHaptics.select();
    setState(() {
      _loadingAi = true;
      _aiError = null;
    });
    try {
      final provider = await ref.read(aiServiceProvider).getProvider();
      if (provider == null) {
        if (!mounted) return;
        setState(() {
          _aiError = 'Add your Gemini API key in Settings to use AI Explain.';
          _loadingAi = false;
        });
        return;
      }
      final prompt = widget.contextSentence != null &&
              widget.contextSentence!.trim().isNotEmpty
          ? 'Explain the word "${widget.word}" simply in 1-2 short sentences in the context of: "${widget.contextSentence}"'
          : 'Define and explain the word "${widget.word}" simply in 1-2 short sentences with one short example.';
      final result = await provider.simplify(prompt);
      if (!mounted) return;
      setState(() {
        _aiExplanation = result.trim();
        _loadingAi = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _aiError = 'Could not fetch AI explanation.';
        _loadingAi = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final bgColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final lookupAsync = ref.watch(wordLookupProvider(widget.word.toLowerCase()));
    final translationAsync =
        ref.watch(wordTranslationProvider(widget.word.toLowerCase()));

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.72,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.16),
            blurRadius: 32,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.word,
                          style: GoogleFonts.lexend(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: onSurface,
                          ),
                        ),
                        lookupAsync.maybeWhen(
                          data: (entry) => entry?.phonetic != null
                              ? Text(
                                  entry!.phonetic!,
                                  style: TextStyle(
                                    color: const Color(0xFFFF3B3B),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              : const SizedBox.shrink(),
                          orElse: () => const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onSpeak != null)
                    IconButton(
                      tooltip: 'Pronounce',
                      icon: Icon(LucideIcons.volume2,
                          color: onSurface.withValues(alpha: 0.8), size: 20),
                      onPressed: () {
                        AppHaptics.tap();
                        widget.onSpeak!();
                      },
                    ),
                  IconButton(
                    tooltip: 'Close & resume',
                    icon: Icon(Icons.close_rounded,
                        color: onSurface.withValues(alpha: 0.6)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    lookupAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Color(0xFFFF3B3B),
                            ),
                          ),
                        ),
                      ),
                      error: (_, __) => Text(
                        'Definition unavailable offline. Try AI Explain below.',
                        style: TextStyle(
                          color: onSurface.withValues(alpha: 0.55),
                          fontSize: 14,
                        ),
                      ),
                      data: (entry) {
                        if (entry == null || entry.meanings.isEmpty) {
                          return Text(
                            'No dictionary entry found for "${widget.word}".',
                            style: TextStyle(
                              color: onSurface.withValues(alpha: 0.6),
                              fontSize: 14,
                            ),
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: entry.meanings.take(2).map((meaning) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFF3B3B)
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      meaning.partOfSpeech.toUpperCase(),
                                      style: const TextStyle(
                                        color: Color(0xFFFF3B3B),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  ...meaning.definitions.take(2).map((d) {
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '• ${d.definition}',
                                            style: TextStyle(
                                              color: onSurface,
                                              fontSize: 15,
                                              height: 1.45,
                                            ),
                                          ),
                                          if (d.example != null &&
                                              d.example!.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  left: 10, top: 4),
                                              child: Text(
                                                '"${d.example}"',
                                                style: TextStyle(
                                                  color: onSurface.withValues(
                                                      alpha: 0.55),
                                                  fontSize: 13,
                                                  fontStyle: FontStyle.italic,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                    // Translation chip (best-effort)
                    translationAsync.maybeWhen(
                      data: (t) => (t != null &&
                              t.trim().isNotEmpty &&
                              t.toLowerCase() != widget.word.toLowerCase())
                          ? Container(
                              margin: const EdgeInsets.only(bottom: 14),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: onSurface.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(LucideIcons.languages,
                                      size: 15,
                                      color: onSurface.withValues(alpha: 0.6)),
                                  const SizedBox(width: 8),
                                  Text(
                                    'ES: $t',
                                    style: TextStyle(
                                      color: onSurface.withValues(alpha: 0.85),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : const SizedBox.shrink(),
                      orElse: () => const SizedBox.shrink(),
                    ),
                    // AI Explain section
                    if (_aiExplanation != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF3B3B).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color:
                                const Color(0xFFFF3B3B).withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(LucideIcons.sparkles,
                                    size: 14, color: Color(0xFFFF3B3B)),
                                SizedBox(width: 6),
                                Text(
                                  'AI Explain',
                                  style: TextStyle(
                                    color: Color(0xFFFF3B3B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _aiExplanation!,
                              style: TextStyle(
                                color: onSurface,
                                fontSize: 14,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: onSurface.withValues(alpha: 0.14),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _loadingAi ? null : _explainWithAi,
                        icon: _loadingAi
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(
                                LucideIcons.sparkles,
                                size: 16,
                                color: Color(0xFFFF3B3B),
                              ),
                        label: Text(
                          _loadingAi ? 'Explaining...' : 'Explain in context with AI',
                          style: TextStyle(
                            color: onSurface,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    if (_aiError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _aiError!,
                          style: const TextStyle(
                            color: Color(0xFFFF3B3B),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFFF3B3B),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const Text(
                          'Got it — Resume Reading',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
