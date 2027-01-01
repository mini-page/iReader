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

---

### [2026-12-31 18:35]

ACTION:
Implemented iReader v0.2 polish & performance pass:
1. Fast launch & skeleton handoff:
   - Added theme-matched Android launch backgrounds (`values/colors.xml`, `values-night/colors.xml`, `drawable/launch_background.xml`, `drawable-v21/launch_background.xml`) to eliminate the white-to-dark first flash.
   - Added `SettingsController.ensureLoaded()` and pre-warmed settings/sessions in `main.dart`.
   - Tightened `SplashScreen` animation from 2500ms down to ~520ms and switched `SplashScreen`, `HomeScreen`, and `LibraryScreen` to `Theme.of(context).brightness == Brightness.dark`.
   - Replaced blocking `CircularProgressIndicator` states in `HomeScreen`, `LibraryScreen`, and `DocumentsExplorerScreen` with conditional `SkeletonCard`/`SkeletonList` placeholders.
2. Adaptive monochrome app logo:
   - Created `IReaderLogoIcon` (`lib/shared/widgets/ireader_logo_icon.dart`) tinting `transparent_white_icon.png` with `ColorFilter.mode(..., BlendMode.srcIn)` so it adapts to any theme/color.
   - Replaced the Home tab icon with `IReaderLogoIcon` and reused it on `SplashScreen`.
3. Floating pill bottom nav bar + gliding indicator:
   - Created `FloatingNavBar` (`lib/features/main/presentation/widgets/floating_nav_bar.dart`) with a single gliding active capsule wrapping icon + label, plus horizontal drag-to-scrub with selection haptics.
   - Switched `MainScaffold` to `extendBody: true` with `AnimatedSlide` + `AnimatedOpacity` (zero layout reflow), hiding on downward scroll past 64px, revealing immediately on upward scroll, and auto-revealing 200ms after scrolling stops.
4. Shared-element transitions & route choreography:
   - Added custom `slide + zoom + fade` transition for `/reader` and `/preview`, and `slide + fade` for `/document-viewer`, `/documents`, and `/bookmarks/:sessionId` in `lib/app.dart`.
   - Added uniquely scoped `Hero` tags for Recents (`session_title_recent_<id>`) and Library (`session_title_library_<id>`) flying smoothly into `ReaderAppBar`.
5. Haptics & micro-interactions:
   - Added `AppHaptics` (`lib/core/utils/app_haptics.dart`) and `PressableScale` (`lib/shared/widgets/pressable_scale.dart`).
   - Wired tactile feedback into nav tabs, Home/Library cards, sort/delete actions, Reader play/pause & settings toggle, and wrapped `ReaderEngineView` in a `RepaintBoundary`.
6. Document viewer, PDF & EPUB engine upgrades:
   - Added pure-Dart isolate `EpubParserService` (`lib/core/services/epub_parser_service.dart`) using already-locked `archive: ^3.6.1` + `html: ^0.15.4`, with chapter switcher sheet and RSVP support.
   - Switched PDF viewer to render-first (`SfPdfViewer.file` immediately) with lazy background isolate text extraction.
   - Virtualized non-PDF and EPUB text rendering using `SelectionArea` + paragraph `ListView.builder`.
   - Moved `docxToText` and `sanitizeText` off the UI isolate; re-enabled `'epub'` in `FilePicker`.

FILES:
- android/app/src/main/res/values/colors.xml (CREATED)
- android/app/src/main/res/values-night/colors.xml (CREATED)
- android/app/src/main/res/drawable/launch_background.xml
- android/app/src/main/res/drawable-v21/launch_background.xml
- pubspec.yaml
- lib/main.dart
- lib/app.dart
- lib/core/utils/app_haptics.dart (CREATED)
- lib/core/services/epub_parser_service.dart (CREATED)
- lib/shared/widgets/ireader_logo_icon.dart (CREATED)
- lib/shared/widgets/pressable_scale.dart (CREATED)
- lib/features/settings/presentation/settings_controller.dart
- lib/features/splash/presentation/splash_screen.dart
- lib/features/main/presentation/widgets/floating_nav_bar.dart (CREATED)
- lib/features/main/presentation/main_scaffold.dart
- lib/features/home/presentation/home_screen.dart
- lib/features/home/presentation/widgets/home_widgets.dart
- lib/features/library/presentation/library_screen.dart
- lib/features/reader/presentation/reader_screen.dart
- lib/features/reader/presentation/widgets/reader_layout.dart
- lib/features/document_viewer/presentation/document_viewer_screen.dart
- lib/features/document_viewer/presentation/documents_explorer_screen.dart
- memory.md

REASON:
Deliver faster perceived launch, modern floating pill navigation, adaptive branding, smooth native-feeling transitions/haptics, faster PDF/text rendering, and built-in EPUB ebook support.

IMPACT:
Zero double-flash cold start, smooth gliding pill nav with 200ms idle reveal, adaptive logo mark, tactile micro-interactions, instant PDF viewing, smooth long-book scrolling, and native EPUB chapter reading.

ROLLBACK:
Revert the listed files via git.

---

### [2026-12-31 19:02]

ACTION:
Applied device-testing UX polish items and switched to AOT release build:
- Replaced back-arrow icons with chevron-left (`Icons.chevron_left_rounded` / `LucideIcons.chevronLeft`) across `ReaderAppBar`, `DocumentViewerScreen`, `PreviewScreen`, and `BookmarkSessionScreen`.
- Hardened floating nav bar scroll reveal in `MainScaffold` with `UserScrollNotification` (`ScrollDirection.idle` / `forward`) + `ScrollEndNotification` and a reliable 200ms idle reveal timer.
- Added consistent extra bottom padding (`padding.bottom + 124/110`) across `HomeScreen`, `LibraryScreen`, `StatsScreen`, and `SettingsScreen` (plus `Theme.of(context).brightness == Brightness.dark` fix in `SettingsScreen`).
- Moved `ExpandableFab` into `LibraryScreen`'s `Stack` so it tracks `navBarVisibilityProvider` cleanly above the floating nav bar, adds a smooth faded dark scrim backdrop when expanded, and uses taller, clearer action pills.
- Sped up `SplashScreen` animation to 240ms fade+slide+scale with navigation at 300ms.

