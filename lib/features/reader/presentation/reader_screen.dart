import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:red_reader/core/services/ai_service.dart';
import 'package:red_reader/core/theme/reader_theme.dart';
import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/reader/presentation/widgets/quick_settings_popup.dart';
import 'package:red_reader/features/reader/presentation/widgets/reader_engine.dart';
import 'package:red_reader/features/reader/presentation/widgets/reader_layout.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/shared/widgets/ai_key_required_dialog.dart';
import 'package:red_reader/shared/widgets/app_ui_helpers.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  final String? heroTag;

  const ReaderScreen({super.key, this.heroTag});

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  static const MethodChannel _hardwareKeysChannel =
      MethodChannel('com.ireader.app/hardware_keys');

  late final ReaderController _readerController;
  late final AppLifecycleListener _lifecycleListener;

  bool _showSettingsPopup = false;
  bool _volumeKeysActive = false;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _activeParagraphKey = GlobalKey();
  int _lastScrolledParagraph = -1;
  DateTime? _lastAutoScrollAt;
  String? _gestureHint;
  Timer? _gestureHintTimer;

  @override
  void initState() {
    super.initState();
    _readerController = ref.read(readerProvider.notifier);

    _lifecycleListener = AppLifecycleListener(
      onPause: _onBackgrounded,
      onInactive: _onBackgrounded,
      onDetach: _onBackgrounded,
      onResume: _onResumed,
    );

    _hardwareKeysChannel.setMethodCallHandler(_handleHardwareKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncVolumeKeys(ref.read(settingsProvider).volumeKeyStepping);
    });
  }

  void _onBackgrounded() {
    _syncVolumeKeys(false);
    if (_readerController.isCurrentlyPlaying) {
      unawaited(_readerController.pause());
    }
  }

  void _onResumed() {
    if (!mounted) return;
    _syncVolumeKeys(ref.read(settingsProvider).volumeKeyStepping);
  }

  Future<void> _syncVolumeKeys(bool enabled) async {
    if (_volumeKeysActive == enabled) return;
    _volumeKeysActive = enabled;
    try {
      await _hardwareKeysChannel
          .invokeMethod('setEnabled', {'enabled': enabled});
    } catch (_) {
      // Ignored on platforms without hardware key handler.
    }
  }

  Future<dynamic> _handleHardwareKey(MethodCall call) async {
    if (call.method != 'onVolumeKey' || !mounted) return null;
    final args = call.arguments as Map<dynamic, dynamic>?;
    final dir = args?['direction']?.toString();
    final isUp = dir == 'up';
    final wasPlaying = ref.read(readerProvider).isPlaying;

    _readerController.stepByChunk(isUp ? 1 : -1);
    AppHaptics.select();

    if (wasPlaying) {
      _showGestureHint('${ref.read(readerProvider).wpm} WPM');
    } else {
      _showGestureHint(isUp ? 'Next chunk »' : '« Prev chunk');
    }
    return null;
  }

  void _showGestureHint(String label) {
    _gestureHintTimer?.cancel();
    setState(() => _gestureHint = label);
    _gestureHintTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _gestureHint = null);
    });
  }

  void _toggleSettings() {
    AppHaptics.select();
    setState(() {
      _showSettingsPopup = !_showSettingsPopup;
    });
  }

  @override
  void dispose() {
    _gestureHintTimer?.cancel();
    _lifecycleListener.dispose();
    _hardwareKeysChannel.setMethodCallHandler(null);
    unawaited(_syncVolumeKeys(false));
    if (_readerController.isCurrentlyPlaying) {
      Future.microtask(() {
        try {
          _readerController.pause();
        } catch (_) {}
      });
    }
    _scrollController.dispose();
    super.dispose();
  }

  void _showThemedSnackBar(
    String message,
    ReaderPalette palette, {
    bool isError = false,
  }) {
    if (!mounted) return;
    AppToast.show(
      context,
      message,
      isError: isError,
      accent: palette.accent,
    );
  }

  Future<void> _runTransform(
    Future<String> Function(AIProvider p) action,
    ReaderPalette palette,
  ) async {
    var error = await _readerController.transform(action);
    if (error == ReaderController.aiKeyRequiredSentinel && mounted) {
      final saved =
          await showAiKeyRequiredDialog(context, accent: palette.accent);
      if (!saved || !mounted) return;
      error = await _readerController.transform(action);
    }
    if (error != null &&
        error != ReaderController.aiKeyRequiredSentinel &&
        mounted) {
      _showThemedSnackBar(error, palette, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(readerProvider.select((s) => (
          isPlaying: s.isPlaying,
          mode: s.mode,
          isLoadingAI: s.isLoadingAI,
        )));
    final settings = ref.watch(settingsProvider);
    final palette = ReaderPalette.resolve(
      settings,
      MediaQuery.platformBrightnessOf(context),
    );
    final isPlaying = view.isPlaying;

    ref.listen<ReaderState>(readerProvider, (previous, next) {
      if (previous?.sessionId != next.sessionId) {
        _lastScrolledParagraph = -1;
        _lastAutoScrollAt = null;
      }
      if (previous?.isCompleted != true && next.isCompleted) {
        _showCompletionDialog(next, palette);
      }
      if (next.currentParagraphIndex != previous?.currentParagraphIndex ||
          next.index != previous?.index) {
        _scrollToCurrentParagraph(next.currentParagraphIndex);
      }
    });

    ref.listen<bool>(
      settingsProvider.select((s) => s.volumeKeyStepping),
      (prev, next) => _syncVolumeKeys(next),
    );

    final topSafe = MediaQuery.paddingOf(context).top;

    return PopScope(
      canPop: !_showSettingsPopup,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showSettingsPopup) {
          setState(() => _showSettingsPopup = false);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Scaffold(
            backgroundColor: palette.background,
            body: SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Column(
              children: [
                // Top Bar
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity:
                      (isPlaying && view.mode == ReadingMode.rsvp) ? 0.0 : 1.0,
                  child: IgnorePointer(
                    ignoring: isPlaying && view.mode == ReadingMode.rsvp,
                    child: ReaderAppBar(
                      onToggleSettings: _toggleSettings,
                      isSettingsOpen: _showSettingsPopup,
                      heroTag: widget.heroTag,
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return GestureDetector(
                        onTap: () {
                          AppHaptics.tap();
                          if (isPlaying) {
                            _readerController.pause();
                          } else {
                            if (_showSettingsPopup) {
                              setState(() => _showSettingsPopup = false);
                            } else {
                              _readerController.play();
                            }
                          }
                        },
                        onDoubleTapDown: (details) {
                          final width = constraints.maxWidth;
                          final dx = details.localPosition.dx;
                          if (dx < width * 0.35) {
                            AppHaptics.select();
                            _readerController.skipWords(-15);
                            _showGestureHint('« -15 words');
                          } else if (dx > width * 0.65) {
                            AppHaptics.select();
                            _readerController.skipWords(15);
                            _showGestureHint('+15 words »');
                          }
                        },
                        onHorizontalDragEnd: (details) {
                          final v = details.primaryVelocity ?? 0;
                          if (v < -350) {
                            AppHaptics.select();
                            _readerController.nextParagraph();
                            _showGestureHint('Next paragraph »');
                          } else if (v > 350) {
                            AppHaptics.select();
                            _readerController.previousParagraph();
                            _showGestureHint('« Prev paragraph');
                          }
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Stack(
                          children: [
                            RepaintBoundary(
                              child: ReaderEngineView(
                                scrollController: _scrollController,
                                activeParagraphKey: _activeParagraphKey,
                                fontSize: settings.fontSize,
                                orpColor: palette.accent,
                                fontFamily: settings.fontFamily,
                                palette: palette,
                              ),
                            ),
                            if (view.mode == ReadingMode.scroll &&
                                settings.readingRuler)
                              _ReadingRulerOverlay(palette: palette),
                            if (_gestureHint != null)
                              Positioned(
                                top: 18,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: IgnorePointer(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: palette.accent
                                            .withValues(alpha: 0.94),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        _gestureHint!,
                                        style: TextStyle(
                                          color: palette.onAccent,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                  // Bottom Controls
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 300),
                    opacity: (isPlaying && view.mode == ReadingMode.rsvp)
                        ? 0.0
                        : 1.0,
                    child: IgnorePointer(
                      ignoring: isPlaying && view.mode == ReadingMode.rsvp,
                      child: const ReaderBottomControls(),
                    ),
                  ),
                ],
              ),

              if (view.isLoadingAI)
                Container(
                  color: Colors.black.withValues(alpha: 0.8),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          color: palette.accent,
                          strokeWidth: 4,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'AI IS THINKING...',
                          style: GoogleFonts.lexend(
                            color: palette.accent,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Transforming your reading experience',
                          style: TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),

          // Full-screen tap-absorbing barrier: tapping ANYWHERE outside the
          // popup ONLY dismisses it without starting/pausing/seeking.
          if (_showSettingsPopup && !isPlaying) ...[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  AppHaptics.tap();
                  setState(() => _showSettingsPopup = false);
                },
                child: Container(
                  color: Colors.black.withValues(
                    alpha: palette.isDark ? 0.22 : 0.10,
                  ),
                ),
              ),
            ),
            Positioned(
              top: topSafe + 68,
              right: 16,
              child: Material(
                type: MaterialType.transparency,
                child: QuickSettingsPopup(
                  onClose: () {
                    if (mounted) setState(() => _showSettingsPopup = false);
                  },
                  onRunTransform: (action) => _runTransform(action, palette),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _scrollToCurrentParagraph(int paragraphIndex) {
    if (!_scrollController.hasClients) return;
    if (paragraphIndex == _lastScrolledParagraph) return;

    final now = DateTime.now();
    if (_lastAutoScrollAt != null &&
        now.difference(_lastAutoScrollAt!) < const Duration(milliseconds: 220)) {
      return;
    }

    _lastScrolledParagraph = paragraphIndex;
    _lastAutoScrollAt = now;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _activeParagraphKey.currentContext;
      if (!mounted || ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.35,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _showCompletionDialog(ReaderState state, ReaderPalette palette) {
    final totalWords = state.tokens.length;
    final normalTimeMins = totalWords / 250;
    final yourTimeMins = totalWords / state.wpm;
    final savedMins = (normalTimeMins - yourTimeMins).clamp(0, double.infinity);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Session Complete!',
          style: TextStyle(
            color: palette.text,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.emoji_events_rounded,
              color: palette.accent,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              'You read $totalWords words at ${state.wpm} WPM.',
              style: TextStyle(color: palette.text.withValues(alpha: 0.78)),
            ),
            const SizedBox(height: 8),
            Text(
              'Time saved vs average: ${savedMins.toStringAsFixed(1)} mins!',
              style: TextStyle(
                color: palette.accent,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: palette.onAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.pop(context); // close dialog
              context.pop(); // exit reader
            },
            child: const Text('Awesome'),
          ),
        ],
      ),
    );
  }
}

class _ReadingRulerOverlay extends StatelessWidget {
  final ReaderPalette palette;

  const _ReadingRulerOverlay({required this.palette});

  @override
  Widget build(BuildContext context) {
    final dimColor = palette.background.withValues(
      alpha: palette.isDark ? 0.52 : 0.48,
    );
    final hairlineColor = palette.accent.withValues(alpha: 0.34);

    return Positioned.fill(
      child: IgnorePointer(
        child: Column(
          children: [
            Expanded(
              flex: 31,
              child: ColoredBox(color: dimColor, child: const SizedBox.expand()),
            ),
            Container(
              height: 58,
              width: double.infinity,
              decoration: BoxDecoration(
                color: palette.accent.withValues(alpha: 0.045),
                border: Border(
                  top: BorderSide(color: hairlineColor, width: 1),
                  bottom: BorderSide(color: hairlineColor, width: 1),
                ),
              ),
            ),
            Expanded(
              flex: 60,
              child: ColoredBox(color: dimColor, child: const SizedBox.expand()),
            ),
          ],
        ),
      ),
    );
  }
}
