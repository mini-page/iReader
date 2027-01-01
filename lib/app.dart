import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/theme/app_theme.dart';
import 'shared/widgets/circular_theme_reveal.dart';
import 'features/bookmarks/presentation/bookmark_session_screen.dart';
import 'features/document_viewer/presentation/document_viewer_screen.dart';
import 'features/document_viewer/presentation/documents_explorer_screen.dart';
import 'features/home/presentation/preview_screen.dart';
import 'features/main/presentation/main_scaffold.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'features/reader/presentation/reader_screen.dart';
import 'features/settings/presentation/settings_controller.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/tour/presentation/feature_tour_screen.dart';

CustomTransitionPage<void> _buildSlideZoomFadePage({
  required GoRouterState state,
  required Widget child,
  Duration duration = const Duration(milliseconds: 320),
  Offset beginOffset = const Offset(0, 0.08),
  double beginScale = 0.94,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: duration,
    reverseTransitionDuration: const Duration(milliseconds: 240),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: beginOffset,
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(
              begin: beginScale,
              end: 1.0,
            ).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

CustomTransitionPage<void> _buildSlideFadePage({
  required GoRouterState state,
  required Widget child,
  Duration duration = const Duration(milliseconds: 280),
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: duration,
    reverseTransitionDuration: const Duration(milliseconds: 220),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final _routerProvider = Provider<GoRouter>((ref) {
  final hasOnboarded = ref.read(settingsProvider).hasCompletedOnboarding;
  return GoRouter(
    initialLocation: hasOnboarded ? '/' : '/onboarding',
    routes: [
      GoRoute(
        path: '/splash',
        redirect: (context, state) => hasOnboarded ? '/' : '/onboarding',
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/tour',
        pageBuilder: (context, state) => _buildSlideZoomFadePage(
          state: state,
          child: const FeatureTourScreen(),
        ),
      ),
      GoRoute(
        path: '/',
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 220),
          child: const MainScaffold(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
              ),
              child: child,
            );
          },
        ),
      ),
      GoRoute(
        path: '/documents',
        pageBuilder: (context, state) => _buildSlideFadePage(
          state: state,
          child: const DocumentsExplorerScreen(),
        ),
      ),
      GoRoute(
        path: '/preview',
        pageBuilder: (context, state) {
          final extras = state.extra as Map<String, dynamic>?;
          return _buildSlideZoomFadePage(
            state: state,
            duration: const Duration(milliseconds: 260),
            beginOffset: const Offset(0, 0.05),
            beginScale: 0.96,
            child: PreviewScreen(
              initialTitle: extras?['title'] ?? '',
              initialContent: extras?['content'] ?? '',
            ),
          );
        },
      ),
      GoRoute(
        path: '/document-viewer',
        pageBuilder: (context, state) {
          final extras = state.extra as Map<String, dynamic>?;
          return _buildSlideFadePage(
            state: state,
            child: DocumentViewerScreen(
              filePath: extras?['filePath'] ?? '',
              fileName: extras?['fileName'],
              initialContent: extras?['content'],
            ),
          );
        },
      ),
      GoRoute(
        path: '/reader',
        pageBuilder: (context, state) {
          final extras = state.extra as Map<String, dynamic>?;
          return _buildSlideZoomFadePage(
            state: state,
            child: ReaderScreen(
              heroTag: extras?['heroTag'] as String?,
            ),
          );
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/bookmarks/:sessionId',
        pageBuilder: (context, state) => _buildSlideFadePage(
          state: state,
          child: BookmarkSessionScreen(
            sessionId: state.pathParameters['sessionId']!,
          ),
        ),
      ),
    ],
  );
});

class IReaderApp extends ConsumerWidget {
  const IReaderApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(_routerProvider);

    return MaterialApp.router(
      title: 'iReader: READ FAST, THINK DEEP',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: settings.themeMode,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) => CircularThemeRevealScope(
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