FILES:
- lib/features/bookmarks/presentation/bookmark_session_screen.dart
- lib/features/document_viewer/presentation/document_viewer_screen.dart
- lib/features/home/presentation/preview_screen.dart
- lib/features/reader/presentation/widgets/reader_layout.dart
- lib/features/main/presentation/main_scaffold.dart
- lib/features/home/presentation/home_screen.dart
- lib/features/stats/presentation/stats_screen.dart
- lib/features/settings/presentation/settings_screen.dart
- lib/shared/widgets/expandable_fab.dart
- lib/features/library/presentation/library_screen.dart
- lib/features/splash/presentation/splash_screen.dart
- memory.md

REASON:
Refine device feel based on real-device testing and prepare AOT release APK installed in-place.

IMPACT:
Consistent chevron navigation, reliable nav bar auto-reveal on scroll stop, zero content hidden behind nav bar, focused Library FAB stack above nav bar, and faster splash animation.

ROLLBACK:
Revert the listed files via git.

---

### [2026-12-31 21:00]

ACTION:
Implemented v0.3 power-reader features and interactive guided tour:
1. Bionic reading mode:
   - Added `AppSettings.bionicReading` and `AppSettings.hasCompletedTour` (`SharedPreferences` persisted).
   - Created `lib/shared/widgets/bionic_text.dart` (`bionicWordSpan`, `BionicParagraphText`).
   - Added Bionic Reading toggles in `QuickSettingsPopup` and `SettingsScreen`, and rendered Bionic fixation points in `ContextWordView` and `DocumentViewerScreen`.
2. Long-press Define & smart ramp-back resume:
   - Created `lib/features/reader/presentation/widgets/word_define_sheet.dart` using existing `wordLookupProvider`, `wordTranslationProvider`, and `aiServiceProvider`.
   - Added `ReaderController.resumeWithRampBack(rewindWords: 4)` and wired long-press auto-pause/define/smart-resume in `ReaderEngineView` (context words + central RSVP focal word).
3. Reader focus controls:
   - Added double-tap left/right edge (±15 words) and horizontal swipe left/right (next/prev paragraph) with transient feedback pill and haptics in `ReaderScreen`.
4. EPUB polish:
   - Created `lib/core/services/epub_progress_service.dart` to persist chapter index & scroll offset per EPUB file.
   - Added Current Chapter vs Full Book selector when launching RSVP from multi-chapter EPUBs in `DocumentViewerScreen`.
5. Smart automatic local backup:
   - Created `lib/core/services/smart_backup_service.dart` (debounced JSON snapshots of sessions & bookmarks with fingerprint skip).
   - Wired `scheduleAutoBackup()` into `ReaderController._persist()` and added Backup/Restore controls in `SettingsScreen`.
6. Android Share & Open With intent (no clipboard access):
   - Added `ACTION_SEND` (`text/plain`) and `ACTION_VIEW` (PDF/EPUB/DOCX/TXT) intent filters in `AndroidManifest.xml`.
   - Implemented `MethodChannel("com.ireader.app/share_intent")` in `MainActivity.kt` with `content://` cache copy.
   - Created `lib/core/services/share_intent_service.dart` and wired initial + live share routing in `MainScaffold`.
7. Interactive Feature Tour:
   - Created `lib/features/tour/presentation/feature_tour_screen.dart` with 6 interactive mini-demos (floating dock glide, double-tap/swipe gestures, Define lookup, live Bionic toggle, PDF/EPUB/DOCX overview, Share & Smart Backup).
   - Added `/tour` route in `app.dart`, one-time auto-launch in `MainScaffold`, and "Replay feature tour" tile in `SettingsScreen`.

FILES:
- lib/shared/models/app_settings.dart
- lib/shared/widgets/bionic_text.dart (CREATED)
- lib/core/services/epub_progress_service.dart (CREATED)
- lib/core/services/smart_backup_service.dart (CREATED)
- lib/core/services/share_intent_service.dart (CREATED)
- lib/features/reader/presentation/widgets/word_define_sheet.dart (CREATED)
- lib/features/tour/presentation/feature_tour_screen.dart (CREATED)
- lib/features/settings/presentation/settings_controller.dart
- lib/features/settings/presentation/settings_screen.dart
- lib/features/reader/presentation/reader_controller.dart
- lib/features/reader/presentation/reader_screen.dart
- lib/features/reader/presentation/widgets/reader_engine.dart
- lib/features/reader/presentation/widgets/reader_widgets.dart
- lib/features/reader/presentation/widgets/quick_settings_popup.dart
- lib/features/document_viewer/presentation/document_viewer_screen.dart
- lib/features/main/presentation/main_scaffold.dart
- lib/app.dart
- android/app/src/main/AndroidManifest.xml
- android/app/src/main/kotlin/com/ireader/app/MainActivity.kt
- memory.md

REASON:
Deliver requested v0.3 reading power features, smart local backup, direct Android sharing, and an interactive onboarding tour for hidden gestures and controls.

IMPACT:
Faster natural scanning (Bionic), frictionless word lookup with smart ramp-back resume, effortless one-handed reader navigation, persistent EPUB progress & full-book RSVP, automatic local backups, direct share-to-iReader, and discoverable interactive feature tour.

