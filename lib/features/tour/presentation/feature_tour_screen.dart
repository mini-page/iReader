import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/utils/app_haptics.dart';
import '../../../shared/widgets/bionic_text.dart';
import '../../../shared/widgets/ireader_logo_icon.dart';
import '../../../shared/widgets/pressable_scale.dart';
import '../../settings/presentation/settings_controller.dart';

class FeatureTourScreen extends ConsumerStatefulWidget {
  const FeatureTourScreen({super.key});

  @override
  ConsumerState<FeatureTourScreen> createState() => _FeatureTourScreenState();
}

class _FeatureTourScreenState extends ConsumerState<FeatureTourScreen> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;

  // Interactive demo states so users *feel* the features while touring.
  bool _demoBionic = true;
  bool _demoDefined = false;
  int _demoSkipOffset = 0;
  int _demoNavIdx = 0;

  static const int _totalPages = 6;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishTour() async {
    AppHaptics.confirm();
    await ref.read(settingsProvider.notifier).completeTour();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _nextPage() {
    AppHaptics.select();
    if (_pageIndex < _totalPages - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finishTour();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = ref.watch(settingsProvider);
    final bgColor = isDark
        ? (settings.showOledBlack ? Colors.black : const Color(0xFF121212))
        : const Color(0xFFF6F6F6);
    final onSurface = isDark ? Colors.white : Colors.black;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;

    final pages = [
      _buildSlide(
        badge: 'NAVIGATION',
        title: 'Glide & Scrub the Dock',
        subtitle:
            'Tap or drag horizontally across the floating pill bar to glide between tabs. Scroll down to tuck it away — stop for 200ms and it rises right back.',
        demo: _buildNavDemo(cardColor, onSurface, isDark),
        onSurface: onSurface,
      ),
      _buildSlide(
        badge: 'READER FOCUS',
        title: 'Hidden Focus Gestures',
        subtitle:
            'Double-tap the left or right edge to jump ±15 words. Swipe left or right anywhere to hop between paragraphs without breaking flow.',
        demo: _buildGestureDemo(cardColor, onSurface, isDark),
        onSurface: onSurface,
      ),
      _buildSlide(
        badge: 'INSTANT LOOKUP',
        title: 'Long-Press to Define',
        subtitle:
            'Hold any word while reading. iReader auto-pauses, shows definition + AI Explain, and when you close it, rewinds 4 words at a gentle ramp-up pace.',
        demo: _buildDefineDemo(cardColor, onSurface, isDark),
        onSurface: onSurface,
      ),
      _buildSlide(
        badge: 'GUIDED SCANNING',
        title: 'Bionic Reading Mode',
        subtitle:
            'Bold leading letters anchor your eyes so you glide through books and paragraphs effortlessly. Toggle it anytime in Quick Settings or Settings.',
        demo: _buildBionicDemo(cardColor, onSurface, isDark),
        onSurface: onSurface,
      ),
      _buildSlide(
        badge: 'DOCUMENTS & EPUB',
        title: 'Instant PDFs & Smart EPUBs',
        subtitle:
            'PDFs render immediately while text indexes in the background. EPUBs remember your exact chapter & scroll position and let you speed-read one chapter or the full book.',
        demo: _buildDocsDemo(cardColor, onSurface, isDark),
        onSurface: onSurface,
      ),
      _buildSlide(
        badge: 'ZERO FRICTION',
        title: 'Share In & Smart Backup',
        subtitle:
            'Use Android’s Share / Open With menu to send PDFs, EPUBs, or articles straight to iReader. Your Library & bookmarks auto-backup locally in the background.',
        demo: _buildBackupDemo(cardColor, onSurface, isDark),
        onSurface: onSurface,
      ),
    ];

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 4),
              child: Row(
                children: [
                  IReaderLogoIcon(size: 26, color: onSurface),
                  const SizedBox(width: 8),
                  Text(
                    'Feature Tour',
                    style: GoogleFonts.lexend(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: onSurface,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _finishTour,
                    child: Text(
                      'Skip',
                      style: TextStyle(
                        color: onSurface.withValues(alpha: 0.55),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Pager
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: pages.length,
                onPageChanged: (i) {
                  AppHaptics.select();
                  setState(() => _pageIndex = i);
                },
                itemBuilder: (_, i) => pages[i],
              ),
            ),

            // Bottom indicator & CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Row(
                children: [
                  Row(
                    children: List.generate(_totalPages, (i) {
                      final active = i == _pageIndex;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.only(right: 6),
                        height: 7,
                        width: active ? 24 : 7,
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFFFF3B3B)
                              : onSurface.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  const Spacer(),
                  PressableScale(
                    onTap: _nextPage,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF3B3B),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFFFF3B3B).withValues(alpha: 0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _pageIndex == _totalPages - 1 ? 'Start Reading' : 'Next',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            _pageIndex == _totalPages - 1
                                ? Icons.check_rounded
                                : Icons.chevron_right_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlide({
    required String badge,
    required String title,
    required String subtitle,
    required Widget demo,
    required Color onSurface,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          demo,
          const SizedBox(height: 36),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFFF3B3B).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              badge,
              style: const TextStyle(
                color: Color(0xFFFF3B3B),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.lexend(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: onSurface,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: onSurface.withValues(alpha: 0.62),
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavDemo(Color cardColor, Color onSurface, bool isDark) {
    final labels = ['Home', 'Library', 'Stats', 'Settings'];
    final icons = [
      (Color c) => IReaderLogoIcon(size: 20, color: c),
      (Color c) => Icon(LucideIcons.bookOpen, size: 19, color: c),
      (Color c) => Icon(LucideIcons.barChart2, size: 19, color: c),
      (Color c) => Icon(LucideIcons.settings, size: 19, color: c),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: onSurface.withValues(alpha: 0.06)),
      ),
      child: Column(
        children: [
          Text(
            'Try tapping any tab below',
            style: TextStyle(
              fontSize: 12,
              color: onSurface.withValues(alpha: 0.45),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth / 4;
              return Container(
                height: 60,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: isDark ? 0.08 : 0.04),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Stack(
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      left: (w - 2) * _demoNavIdx,
                      top: 0,
                      bottom: 0,
                      width: (w - 2).clamp(40.0, 120.0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF3B3B)
                              .withValues(alpha: isDark ? 0.24 : 0.14),
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(4, (i) {
                        final sel = i == _demoNavIdx;
                        final col = sel
                            ? const Color(0xFFFF3B3B)
                            : onSurface.withValues(alpha: 0.6);
                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              AppHaptics.select();
                              setState(() => _demoNavIdx = i);
                            },
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                icons[i](col),
                                const SizedBox(height: 2),
                                Text(
                                  labels[i],
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight:
                                        sel ? FontWeight.bold : FontWeight.w500,
                                    color: col,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildGestureDemo(Color cardColor, Color onSurface, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: onSurface.withValues(alpha: 0.06)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: PressableScale(
                  onTap: () {
                    AppHaptics.select();
                    setState(() => _demoSkipOffset -= 15);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    decoration: BoxDecoration(
                      color: onSurface.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        Icon(LucideIcons.chevronsLeft, color: onSurface, size: 24),
                        const SizedBox(height: 6),
                        Text(
                          'Double-tap\n-15 words',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: onSurface.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PressableScale(
                  onTap: () {
                    AppHaptics.select();
                    setState(() => _demoSkipOffset += 15);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    decoration: BoxDecoration(
                      color: onSurface.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        Icon(LucideIcons.chevronsRight, color: onSurface, size: 24),
                        const SizedBox(height: 6),
                        Text(
                          'Double-tap\n+15 words',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: onSurface.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Word offset: ${_demoSkipOffset >= 0 ? '+$_demoSkipOffset' : '$_demoSkipOffset'}',
            style: const TextStyle(
              color: Color(0xFFFF3B3B),
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDefineDemo(Color cardColor, Color onSurface, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: onSurface.withValues(alpha: 0.06)),
      ),
      child: Column(
        children: [
          PressableScale(
            onTap: () {
              AppHaptics.confirm();
              setState(() => _demoDefined = !_demoDefined);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFF3B3B),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'serendipity',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _demoDefined
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: Text(
              'Tap the word to preview inline definition',
              style: TextStyle(
                color: onSurface.withValues(alpha: 0.45),
                fontSize: 13,
              ),
            ),
            secondChild: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: onSurface.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                'noun • Finding something valuable or pleasant by chance. Closing rewinds 4 words & gently ramps speed back up.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: onSurface.withValues(alpha: 0.85),
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBionicDemo(Color cardColor, Color onSurface, bool isDark) {
    final sample =
        'Reading becomes effortless when your eyes anchor on bold fixation points across every sentence.';
    final style = TextStyle(
      fontSize: 16,
      height: 1.6,
      color: onSurface.withValues(alpha: 0.85),
    );

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: onSurface.withValues(alpha: 0.06)),
      ),
      child: Column(
        children: [
          _demoBionic
              ? BionicParagraphText(text: sample, style: style)
              : Text(sample, style: style),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Bionic Reading',
                style: TextStyle(
                  color: onSurface,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 10),
              Switch.adaptive(
                value: _demoBionic,
                activeThumbColor: const Color(0xFFFF3B3B),
                onChanged: (v) {
                  AppHaptics.select();
                  setState(() => _demoBionic = v);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDocsDemo(Color cardColor, Color onSurface, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: onSurface.withValues(alpha: 0.06)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _formatPill('PDF', 'Instant view', LucideIcons.fileText, onSurface),
          _formatPill('EPUB', 'Chapters + resume', LucideIcons.bookOpen, onSurface),
          _formatPill('DOCX', 'Off-UI isolate', LucideIcons.fileType2, onSurface),
        ],
      ),
    );
  }

  Widget _formatPill(
      String label, String sub, IconData icon, Color onSurface) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFF3B3B).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(icon, color: const Color(0xFFFF3B3B), size: 24),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            color: onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
        Text(
          sub,
          style: TextStyle(
            color: onSurface.withValues(alpha: 0.5),
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  Widget _buildBackupDemo(Color cardColor, Color onSurface, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: onSurface.withValues(alpha: 0.06)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFF3B3B).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(LucideIcons.share2,
                color: Color(0xFFFF3B3B), size: 28),
          ),
          const SizedBox(width: 24),
          Icon(LucideIcons.arrowRight,
              color: onSurface.withValues(alpha: 0.3), size: 20),
          const SizedBox(width: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF34C759).withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(LucideIcons.shieldCheck,
                color: Color(0xFF34C759), size: 28),
          ),
        ],
      ),
    );
  }
}
