import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:red_reader/core/theme/reader_theme.dart';
import 'package:red_reader/features/reader/domain/reader_engine.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/reader/presentation/reader_screen.dart';
import 'package:red_reader/features/reader/presentation/widgets/reader_widgets.dart';
import 'package:red_reader/shared/models/app_settings.dart';

class _SeededReaderController extends ReaderController {
  @override
  ReaderState build() {
    const sample =
        'Understanding this distinction is the key to solving complex probability puzzles and staying focused while reading.';
    final paragraphs = paragraphize(sample);
    final tokens = paragraphs.expand((p) => p.tokens).toList(growable: false);
    return ReaderState(
      sessionId: 'test-session',
      title: 'Test Session',
      content: sample,
      tokens: tokens,
      paragraphs: paragraphs,
      index: 2,
      wpm: 350,
      effectiveWpm: 350,
      isPlaying: false,
      chunkSize: 1,
      mode: ReadingMode.rsvp,
      showContext: true,
    );
  }
}

void main() {
  testWidgets('reader screen renders controls', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: ReaderScreen())),
    );

    // Tap settings button to show the popup which contains the sliders
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(Slider), findsAtLeast(1));
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('tapping outside reader popup only closes popup without playing',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readerProvider.overrideWith(_SeededReaderController.new),
        ],
        child: const MaterialApp(home: ReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Paused RSVP keeps the full context paragraph area visible
    expect(find.byType(ContextWordView), findsAtLeast(5));
    expect(find.text('Replay sentence'), findsOneWidget);

    // Open quick settings popup
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    expect(find.text('AI ACTIONS'), findsOneWidget);

    // Scroll popup list to verify THEME sits above PAPER THEME
    await tester.drag(find.text('AI ACTIONS'), const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(find.text('THEME'), findsOneWidget);
    expect(find.text('PAPER THEME'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('THEME')).dy,
      lessThan(tester.getTopLeft(find.text('PAPER THEME')).dy),
    );

    // Tap on the left side of the player viewport (outside popup)
    await tester.tapAt(const Offset(24, 300));
    await tester.pumpAndSettle();

    // Popup closed, playback did NOT start
    expect(find.text('PAPER THEME'), findsNothing);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
  });

  test('every paper theme preset provides distinct light and dark palettes',
      () {
    for (final preset in ReaderThemePreset.values) {
      final light = ReaderPalette.resolve(
        AppSettings(readerThemePreset: preset.id, themeMode: ThemeMode.light),
        Brightness.light,
      );
      final dark = ReaderPalette.resolve(
        AppSettings(readerThemePreset: preset.id, themeMode: ThemeMode.dark),
        Brightness.dark,
      );
      expect(light.isDark, isFalse, reason: '${preset.id} light mode');
      expect(dark.isDark, isTrue, reason: '${preset.id} dark mode');
      expect(
        light.background,
        isNot(equals(dark.background)),
        reason: '${preset.id} should differ between light and dark',
      );
    }
  });
}