ROLLBACK:
Revert the listed files via git.

---

### [2027-01-01 01:28]

ACTION:
Fixed bugs caught on device + redesigned Focus RSVP to match "Still" (`chhanamthorat/speed-reader`) with Smart 2–3 word mode:
1. Bionic Reading whitespace bug (`lib/shared/widgets/bionic_text.dart`):
   - Replaced `text.split(RegExp(r'(\s+)'))` (Dart drops delimiter groups!) with `RegExp(r'\s+|\S+').allMatches(text)` so every space/newline is preserved.
   - Added crisp fixation contrast (bold full-opacity prefix + softer trailing letters).
2. Non-PDF document isolate crash (`lib/features/document_viewer/presentation/document_viewer_screen.dart`):
   - Extracted top-level `_decodeAndSanitizeDocument(Uint8List bytes, String ext)` and `_extractPdfTextIsolate(Uint8List bytes)` so `Isolate.run` never captures widget `State` / `WidgetsFlutterBinding`.
3. Open Documents chevron back button (`lib/features/document_viewer/presentation/documents_explorer_screen.dart`):
   - Added explicit `Icons.chevron_left_rounded` `leading` icon on `AppBar`.
4. Player-wide focal accent color sync:
   - Synced `settings.orpColorValue` across `ReaderEngineView`, `ContextWordView`, `ReaderAppBar`, `ReaderBottomControls`, `ReaderScreen` gesture pill, and `QuickSettingsPopup` switches/chunk selector.
5. Minimalist "Still"-inspired RSVP Focus view & Smart Auto-Mode:
   - Created `lib/features/reader/domain/smart_chunk.dart` (`resolveSmartChunkCount`, `pickFocalWordIndex`, `extractActiveSentence`).
   - Replaced horizontal focal bars with thin vertical hairline ticks centered directly over the ORP character (single word AND 2–3 word Smart phrase).
   - Added subtle active-sentence context line below the reticle.
   - Changed chunk selector to **2 options only**: `1 Word` and `Smart` (automatically picks 3 words when viewport/word widths allow, 2 words when narrow/long, or 1 for oversized words, synced with timer step advance).

FILES:
- lib/shared/widgets/bionic_text.dart
- lib/features/document_viewer/presentation/document_viewer_screen.dart
- lib/features/document_viewer/presentation/documents_explorer_screen.dart
- lib/features/reader/domain/smart_chunk.dart (CREATED)
- lib/features/reader/presentation/reader_controller.dart
- lib/features/reader/presentation/widgets/reader_widgets.dart
- lib/features/reader/presentation/widgets/reader_engine.dart
- lib/features/reader/presentation/widgets/reader_layout.dart
- lib/features/reader/presentation/widgets/quick_settings_popup.dart
- lib/features/reader/presentation/reader_screen.dart
- lib/features/settings/presentation/settings_screen.dart
- memory.md

REASON:
Fix Bionic missing spaces, non-PDF isolate crash, Open Documents back arrow, hardcoded player red accent, and upgrade Focus RSVP with Smart 2–3 word adaptation and sentence context.

IMPACT:
Readable Bionic scanning, crash-free TXT/DOCX/MD/JSON/PDF/EPUB opening, consistent chevron navigation, cohesive customizable player accent color, and clean "Still"-style RSVP with automatic 2–3 word phrase adaptation.

ROLLBACK:
Revert the listed files via git.

---

### [2027-01-01 01:45]

ACTION:
Implemented items 1, 3, 4 + balanced Smart phrase centering + hardened multi-format document parsing:
1. Natural phrase chunking & graduated syntax pauses (`smart_chunk.dart`, `reader_engine.dart`, `reader_widgets.dart`):
   - Avoids hanging short glue/function words (`a`, `the`, `to`, `of`, `in`, etc.) at the end of a phrase and breaks cleanly on clause/sentence punctuation.
   - Added balanced phrase-midpoint anchor (`resolvePhraseAnchorIndex`): `"the book is"` -> `'o'`, `"never mind"` -> `'r'`, `"can help you"` -> `'e'`.
   - Graduated `adjustDelay`: `2.1×` sentence end, `1.45×` clause break, `1.2×` long word (>10 chars).
2. Hardened document format parsers (`document_viewer_screen.dart`, `document_scanner_service.dart`, `documents_explorer_screen.dart`):
   - Added UTF-16 LE/BE & UTF-8 BOM decoding, Latin-1 fallback, pure-Dart `archive` fallback for `.docx` (`word/document.xml`), `.rtf` control-word stripper, `.html`/`.htm` text extractor, `.json` pretty-printer, `.lrc`/`.csv`/`.log` support, and explicit guidance for binary `.doc`.
   - Expanded scanner extensions and filter chips (`RTF`, `HTML`).
3. EPUB rich TOC & cover thumbnails (`epub_parser_service.dart`, `documents_explorer_screen.dart`):
   - Parsed EPUB3 `nav.xhtml` and EPUB2 `toc.ncx` chapter titles, extracted `dc:creator` author metadata, and cached cover thumbnails in `<appDocs>/epub_covers/`.
   - Rendered cached EPUB book cover thumbnails on `DocumentsExplorerScreen` cards.
4. APK size optimization:
   - Discovered `assets/images/galley/Lovey_7.jpg` was a 2.89 MB PNG saved with `.jpg` extension; re-encoded to quality-85 JPEG (`235.2 KB`, 91.9% smaller).
   - Building with `--split-per-abi` for dramatically smaller arm64-v8a release APKs.
5. Tests (`test/reader_engine_test.dart`):
   - Updated punctuation pause test and added unit tests for balanced phrase focal anchoring (`the book is`, `never mind`, `can help you`).

