# MEMORY TRACK — iReader

## PURPOSE
Track all structural changes for rollback and debugging.

---

## FORMAT

### [TIMESTAMP]

ACTION:
- What changed

FILES:
- List of modified files

REASON:
- Why change was needed

IMPACT:
- Expected effect

ROLLBACK:
- Steps to undo

---

## RULES

- Update after EVERY change
- No skipped entries
- Keep concise

---

## ENTRIES

### [2026-10-28 11:20]

ACTION:
Full codebase indexing and architectural knowledge graph generation.

FILES:
- graphify-out/graph.json (CREATED)
- graphify-out/GRAPH_REPORT.md (CREATED)
- graphify-out/index.html (CREATED)
- .codebase-memory/graph.db.zst (CREATED)

REASON:
Map full system relationships, AST dependencies, god nodes, and community clusters across the project using codebase-memory-mcp and graphify.

IMPACT:
Complete queryable architectural graph with 1,703 codebase MCP nodes and 1,096 Graphify graph nodes across 71 distinct communities. Interactive visual report generated at graphify-out/index.html.

ROLLBACK:
Remove generated graphify-out/ directory and .codebase-memory/ index.

---


ACTION:
Massive overhaul and unification of the Reader UI.

FILES:
- lib/features/reader/presentation/reader_screen.dart
- lib/features/reader/presentation/reader_controller.dart
- lib/features/reader/presentation/widgets/reader_layout.dart
- lib/features/reader/presentation/widgets/reader_engine.dart (CREATED)
- lib/features/reader/presentation/widgets/quick_settings_popup.dart (REDESIGNED)
- lib/features/reader/presentation/widgets/rsvp_view.dart (REMOVED)
- lib/features/reader/presentation/widgets/scroll_mode_view.dart (REMOVED)

REASON:
Streamline user experience by centralizing AI actions and modes into a unified hub, simplifying navigation, and providing modern, high-utility controls (fat progress bar, toggleable context).

IMPACT:
Significantly reduced UI friction. Unified high-performance engine for RSVP and Scroll modes. Professional, high-contrast aesthetic with intuitive interactive seeking.

ROLLBACK:
Revert Reader feature directory to previous state via git.



---

### [2026-10-29 19:05]

ACTION:
1. Fixed Reader invisibility bug on Light/System theme: Removed hardcoded `Colors.white` across `ReaderEngineView`, `ContextWordView`, and `ReaderBottomControls`. Dynamically supplied adaptive `onSurface` theme contrast (`isDark ? Colors.white : Colors.black`) so text, tokens, indicators, and controls are deeply legible and high contrast on any background.
2. Restored proper Reader layout stability: Added `fit: StackFit.expand` in `ReaderScreen` so the viewport Column takes the full screen height; `ReaderAppBar` is pinned at top, `ReaderBottomControls` pinned at bottom, and `ReaderEngineView` occupies the entire middle area without collapsing.
3. Enhanced highlighted context word badge in paragraph view with solid high-contrast crimson badge (`Color(0xFFFF3B3B)`) with white text and glowing subtle shadow, exactly matching the reference design.
4. Styled Play/Pause button for optimal contrast in both Dark (clean white circle with black icon) and Light (crimson circle with white icon) modes.
5. Added LRC and lyric timestamp sanitation in `sanitizeText` to strip `[00:12.34]` timestamps and metadata brackets `[ar: ...]`, `[ti: ...]`, guaranteeing clean lyric speed-reading without noisy tokens.
6. Verified static analysis with 0 errors/warnings (`flutter analyze`) and all tests passing (`flutter test`).

FILES:
- lib/features/reader/domain/reader_engine.dart
- lib/features/reader/presentation/widgets/reader_widgets.dart
- lib/features/reader/presentation/widgets/reader_layout.dart
- lib/features/reader/presentation/widgets/reader_engine.dart
- lib/features/reader/presentation/reader_screen.dart

REASON:
Fix reader invisibility and layout collapse seen in `1000039284.png`, restore high-contrast RSVP focal chamber, and clean LRC lyric documents.

IMPACT:
Crystal clear reader viewport in both light and dark themes, stable layout with controls pinned to bottom, clean lyric parsing, and zero layout instability.

