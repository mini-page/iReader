import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:red_reader/core/constants/demo_text.dart';
import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/bookmarks/presentation/widgets/bookmarks_section.dart';
import 'package:red_reader/features/home/data/sessions_provider.dart';
import 'package:red_reader/features/home/presentation/widgets/home_widgets.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/shared/models/session.dart';
import 'package:red_reader/shared/widgets/circular_theme_reveal.dart';
import 'package:red_reader/shared/widgets/pressable_scale.dart';
import 'package:red_reader/shared/widgets/reading_action_mixin.dart';
import 'package:red_reader/shared/widgets/skeleton_loaders.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with ReadingActionMixin {
  final GlobalKey _themeToggleKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(sessionsProvider);
    final settings = ref.watch(settingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final bgColor = isDark
        ? (settings.showOledBlack ? Colors.black : const Color(0xFF121212))
        : const Color(0xFFF6F6F6);
    final bottomPadding = MediaQuery.of(context).padding.bottom +
        (settings.showNavLabels ? 124 : 110);

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverAppBar(
                backgroundColor: bgColor,
                elevation: 0,
                pinned: true,
                centerTitle: true,
                title: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'i',
                        style: TextStyle(color: Color(settings.orpColorValue)),
                      ),
                      TextSpan(
                        text: 'Reader',
                        style: TextStyle(color: onSurface),
                      ),
                    ],
                  ),
                  style: GoogleFonts.lexend(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 20),
                    child: _buildThemeToggleButton(
                      isDark: isDark,
                      onSurface: onSurface,
                      onPressed: () {
                        AppHaptics.select();
                        final nextMode =
                            isDark ? ThemeMode.light : ThemeMode.dark;
                        final origin =
                            CircularThemeRevealScope.centerOf(_themeToggleKey);
                        CircularThemeRevealScope.run(
                          context,
                          origin: origin,
                          applyTheme: () {
                            ref.read(settingsProvider.notifier).update(
                                  ref
                                      .read(settingsProvider)
                                      .copyWith(themeMode: nextMode),
                                );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
              SliverToBoxAdapter(
                child: _buildActionSlider(onSurface, isDark),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 24, 20, bottomPadding),
                sliver: sessionsAsync.when(
                  data: (sessions) => SliverList(
                    delegate: SliverChildListDelegate([
                      if (sessions.isNotEmpty) ...[
                        ContinueReadingCard(
                          session: sessions.first,
                          onSurface: onSurface,
                          isDark: isDark,
                          heroTag: 'session_title_recent_${sessions.first.id}',
                          onPlay: () => _continueReading(sessions.first),
                        ),
                        const SizedBox(height: 32),
                      ],
                      const BookmarksSection(),
                      const SizedBox(height: 32),
                      if (!settings.hasRunDemo) ...[
                        _buildDemoBar(onSurface, isDark),
                        const SizedBox(height: 24),
                      ],
                    ]),
                  ),
                  loading: () => SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CONTINUE READING',
                          style: TextStyle(
                            fontSize: 12,
                            letterSpacing: 1.5,
                            color: onSurface.withValues(alpha: 0.3),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SkeletonCard(isDark: isDark),
                      ],
                    ),
                  ),
                  error: (e, _) =>
                      SliverFillRemaining(child: Center(child: Text('Error: $e'))),
                ),
              ),
            ],
          ),
          if (isProcessing) ProcessingOverlay(label: processingLabel),
        ],
      ),
    );
  }

  Future<void> _continueReading(Session session) async {
    await ref.read(readerProvider.notifier).loadSession(session);
    if (!mounted) return;
    await context.push(
      '/reader',
      extra: {'heroTag': 'session_title_recent_${session.id}'},
    );
    if (!mounted) return;
    ref.read(sessionsProvider.notifier).refresh();
  }

  Widget _buildThemeToggleButton({
    required bool isDark,
    required Color onSurface,
    required VoidCallback onPressed,
  }) {
    return PressableScale(
      onTap: onPressed,
      enableHaptic: false,
      child: Container(
        key: _themeToggleKey,
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: onSurface.withValues(alpha: 0.08),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          switchInCurve: Curves.easeOutBack,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, anim) => RotationTransition(
            turns: Tween<double>(begin: 0.75, end: 1.0).animate(anim),
            child: ScaleTransition(
              scale: anim,
              child: FadeTransition(opacity: anim, child: child),
            ),
          ),
          child: Icon(
            isDark
                ? Icons.wb_sunny_outlined
                : Icons.nightlight_round_outlined,
            key: ValueKey<bool>(isDark),
            color: onSurface.withValues(alpha: 0.85),
            size: 20,
          ),
        ),
      ),
    );
  }

  Widget _buildActionSlider(Color onSurface, bool isDark) {
    return SizedBox(
      height: 175,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: [
          HomeActionCard(
            title: 'Paste to Read',
            subtitle: 'Clipboard / Direct',
            icon: LucideIcons.clipboardSignature,
            iconBg: const Color(0xFFFF3B3B),
            onSurface: onSurface,
            isDark: isDark,
            onTap: () => context.push(
              '/preview',
              extra: {'title': '', 'content': '', 'id': null},
            ),
          ),
          const SizedBox(width: 14),
          HomeActionCard(
            title: 'Open Documents',
            subtitle: 'PDF, EPUB, DOCX, TXT',
            icon: LucideIcons.fileText,
            iconBg: const Color(0xFFFF3B3B),
            onSurface: onSurface,
            isDark: isDark,
            onTap: pickFiles,
          ),
          const SizedBox(width: 14),
          HomeActionCard(
            title: 'Search Topics via AI',
            subtitle: 'Generate & Structure',
            icon: LucideIcons.sparkles,
            iconBg: const Color(0xFFFF3B3B),
            onSurface: onSurface,
            isDark: isDark,
            onTap: showTopicDialog,
          ),
          const SizedBox(width: 20),
        ],
      ),
    );
  }

  Widget _buildDemoBar(Color onSurface, bool isDark) {
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    return PressableScale(
      onTap: _runDemo,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(20),
          boxShadow: isDark
              ? []
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Row(
          children: [
            const Icon(Icons.bolt, color: Color(0xFFFF3B3B), size: 24),
            const SizedBox(width: 12),
            Text(
              'Try a 60-second demo',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _runDemo() async {
    final settings = ref.read(settingsProvider);
    await ref.read(readerProvider.notifier).loadText(
          'Welcome to iReader',
          demoText,
          wpm: settings.defaultWpm,
        );
    if (!mounted) return;
    await context.push('/reader');
    if (!mounted) return;
    ref.read(settingsProvider.notifier).completeDemo();
    ref.invalidate(sessionsProvider);
  }
}