FILES:
- lib/features/reader/domain/smart_chunk.dart
- lib/features/reader/domain/reader_engine.dart
- lib/features/reader/presentation/widgets/reader_widgets.dart
- lib/core/services/epub_parser_service.dart
- lib/core/services/document_scanner_service.dart
- lib/features/document_viewer/presentation/document_viewer_screen.dart
- lib/features/document_viewer/presentation/documents_explorer_screen.dart
- assets/images/galley/Lovey_7.jpg
- test/reader_engine_test.dart
- memory.md

REASON:
Fix remaining file-type errors, deliver natural phrase cadence + exact visual midpoint anchoring in Smart mode, add EPUB rich TOC & cover art, and dramatically reduce APK size.

IMPACT:
Balanced Smart RSVP cadence, reliable opening across all common text/ebook/document formats, rich EPUB book browsing with real chapter titles & covers, and a drastically smaller arm64 release APK.

ROLLBACK:
Revert the listed files via git.

---

### [2027-01-01 01:58]

ACTION:
Prepared iReader v0.2.0 release:
- Bumped `pubspec.yaml` to `version: 0.2.0+2` and promoted `url_launcher: ^6.3.3` to a direct dependency (already in `pubspec.lock`).
- Created `lib/core/constants/app_info.dart` (`version: '0.2.0'`, `repoUrl: 'https://github.com/mini-page/iReader'`).
- Created `lib/shared/widgets/star_repo_dialog.dart` (`openProjectRepo`, `showStarRepoDialog`).
- Added `AppSettings.hasShownStarPrompt` (`SharedPreferences` persisted) and `SettingsController.completeStarPrompt()`.
- Wired one-time centered GitHub star popup in `MainScaffold` (after onboarding/tour) and added "Star on GitHub" tile + `v0.2.0` footer label in `SettingsScreen`.

FILES:
- pubspec.yaml
- lib/core/constants/app_info.dart (CREATED)
- lib/shared/widgets/star_repo_dialog.dart (CREATED)
- lib/shared/models/app_settings.dart
- lib/features/settings/presentation/settings_controller.dart
- lib/features/settings/presentation/settings_screen.dart
- lib/features/main/presentation/main_scaffold.dart
- memory.md

REASON:
Tag and ship v0.2.0 with split-per-ABI release APKs and in-app GitHub star prompt/link.

IMPACT:
Consistent v0.2.0 versioning across app and GitHub release tag, one-time star popup, and permanent GitHub link in Settings.

ROLLBACK:
Revert the listed files via git.

---

### [2027-01-01 13:35]

ACTION:
Implemented iReader v0.3.0+3 — dual Play Store / GitHub flavors, slimmed dependencies & assets, modular multi-format DocumentEngine, evolved ArticleService URL extraction, and core RSVP/TTS/comfort upgrades:
1. Cleanup & APK slimming (`pubspec.yaml`, deleted dead files & personal assets):
   - Removed unused `webfeed_plus`, `flutter_spinkit`, and heavy hardcoded-Spanish `google_mlkit_translation` (~10–25 MB native binaries + 30 MB model download).
   - Promoted transitive `xml: ^6.6.1` and `crypto: ^3.0.8` to direct dependencies.
   - Deleted `translation_service.dart`, `translation_provider.dart`, `love_gallery_screen.dart`, `assets/images/shalu.jpg`, and `assets/images/galley/Lovey_0..7.jpg`.
   - Removed `/love-gallery` route, 7-tap easter egg, hardcoded `ES:` chip in `word_define_sheet.dart`, and gamified `"Level: Knowledge Seeker"` badge in `stats_screen.dart`.
   - Cleaned duplicate `sessionRepositoryProvider` and `bookmarkRepositoryProvider`.
2. Dual Play Store & GitHub build flavors (`android/app/build.gradle.kts`, `AndroidManifest.xml`, `MainActivity.kt`, `app_config_service.dart`):
   - `playstore` flavor: strips `MANAGE_EXTERNAL_STORAGE`, `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE` via `tools:node="remove"` (`ALLOW_FULL_SCAN = false`) and uses zero-permission SAF linked folders (`ACTION_OPEN_DOCUMENT_TREE`).
   - `github` flavor: includes optional broad storage permissions (`ALLOW_FULL_SCAN = true`) for full-device scanning.
   - Added `useInAppDocumentBrowser` setting (**default OFF** on both flavors): Home & FAB open the system file picker directly until opted in.
   - Expanded `ACTION_VIEW` intent filters across PDF, EPUB, DOCX, ODT, PPTX, FB2, RTF, MD, HTML, SRT, TXT, LRC.
   - Added flavor-aware `OnboardingScreen` and `DocumentsExplorerScreen`.