ROLLBACK:
Revert the above files using git.

ACTION:
1. Fixed Reader RangeError crash by strictly clamping token indexing across ReaderController (`current`, `loadText`, `loadSession`, `seekTo`, `jumpToIndex`, `_onTick`).
2. Integrated native visual PDF viewing (`syncfusion_flutter_pdfviewer`) so PDF documents (forms, admit cards, books) render visually with pages, zoom, and scrolling without blank screens.
3. Streamlined Document Viewer header: removed overflowing buttons, combined all tools into a single Sparkle Action button that opens a comprehensive "Document & AI Studio" modal sheet with font sizing, stats, save .txt, and Gemini AI transformations.
4. Transformed Documents Explorer sorting menu to a smooth, rounded card matching the Library screen's sorting popup.
5. Resolved AndroidX compatibility dependencies and successfully installed the verified debug APK onto the connected device.

FILES:
- lib/features/reader/presentation/reader_controller.dart
- lib/features/reader/presentation/widgets/reader_layout.dart
- lib/features/document_viewer/presentation/document_viewer_screen.dart
- lib/features/document_viewer/presentation/documents_explorer_screen.dart
- lib/core/services/ai_service.dart
- pubspec.yaml
- android/build.gradle.kts
- android/app/build.gradle.kts

REASON:
Fix reader crash (`RangeError: Not in inclusive range 0..339: 398`), resolve blank PDF viewing for complex/scanned documents, fix 58px header overflow, elevate UI to smooth rounded design, and empower users with unified document & AI controls.

IMPACT:
Zero reader crashes, visual PDF support with pinch-zoom, clean non-overflowing header, smooth sorting experience, and instant speed reading / AI transformations directly on device.

ROLLBACK:
Revert the above files using git.

---

### [2026-12-28 11:15]

ACTION:
Executed all 3 phases of the reliability audit plan (`reliability-audit-plan.md`):
1. Reader stability (Phase 1):
   - Switched `ReaderController.build()` from `ref.watch(settingsProvider)` to `ref.read(settingsProvider)` so changing settings no longer wipes out the active reading session.
   - Registered `ref.onDispose` in `ReaderController` to cancel `_timer` and stop `_tts`.
   - Fixed `pause()`/`_onTick()` async race: cancel timer, snapshot/reset session counters, and set `isPlaying: false` synchronously before awaiting TTS stop, stats save, and `_persist()`.
   - Guarded TTS error handler and stopped TTS unconditionally on pause.
   - Removed duplicate `settingsCtrl.update(...)` call in `QuickSettingsPopup` chunk size toggle.
   - Fixed fat progress bar scrub math in `ReaderBottomControls` using `LayoutBuilder` and added `onTapDown` tap-to-seek.
2. File importing & viewing reliability (Phase 2):
   - Handled `.epub` cleanly in `DocumentViewerScreen` with an explicit unsupported-format message instead of crashing on binary UTF-8 decode; removed `epub` from `FilePicker` `allowedExtensions`.
   - Moved PDF text extraction (`PdfDocument`/`PdfTextExtractor`) into `Isolate.run(...)` with differentiated password-protected vs generic extraction notes.
   - Added Latin-1 decode fallback for non-UTF8 text files in `DocumentViewerScreen`.
   - Moved `DocumentScannerService.scanDeviceDocuments()` into `Isolate.run(...)`, avoided redundant root traversal, and required a valid filename extension.
   - Hardened `ArticleService` with `http`/`https` URL validation, 15s timeout, empty-content detection, and typed `ArticleExtractionResult`.
   - Handled null file paths from `FilePicker` with a snackbar and added `mounted` guards around post-`await` `setState` calls in `DocumentViewerScreen` and `DocumentsExplorerScreen`.
3. Playback polish & edge cases (Phase 3):
   - Replaced hardcoded auto-scroll math (`wordsPerLine = 8`, `lineHeight = 44`) in `ReaderScreen` with throttled `Scrollable.ensureVisible` keyed to the active paragraph in `ReaderEngineView`.
   - Clamped `_currentEffectiveWpm` down when lowering target `wpm` in `setWpm()`, replaced `% 30 == 0` with `_nextRampAt`, and computed chunk delay across all tokens in the active chunk.
   - Switched theme checks in Reader and Document Viewer screens from `settings.themeMode == ThemeMode.dark` to `Theme.of(context).brightness == Brightness.dark` for `ThemeMode.system` support.
   - Narrowed LRC metadata regex in `sanitizeText` to known LRC tags so bracketed notes are preserved.

