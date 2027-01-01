import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/services/app_config_service.dart';
import '../../../core/services/document_scanner_service.dart';
import '../../settings/presentation/settings_controller.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _permissionGranted = false;

  Future<void> _requestStoragePermission() async {
    final granted = await DocumentScannerService.requestStoragePermission();
    if (mounted) {
      setState(() => _permissionGranted = granted);
      if (granted) {
        await ref.read(settingsProvider.notifier).update(
              ref
                  .read(settingsProvider)
                  .copyWith(useInAppDocumentBrowser: true),
            );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Storage access granted! In-app scanner enabled.'),
            backgroundColor: Color(0xFF34C759),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _onFinish() {
    ref.read(settingsProvider.notifier).completeOnboarding();
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final buildConfig =
        ref.watch(appBuildConfigProvider).value ?? AppBuildConfig.fallback;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;

    final pages = [
      OnboardingData(
        title: 'Read at the\nspeed of\nthought.',
        subtitle: '01 — CONCEPT',
        description:
            'iReader flashes one word at a time, exactly where your eyes already focus. No scrolling. No saccades.',
      ),
      OnboardingData(
        title: 'Lock onto\nthe focal point.',
        subtitle: '02 — THE RED LETTER',
        description:
            'Each word is anchored by a single colored letter — the Optimal Recognition Point. Keep your eyes still. Let the words come to you.',
      ),
      OnboardingData(
        title: 'Your pace.\nYour\nthroughput.',
        subtitle: '03 — CONTROL',
        description:
            'Drag to set WPM. Pause anytime to peek at context. From 100 to 1200 words per minute.',
      ),
      buildConfig.allowFullScan
          ? OnboardingData(
              title: 'Zero bloat.\nYour files,\nyour choice.',
              subtitle: '04 — PRIVATE FILE ACCESS',
              description:
                  'Open PDF, EPUB, DOCX, ODT, PPTX, FB2, MD, SRT, or share web links straight into iReader. Optional full-device scanner is OFF by default — enable anytime in Settings.',
              isPermissionStep: true,
            )
          : OnboardingData(
              title: 'Private by\ndefault.\nZero permissions.',
              subtitle: '04 — PRIVATE FILE ACCESS',
              description:
                  'Open PDF, EPUB, DOCX, ODT, PPTX, FB2, MD, SRT, or share web links directly into iReader using the system picker — no storage permissions required. You can also link folders in Settings.',
            ),
    ];

    return Scaffold(
      backgroundColor: isDark
          ? (settings.showOledBlack ? Colors.black : const Color(0xFF121212))
          : const Color(0xFFF6F6F6),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Padding(
                padding: const EdgeInsets.only(left: 8.0),
                child: Image.asset(
                  isDark
                      ? 'assets/images/transparent_white_icon.png'
                      : 'assets/images/transparent_black_icon.png',
                  width: 24,
                  height: 24,
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: pages.length,
                onPageChanged: (idx) => setState(() => _currentPage = idx),
                itemBuilder: (context, idx) =>
                    _buildPage(pages[idx], onSurface),
              ),
            ),
            _buildFooter(onSurface, pages.length),
          ],
        ),
      ),
    );
  }

  Widget _buildPage(OnboardingData data, Color onSurface) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data.subtitle,
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.3),
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            data.title,
            style: TextStyle(
              color: onSurface,
              fontSize: 44,
              fontWeight: FontWeight.w900,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            data.description,
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.6),
              fontSize: 17,
              height: 1.5,
            ),
          ),
          if (data.isPermissionStep) ...[
            const SizedBox(height: 36),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: _permissionGranted
                      ? const Color(0xFF34C759)
                      : const Color(0xFFFF3B3B),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              icon: Icon(
                _permissionGranted
                    ? Icons.check_circle_rounded
                    : LucideIcons.shieldCheck,
                color: _permissionGranted
                    ? const Color(0xFF34C759)
                    : const Color(0xFFFF3B3B),
                size: 20,
              ),
              label: Text(
                _permissionGranted
                    ? 'In-App Scanner Enabled'
                    : 'Enable Optional In-App Scanner',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: _permissionGranted
                      ? const Color(0xFF34C759)
                      : const Color(0xFFFF3B3B),
                ),
              ),
              onPressed: _permissionGranted ? null : _requestStoragePermission,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFooter(Color onSurface, int count) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: List.generate(count, (index) {
                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    height: 4,
                    width: index == _currentPage ? 24 : 8,
                    decoration: BoxDecoration(
                      color: index == _currentPage
                          ? const Color(0xFFFF3B3B)
                          : onSurface.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 32),
              TextButton(
                onPressed: _onFinish,
                child: Text(
                  'Skip',
                  style: TextStyle(
                    color: onSurface.withValues(alpha: 0.4),
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          GestureDetector(
            onTap: () {
              if (_currentPage < count - 1) {
                _pageController.nextPage(
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeInOut,
                );
              } else {
                _onFinish();
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
              decoration: BoxDecoration(
                color: const Color(0xFFFF3B3B),
                borderRadius: BorderRadius.circular(32),
              ),
              child: Text(
                _currentPage == count - 1 ? 'Get Started' : 'Next',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OnboardingData {
  final String title;
  final String subtitle;
  final String description;
  final bool isPermissionStep;

  OnboardingData({
    required this.title,
    required this.subtitle,
    required this.description,
    this.isPermissionStep = false,
  });
}
