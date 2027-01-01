import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/services/article_service.dart';
import '../../../core/services/share_intent_service.dart';
import '../../../shared/widgets/ireader_logo_icon.dart';
import '../../../shared/widgets/star_repo_dialog.dart';
import '../../home/presentation/home_screen.dart';
import '../../home/presentation/widgets/home_widgets.dart';
import '../../library/presentation/library_screen.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../stats/presentation/stats_screen.dart';
import 'widgets/floating_nav_bar.dart';

class MainNavigationNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void set(int index) => state = index;
}

final mainNavigationProvider =
    NotifierProvider<MainNavigationNotifier, int>(MainNavigationNotifier.new);

class NavBarVisibilityNotifier extends Notifier<bool> {
  @override
  bool build() => true;
  set show(bool value) {
    if (state != value) state = value;
  }
}

final navBarVisibilityProvider =
    NotifierProvider<NavBarVisibilityNotifier, bool>(
        NavBarVisibilityNotifier.new);

class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  double _scrollAccumulator = 0;
  Timer? _idleRevealTimer;
  StreamSubscription<IncomingSharePayload>? _shareSub;
  bool _checkedTour = false;
  bool _isExtractingArticle = false;
  final _articleService = ArticleService();

  static const double _hideThreshold = 56.0;
  static const Duration _revealAfterStopDelay = Duration(milliseconds: 200);

  @override
  void initState() {
    super.initState();
    ShareIntentService.initialize();
    _shareSub = ShareIntentService.stream.listen(_handleIncomingShare);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final initial = await ShareIntentService.consumeInitialShare();
      if (initial != null && mounted) {
        _handleIncomingShare(initial);
        return;
      }
      _maybeShowTourOnce();
    });
  }

  void _maybeShowTourOnce() {
    if (_checkedTour || !mounted) return;
    _checkedTour = true;
    final settings = ref.read(settingsProvider);
    if (!settings.hasCompletedOnboarding) return;

    if (!settings.hasCompletedTour) {
      context.push('/tour').then((_) {
        if (mounted) _maybeShowStarPromptOnce();
      });
    } else {
      _maybeShowStarPromptOnce();
    }
  }

  void _maybeShowStarPromptOnce() {
    if (!mounted) return;
    final settings = ref.read(settingsProvider);
    if (settings.hasShownStarPrompt) return;
    ref.read(settingsProvider.notifier).completeStarPrompt();
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (mounted) showStarRepoDialog(context);
    });
  }

  Future<void> _handleIncomingShare(IncomingSharePayload payload) async {
    if (!mounted) return;
    if (payload.type == 'file') {
      context.push('/document-viewer', extra: {
        'filePath': payload.value,
        'fileName': payload.fileName,
      });
      return;
    }

    if (payload.type == 'text') {
      final sharedUrl = ArticleService.extractFirstUrl(payload.value);
      if (sharedUrl != null && ArticleService.isStandaloneUrl(payload.value)) {
        setState(() => _isExtractingArticle = true);
        final res = await _articleService.extractResultFromUrl(sharedUrl);
        if (!mounted) return;
        setState(() => _isExtractingArticle = false);

        if (res.isSuccess && res.article != null) {
          final article = res.article!;
          context.push('/preview', extra: {
            'title': article.title,
            'content': article.content,
            'id': null,
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Extracted ${article.wordCount} words (${article.estimatedMinutes} min) from ${article.siteName ?? 'web'}.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.error ?? 'Could not extract article text.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      context.push('/preview', extra: {
        'title': 'Shared Text',
        'content': payload.value,
        'id': null,
      });
    }
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    _idleRevealTimer?.cancel();
    super.dispose();
  }

  void _showNavBarNow() {
    _idleRevealTimer?.cancel();
    _scrollAccumulator = 0;
    ref.read(navBarVisibilityProvider.notifier).show = true;
  }

  void _scheduleRevealAfterStop() {
    _idleRevealTimer?.cancel();
    _idleRevealTimer = Timer(_revealAfterStopDelay, () {
      if (!mounted) return;
      _scrollAccumulator = 0;
      ref.read(navBarVisibilityProvider.notifier).show = true;
    });
  }

  void _handleScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return;

    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta > 0.5) {
        _scrollAccumulator += delta;
        if (_scrollAccumulator > _hideThreshold) {
          ref.read(navBarVisibilityProvider.notifier).show = false;
        }
        _scheduleRevealAfterStop();
      } else if (delta < -0.5) {
        _showNavBarNow();
      }
    } else if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.idle) {
        _scheduleRevealAfterStop();
      } else if (notification.direction == ScrollDirection.forward) {
        _showNavBarNow();
      }
    } else if (notification is ScrollEndNotification) {
      _scheduleRevealAfterStop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(mainNavigationProvider);
    final settings = ref.watch(settingsProvider);
    final isVisible = ref.watch(navBarVisibilityProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    const screens = [
      HomeScreen(),
      LibraryScreen(),
      StatsScreen(),
      SettingsScreen(),
    ];

    final navItems = [
      FloatingNavItem(
        label: 'Home',
        iconBuilder: (color, size, isSelected) => IReaderLogoIcon(
          size: size + 2,
          color: color,
        ),
      ),
      FloatingNavItem(
        label: 'Library',
        iconBuilder: (color, size, isSelected) => Icon(
          LucideIcons.bookOpen,
          color: color,
          size: size,
        ),
      ),
      FloatingNavItem(
        label: 'Stats',
        iconBuilder: (color, size, isSelected) => Icon(
          LucideIcons.barChart2,
          color: color,
          size: size,
        ),
      ),
      FloatingNavItem(
        label: 'Settings',
        iconBuilder: (color, size, isSelected) => Icon(
          LucideIcons.settings,
          color: color,
          size: size,
        ),
      ),
    ];

    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              _handleScrollNotification(notification);
              return false;
            },
            child: IndexedStack(
              index: currentIndex,
              children: screens,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset + 12,
            child: AnimatedSlide(
              offset: isVisible ? Offset.zero : const Offset(0, 1.5),
              duration: const Duration(milliseconds: 220),
              curve: isVisible ? Curves.easeOutCubic : Curves.easeInCubic,
              child: AnimatedOpacity(
                opacity: isVisible ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                child: IgnorePointer(
                  ignoring: !isVisible,
                  child: FloatingNavBar(
                    currentIndex: currentIndex,
                    items: navItems,
                    showLabels: settings.showNavLabels,
                    isDark: isDark,
                    showOledBlack: settings.showOledBlack,
                    onTap: (index) {
                      _showNavBarNow();
                      ref.read(mainNavigationProvider.notifier).set(index);
                    },
                  ),
                ),
              ),
            ),
          ),
          if (_isExtractingArticle)
            const ProcessingOverlay(label: 'EXTRACTING ARTICLE'),
        ],
      ),
    );
  }
}