FILES:
- lib/features/reader/presentation/reader_controller.dart
- lib/features/reader/presentation/reader_screen.dart
- lib/features/reader/presentation/widgets/reader_engine.dart
- lib/features/reader/presentation/widgets/reader_layout.dart
- lib/features/reader/presentation/widgets/quick_settings_popup.dart
- lib/features/reader/domain/reader_engine.dart
- lib/core/services/article_service.dart
- lib/core/services/document_scanner_service.dart
- lib/features/document_viewer/presentation/document_viewer_screen.dart
- lib/features/document_viewer/presentation/documents_explorer_screen.dart
- MEMORY.md

REASON:
Fix intermittent reader playback resets, async races, inaccurate seeking/auto-scroll, UI-thread freezes during PDF/storage scanning, EPUB crashes, and swallowed import errors.

IMPACT:
Stable reader state across settings updates, smooth non-blocking document viewing and scanning, accurate progress scrubbing/auto-scroll, and clear user-facing errors.

ROLLBACK:
Revert the listed files via git.

---

### [2026-12-30 09:24]

ACTION:
Fixed Android build & test blockers and built verified debug APK (`build/app/outputs/flutter-apk/app-debug.apk`):
- Restored missing tracked image assets from git (`app_icon.png`, `shalu.jpg`, `galley/Lovey_0.jpg`–`Lovey_7.jpg`, `transparent_white_icon.png`, `transparent_black_icon.png`).
- Reverted `permission_handler` in `pubspec.yaml` from `^13.1.1` to `^11.3.1` (resolving `permission_handler_android 12.1.0`) to avoid Android 17 API compile errors (`CINNAMON_BUN`, `ACCESS_LOCAL_NETWORK`).
- Set `compileSdk = 35` in `android/app/build.gradle.kts` and clamped non-`:app` library subprojects to `compileSdk = 35` in `android/build.gradle.kts` (`afterEvaluate`) because local `android-36/android.jar` is missing while `android-35/android.jar` is installed.
- Verified `flutter test` (`5/5` passed) and `flutter build apk --debug` (`√ Built build\app\outputs\flutter-apk\app-debug.apk`).

FILES:
- pubspec.yaml
- pubspec.lock
- android/app/build.gradle.kts
- android/build.gradle.kts
- MEMORY.md

REASON:
Unblock tests and debug APK build after dependency bump and local SDK/cache corruption.

IMPACT:
All unit/widget tests pass and debug APK builds cleanly.

ROLLBACK:
Revert the listed files via git.

---

### [2026-12-30 09:38]

ACTION:
Fixed two layout bugs caught in device screenshots:
1. Reader viewport collapse / blank screen (`RsvpWordDisplay`):
   - Removed the `FittedBox` wrapping a `Row` containing `Expanded` children in `_buildSingleWordDisplay` (`lib/features/reader/presentation/widgets/reader_widgets.dart`), which threw an unbounded-width `RenderFlex` exception and collapsed `ReaderEngineView` to height 0 (stacking bottom controls on top of the app bar).
   - Replaced it with `SizedBox(width: double.infinity, child: Row(...))` so `Expanded` receives exact bounded width while keeping the ORP character centered at 50%.
2. Home action card bottom overflow:
   - Tightened padding/spacing and added `maxLines`/`TextOverflow.ellipsis` in `HomeActionCard` (`lib/features/home/presentation/widgets/home_widgets.dart`) so 2-line titles like "Search via AI" never overflow.

FILES:
- lib/features/reader/presentation/widgets/reader_widgets.dart
- lib/features/home/presentation/widgets/home_widgets.dart
- MEMORY.md

REASON:
Fix Reader screen rendering crash and Home screen 3rd action card overflow observed on device `100.116.12.243:5555`.

IMPACT:
Reader screen renders full context viewport + centered ORP RSVP focal chamber + bottom controls cleanly; Home action cards fit without overflow.

ROLLBACK:
Revert the above files via git.