3. Modular Document Engine (`lib/core/document_engine/**`, `document_viewer_screen.dart`):
   - Unified `DocumentEngine` facade + 17 `supportedExtensions` single source of truth.
   - Added magic-byte `FormatSniffer` (friendly unsupported errors for OLE2 `.doc`/`.ppt` and PalmDB `.mobi`/`.prc`), zip-bomb & traversal-guarded `SafeZipReader`, centralized `text_decoding.dart`, SHA-256 `DocumentDiskCache` (also upgraded `epub_progress_service.dart` from `hashCode` to SHA-256), and layout-aware `pdf_layout_reflow.dart` (cross-page header/footer & page-number stripping, mixed-band 2-column sorting, paragraph merging, hyphen de-wrap).
   - Added **ODT**, **PPTX** (with speaker notes), **FB2** (`.fb2` / `.fb2.zip`), **SRT**, hardened stack-based **RTF**, **MD** syntax stripper, and XML-based **EPUB** & **DOCX** parsers (bypassing `docx_to_text`'s unguarded zip decode & `print()`).
   - Kept `syncfusion_flutter_pdf` + `syncfusion_flutter_pdfviewer` behind `pdf_parser.dart` for v0.3 (clean `compileSdk = 35`, zero extra native `.so`, `Rect` line bounds for reflow; clean swap point for `pdfrx` after upgrading Flutter 3.44 -> 3.50+).
   - Fixed `DocumentDiskCache.read()` so mtime-touch FS errors never delete valid cache files.
4. Evolved `ArticleService` (`article_service.dart`, `main_scaffold.dart`, `preview_screen.dart`):
   - Added `extractFirstUrl` / `isStandaloneUrl`, web boilerplate stripping, word count & reading time estimates.
   - Wired into `MainScaffold` `ACTION_SEND` share flow and inline URL-detection banner + **Fetch** button in `PreviewScreen`.
5. RSVP, comfort themes, TTS play-along & Markdown export:
   - Added `ReaderThemePreset` / `ReaderPalette` (`auto`, `oled`, `slate`, `cream`, `sepia`) + Atkinson Hyperlegible / Literata fonts + Scroll-mode Reading Ruler + optional hardware volume-key stepping (`com.ireader.app/hardware_keys`).
   - True paragraph splitting (`endsParagraph`, `paragraphIndex`), granular comma/sentence/paragraph pause scales, smooth logarithmic `wordLengthFactor`, cognitive floors, `adjustChunkDelay`, paused **Context Peek** card + **Replay sentence**, `TextPainter` leak fix & `select`-isolated rebuilds.
   - Fixed reader dispose/lifecycle playback leak, initial chunk flash, `_wordsReadInCurrentSession` overcount, drag-scrub DB thrash, `ThemeMode.system` mismatches (`library_screen.dart`, `preview_screen.dart`, `quick_settings_popup.dart`, `onboarding_screen.dart`), and `speakWords` 2x rate bug.
   - Upgraded TTS with `listVoices()`, pitch/rate calibration, `onRangeStart` play-along sync, and real `_onParagraphComplete()`.
   - Added `contextSnippet` to `Bookmark`, `bookmark_markdown.dart` exporter, wired dead `Usage` button, and added Copy / `ACTION_SEND` Share / `ACTION_CREATE_DOCUMENT` Save `.md` export.

FILES:
- pubspec.yaml, pubspec.lock
- android/app/build.gradle.kts, android/app/src/main/AndroidManifest.xml, android/app/src/playstore/AndroidManifest.xml, android/app/src/github/AndroidManifest.xml, android/app/src/main/kotlin/com/ireader/app/MainActivity.kt
- lib/core/document_engine/**, lib/core/theme/reader_theme.dart, lib/core/services/{app_config_service,article_service,dictionary_provider,document_scanner_service,epub_progress_service}.dart, lib/core/constants/app_info.dart
- lib/shared/models/app_settings.dart, lib/shared/widgets/reading_action_mixin.dart
- lib/features/{main,home,library,onboarding,settings,stats,tour,document_viewer,reader,bookmarks}/**
- test/{document_engine_test,reader_engine_test}.dart
- DELETED: translation_service.dart, translation_provider.dart, love_gallery_screen.dart, assets/images/shalu.jpg, assets/images/galley/

REASON:
Deliver requested iReader v0.3 scope: dual Play Store & GitHub compliance, zero bloat, modular multi-format engine with PDF reflow, URL article extraction, and community-requested RSVP upgrades.

IMPACT:
Zero analyzer issues, 30/30 tests passing, dramatically leaner APK without ML Kit or personal gallery assets, 17 supported document formats, and dual Play Store / GitHub distribution support.

ROLLBACK:
Revert v0.3 changes via git.

---

### [2027-01-01 14:50]

ACTION:
UI/UX refinement pass across Home, Paste, AI Search, Open Documents, File Viewer, Bookmark Review, Settings, and Reader Player:
1. Shared circular theme reveal & unified AI hub popup widgets:
   - Created `lib/shared/widgets/circular_theme_reveal.dart` (`CircularThemeRevealScope`) capturing a frozen old-theme snapshot and expanding an `evenOdd` circular hole (+ subtle glowing edge ring) from the theme toggle icon's exact center. Wired in `lib/app.dart` (`themeAnimationDuration: Duration.zero`) and `HomeScreen` (with `AnimatedSwitcher` moon/sun rotation).
   - Created `lib/shared/widgets/ai_hub_popup.dart` (`AiHubIconButton`, `AnchoredAiPopupOverlay`, `AiPopupSectionTitle`, `AiPopupActionCircle`, `AiPopupOptionRow`) reusing the player's sparkle + mini sliders badge icon and anchored scale/fade popup with a full-screen tap-absorbing dismiss barrier.
   - Created `lib/shared/widgets/ai_topic_search_sheet.dart` replacing the cramped `AlertDialog` in `ReadingActionMixin.showTopicDialog()` with a keyboard-aware bottom sheet featuring quick topic chips.
2. Paste screen (`lib/features/home/presentation/preview_screen.dart`):
   - Switched top-right AI icon to `AiHubIconButton` and replaced its bottom sheet with `AnchoredAiPopupOverlay` (top-right anchored) containing AI actions (`Summarize`, `Simplify`, `Translate`, `Key Points`) and quick actions (`Paste from clipboard`, `Fetch clean article`, `Save to library`, `Clear text`).
3. Open Documents (`lib/features/document_viewer/presentation/documents_explorer_screen.dart`):
   - Moved Sort button inside the search bar block (right side behind a subtle divider), moved Pick Single File (`LucideIcons.folderOpen`) into the circular slot next to the search bar, and placed Rescan (`Icons.refresh_rounded`) at the top-right corner.
4. File Viewer (`lib/features/document_viewer/presentation/document_viewer_screen.dart`):
   - Removed the top-bar AI icon and wide bottom floating pill. Placed a floating `AiHubIconButton` in the bottom-right corner opening an `AnchoredAiPopupOverlay` (`Alignment.bottomRight`) containing `Start Fast Reading`, AI actions (with inline result panel), font size slider, Chapters/Sections, Save `.txt`, and Copy Text.
5. Bookmark Review (`lib/features/bookmarks/presentation/bookmark_session_screen.dart`, `lib/features/bookmarks/domain/bookmark_markdown.dart`):
   - Added horizontal filter pills for `All` + each bookmarked session title truncated to max 10 characters, showing a unified list with session badges on `All` and supporting `All` / single-session Markdown export via `formatAllBookmarksMarkdown`.
6. Settings cleanup (`lib/features/settings/presentation/settings_screen.dart`):
   - Removed player-only options (`READING` section, `Reader paper theme`, `Focal letter color`) so Settings contains only app-wide preferences; added 300ms debounced `defaultWpm` persistence in `ReaderController.setWpm`.
7. Player themes, popup order, barrier & paused context fix (`lib/core/theme/reader_theme.dart`, `quick_settings_popup.dart`, `reader_layout.dart`, `reader_screen.dart`, `reader_engine.dart`):
   - Upgraded all 5 paper presets (`auto`, `oled`/Pure, `slate`, `cream`/Warm, `sepia`/Espresso) with dedicated tuned Light and Dark palettes.
   - Reordered `QuickSettingsPopup` with a Light/Dark segmented `THEME` toggle right above `PAPER THEME` (preserving the chosen paper preset across Light/Dark flips and triggering circular reveal).
   - Added full-screen tap-absorbing dismiss barrier + `PopScope` in `ReaderScreen` so tapping outside the popup ONLY closes it without starting/pausing playback.
   - Reused `AiHubIconButton` in `ReaderAppBar`.
   - Fixed the paused-RSVP blank-text bug by keeping `_ParagraphContextPane` visible when paused, moving `Positioned.fill` directly inside `Stack` around `_BookmarkPulseOverlay`, and showing a compact floating `Replay sentence` chip instead of replacing the entire paragraph area.
8. Added regression tests in `test/reader_widget_test.dart` covering paused context visibility, tap-outside-only-dismiss, and dual light/dark paper palettes.

FILES:
- lib/shared/widgets/circular_theme_reveal.dart (CREATED)
- lib/shared/widgets/ai_hub_popup.dart (CREATED)
- lib/shared/widgets/ai_topic_search_sheet.dart (CREATED)
- lib/app.dart
- lib/core/theme/reader_theme.dart
- lib/shared/widgets/reading_action_mixin.dart
- lib/features/home/presentation/home_screen.dart
- lib/features/home/presentation/preview_screen.dart
- lib/features/document_viewer/presentation/documents_explorer_screen.dart
- lib/features/document_viewer/presentation/document_viewer_screen.dart
- lib/features/bookmarks/domain/bookmark_markdown.dart
- lib/features/bookmarks/presentation/bookmark_session_screen.dart
- lib/features/settings/presentation/settings_screen.dart
- lib/features/reader/presentation/reader_controller.dart
- lib/features/reader/presentation/reader_screen.dart
- lib/features/reader/presentation/widgets/reader_layout.dart
- lib/features/reader/presentation/widgets/quick_settings_popup.dart
- lib/features/reader/presentation/widgets/reader_engine.dart
- test/reader_widget_test.dart
- memory.md

REASON:
Implement all UI/UX polish items and bug fixes requested after reviewing device screenshots in `C:\Users\umang\Downloads\Iread`.

IMPACT:
Fluid circular-reveal theme switching, cohesive AI hub icon and popup design across Paste/File Viewer/Player, balanced Open Documents layout, multi-session Bookmark Review & export, clean app-wide Settings, dual light/dark paper themes, safe tap-outside popup dismissal, and consistently visible player text when paused.

ROLLBACK:
Revert the listed files via git and remove the 3 newly created shared widgets.

---

### [2027-01-01 16:45]

ACTION:
Completed v0.3 unification, multi-provider BYOK AI Hub, single-splash launch, security hardening, and Reader polish (excluding sleep timer & reading streak per user request):
1. Single native splash launch:
   - Added `android/app/src/main/res/values-v31/styles.xml` and `values-night-v31/styles.xml` matching `@color/launch_bg`.
   - Updated `lib/app.dart` to start directly at `/` or `/onboarding` (removing the redundant Flutter `/splash` second flash) and updated `SettingsScreen` Reset Everything target to `/onboarding`.
2. Paste screen AI button reposition (`lib/features/home/presentation/preview_screen.dart`):
   - Moved `AiHubIconButton` out of top AppBar to bottom-right directly above `Start Reading`, opening `AnchoredAiPopupOverlay` upward (`Alignment.bottomRight`).
3. Home & unified search/sort components:
   - Aligned `HomeScreen`'s `iReader` title (`GoogleFonts.lexend`, `20px`, bold, centered, accent `i`) with all other top-level screens.
   - Replaced Home `BookmarksSection`'s search toggle with a compact accent `View all →` button linking to `/bookmarks/all`.
   - Created `lib/shared/widgets/unified_search_bar.dart` (`UnifiedSearchBar`, `UnifiedSortOption`, `showUnifiedSortPopup`) and adopted it across Open Documents (with trailing Pick Single File button), Library (full-width), and Bookmark Review (full-width above session pills).
   - Created `lib/shared/widgets/app_ui_helpers.dart` (`AppSheetHandle`, `AppToast`, `showLanguagePickerSheet`) and deduplicated snackbars & language pickers across `preview_screen.dart`, `document_viewer_screen.dart`, `quick_settings_popup.dart`, `reading_action_mixin.dart`, and `reader_screen.dart`.
4. Multi-provider BYOK AI Hub, setup guide, missing-key popup & readable errors:
   - Upgraded `lib/core/services/secure_storage_service.dart` to store per-provider keys, active provider, model overrides, and custom base URL (backwards-compatible with legacy Gemini/OpenAI/Groq slots).
   - Added `lib/core/services/ai/ai_provider_config.dart` (Gemini, OpenRouter, Groq, OpenAI, Anthropic Claude, DeepSeek, Custom OpenAI-compatible/Ollama) and `lib/core/services/ai/ai_error_mapper.dart` (friendly error mapping + secret scrubbing).
   - Rebuilt `lib/core/services/ai_service.dart` with `GeminiClient` (`x-goog-api-key` header, `gemini-2.5-flash-lite` -> `gemini-2.5-flash`), shared `OpenAiCompatibleClient`, and `AnthropicClient`, all with 30s timeouts, safe JSON decode, and `testConnection()`.
   - Added `lib/features/settings/presentation/widgets/ai_provider_section.dart` (provider chips, masked key input, model override, direct key link, collapsible 3-step guide, Test Key & Save) and `lib/shared/widgets/ai_key_required_dialog.dart` (in-place popup when any AI action runs without a key).
   - Wired across `SettingsScreen`, `ReaderController`/`ReaderScreen`, `PreviewScreen`, `DocumentViewerScreen`, `ReadingActionMixin`, and `WordDefineSheet`.
5. Reader UX & security hardening:
   - Added 1-tap current-word bookmark button right below Eye/Mute in `reader_engine.dart`.
   - Enabled tap-word-to-jump when paused in RSVP (bookmark when playing or in Scroll mode).
   - Added `android:allowBackup="false"` in `AndroidManifest.xml`, 10s timeout + safe JSON parsing in `dictionary_service.dart`, and SHA-256 cache prefix + LRU pruning in `MainActivity.kt`.
   - Fixed monotonic mtime touch in `DocumentDiskCache` so LRU eviction is reliable on coarse NTFS timestamps.
6. Added unit tests in `test/ai_hub_test.dart`.

FILES:
- android/app/src/main/res/values-v31/styles.xml (CREATED)
- android/app/src/main/res/values-night-v31/styles.xml (CREATED)
- android/app/src/main/AndroidManifest.xml
- android/app/src/main/kotlin/com/ireader/app/MainActivity.kt
- lib/core/document_engine/document_disk_cache.dart
- lib/core/services/ai/ai_provider_config.dart (CREATED)
- lib/core/services/ai/ai_error_mapper.dart (CREATED)
- lib/core/services/ai_service.dart
- lib/core/services/secure_storage_service.dart
- lib/core/services/dictionary_service.dart
- lib/shared/widgets/app_ui_helpers.dart (CREATED)
- lib/shared/widgets/unified_search_bar.dart (CREATED)
- lib/shared/widgets/ai_key_required_dialog.dart (CREATED)
- lib/shared/widgets/reading_action_mixin.dart
- lib/features/settings/presentation/widgets/ai_provider_section.dart (CREATED)
- lib/features/settings/presentation/settings_screen.dart
- lib/features/home/presentation/home_screen.dart
- lib/features/home/presentation/preview_screen.dart
- lib/features/bookmarks/presentation/widgets/bookmarks_section.dart
- lib/features/bookmarks/presentation/bookmark_session_screen.dart
- lib/features/library/presentation/library_screen.dart
- lib/features/document_viewer/presentation/documents_explorer_screen.dart
- lib/features/document_viewer/presentation/document_viewer_screen.dart
- lib/features/reader/presentation/reader_controller.dart
- lib/features/reader/presentation/reader_screen.dart
- lib/features/reader/presentation/widgets/quick_settings_popup.dart
- lib/features/reader/presentation/widgets/reader_engine.dart
- lib/features/reader/presentation/widgets/word_define_sheet.dart
- lib/app.dart
- test/ai_hub_test.dart (CREATED)
- memory.md

REASON:
Complete v0.3 overhaul requested for Jan 1–2 release: single splash, unified search/sort/UI helpers, multi-provider BYOK AI Hub with guides & readable errors, security hardening, and Reader bookmark/jump polish.

IMPACT:
Cleaner instant launch, cohesive UI across all main screens, multi-provider BYOK AI freedom with zero cryptic errors, stronger local security, and 1-tap bookmarking + paused jumping in the reader.

ROLLBACK:
Revert listed files via git and remove newly created files.

---

### [2027-01-01 17:12]

ACTION:
Added Orion Store badge to `README.md` and built standalone web speed-reader & landing page at `docs/index.html`:
- Updated `README.md` with the official Orion Store badge (height 60), live Web Speed Reader link (`https://mini-page.github.io/iReader/`), updated `github` split-APK download links, and structured `v0.3` changelog summary.
- Created `docs/index.html` (zero-dependency single-file GitHub Pages web app) inspired by the minimalist Still layout using iReader's exact visual identity (`Lexend` + `Literata` + `#FF3B3B` accent, fluid theme reveal via View Transitions, 5 Light/Dark paper presets, Smart 2–3 word balanced-anchor ORP engine, clickable progress bar, localStorage autosave, browser-side `.txt/.md/.html/.srt/.json` import, keyboard shortcuts, completion promo modal auto-resolving the latest APK from GitHub Releases API, and Orion Store badge).

FILES:
- README.md
- docs/index.html (CREATED)
- memory.md

REASON:
Add Orion Store distribution badge and launch a cohesive web speed reader that promotes the full iReader Android app on every completed session.

IMPACT:
Ready for GitHub Pages (`main /docs`) and v0.3 release launch.

ROLLBACK:
Revert `README.md` and delete `docs/index.html`.

---

### [2027-01-01 17:38]

ACTION:
Redesigned `docs/index.html` completely into an original iReader-native web app & showcase with `Home` and `App` top tabs:
- Removed all Still-inspired layout cues and replaced sample copy with original iReader text.
- Added floating capsule top tab bar (`Home` | `App`) with gliding indicator matching the Android app's `FloatingNavBar`, plus fluid circular-reveal theme toggle.
- `Home` tab: iReader RSVP player card with toggleable context paragraph pane (clickable words + Bionic Reading), sparkle+sliders badge Quick Settings popup (tap-outside-only dismiss, dual Light/Dark paper presets, Focus mode, WPM, font picker), fat glowing progress bar, circular Play/Pause button, 3 `HomeActionCard` tiles (`Paste to Read`, `Import File`, `Quick Demo`), localStorage text editor, subtle promo strip, and completion promo modal with latest APK & Orion Store badge.
- `App` tab: app icon hero, v0.3 downloads (all 3 split APKs + auto-resolved latest API link + Orion Store badge), scrollable screenshot gallery using all 8 real screenshots with lightbox zoom, 6 feature cards, and Web vs Android comparison table.

FILES:
- docs/index.html
- memory.md

REASON:
Give the web reader iReader's own original identity, copy, and a dedicated App promo tab showcasing real screenshots and features.

IMPACT:
Zero visual or copy overlap with Still; cohesive web-to-Android product experience ready on GitHub Pages.

ROLLBACK:
Revert `docs/index.html` via git.

---

### [2027-01-01 17:41]

ACTION:
Removed the `## Changelog` section from `README.md` and replaced `## Features` with a clean versioned feature table (`v0.1.0` → `v0.2.0` → `v0.3`), plus updated build instructions to `--flavor github --split-per-abi` and linked release notes to GitHub Releases.

FILES:
- README.md
- memory.md

REASON:
Keep `README.md` concise and free of changelogs; track new capabilities in a growing feature table instead.

IMPACT:
Cleaner, timeless README.md with zero duplicated changelog entries.

ROLLBACK:
Revert `README.md` via git.

---

### [2027-01-01 17:44]

ACTION:
Styled all scrollbars in `docs/index.html` to be sleek, thin (`5–6px`, `4px` on horizontal screenshot rail), transparent-track rounded pills with subtle light/dark theme-aware thumbs and soft accent hover tint (`scrollbar-width: thin` + `::-webkit-scrollbar`). Hid scrollbar on the compact `.paper-row` chip strip.

FILES:
- docs/index.html
- memory.md

REASON:
Match the minimal modern aesthetic of iReader across scrollable containers in the web app.

IMPACT:
Clean, consistent scrollbars on Chromium, Safari, and Firefox in both Light and Dark paper themes.

ROLLBACK:
Revert `docs/index.html` via git.

---

### [2027-01-01 18:05]

ACTION:
Updated repository SEO, GitHub metadata, and Obtainium distribution links:
- Added Obtainium install badge (`docs/branding/badge_obtainium.png`) and redirect link (`com.ireader.app`) in `README.md` alongside Orion Store.
- Added an `About` section and sharper hero description in `README.md`.
- Updated GitHub repository description, homepage, and 20 topics (including `speed-reading`, `rsvp`, `bionic-reading`, `epub-reader`, `pdf-reader`, `flutter`, `android`, `byok`, `ollama`, `offline-first`, `pdf-reflow`, `document-reader`, `text-to-speech`, `ai`, `reading`).
- Submitted curated list entries respecting each repository's rules.

FILES:
- README.md
- docs/branding/badge_obtainium.png (CREATED)
- MEMORY.md

REASON:
Improve discoverability on GitHub and curated app directories while enabling one-tap Obtainium auto-updates.

IMPACT:
Richer README/GitHub SEO, self-hosted Obtainium badge (no hotlink rate limits), and live discovery submissions.

ROLLBACK:
Revert the commit via git and update GitHub repo metadata back via `gh repo edit`.

---

### [2027-01-01 18:42]

ACTION:
Added MIT `LICENSE` and third-party dependency notice (calling out Syncfusion Community License for `syncfusion_flutter_pdf` / `syncfusion_flutter_pdfviewer`), added MIT badge and `## License` section in `README.md`, and expanded curated-list promotion.

FILES:
- LICENSE (CREATED)
- README.md
- MEMORY.md

REASON:
Clarify licensing for users/contributors and satisfy awesome-list and directory eligibility requirements.

IMPACT:
GitHub detects `MIT` license cleanly; third-party Syncfusion terms are transparently documented.

ROLLBACK:
Remove `LICENSE` and revert `README.md` via git.

---

### [2027-01-01 21:00]

ACTION:
Fixed collapsed whitespace around the crimson ORP character in `docs/index.html` Smart RSVP 2–3 word phrases by adding `white-space: pre;` to `.orp-left` and `.orp-right`.

FILES:
- docs/index.html
- MEMORY.md

REASON:
In the CSS grid (`grid-template-columns: 1fr auto 1fr`), `white-space: nowrap` trimmed trailing/leading boundary spaces next to `.orp-char`, causing phrases like `its edge.`, `goes to finding`, and `are ready.` to display as `itsedge.`, `goes tofinding`, and `areready.`.

IMPACT:
Proper word spacing in all Smart RSVP phrases on the live GitHub Pages web speed reader and in re-rendered promo demo videos.

ROLLBACK:
Revert `docs/index.html` via git.
