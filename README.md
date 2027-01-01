<div align="center">
  <img src="docs/branding/app_icon.png" alt="iReader Logo" width="120" height="120" />
  <h1><span style="color:#FF3B3B;">i</span>Reader</h1>
  <p><strong>READ FAST, THINK DEEP</strong> — Hybrid AI Cognitive Speed-Reading System for Android</p>

  <p>
    <a href="https://github.com/mini-page/iReader/releases/latest">
      <img src="https://img.shields.io/github/v/release/mini-page/iReader?label=Latest%20Release&color=FF3B3B&style=for-the-badge" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/Platform-Android-34C759?style=for-the-badge&logo=android&logoColor=white" alt="Android" />
    <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
  </p>

  <p>
    <a href="https://rookieenough.github.io/Orion-Data/app/?id=ireader-android">
      <img src="https://raw.githubusercontent.com/RookieEnough/Orion-Store/main/assets/orion-badge.png" alt="Get it on Orion Store" height="60">
    </a>
  </p>

  <p>
    <a href="https://mini-page.github.io/iReader/"><strong>Try the Web Speed Reader →</strong></a>
  </p>
</div>

---

## Download Latest APK

Pick the APK that matches your Android device architecture (smaller downloads & faster installs):

<div align="center">

| Architecture | Best For | Direct Download |
| :--- | :--- | :--- |
| **arm64-v8a** | Most modern Android phones (Recommended) | [![Download arm64-v8a](https://img.shields.io/badge/Download-arm64--v8a-FF3B3B?style=for-the-badge&logo=android&logoColor=white)](https://github.com/mini-page/iReader/releases/latest/download/app-arm64-v8a-github-release.apk) |
| **armeabi-v7a** | Older 32-bit Android devices | [![Download armeabi-v7a](https://img.shields.io/badge/Download-armeabi--v7a-1C1C1E?style=for-the-badge&logo=android&logoColor=white)](https://github.com/mini-page/iReader/releases/latest/download/app-armeabi-v7a-github-release.apk) |
| **x86_64** | Emulators & x86 Android devices | [![Download x86_64](https://img.shields.io/badge/Download-x86__64-1C1C1E?style=for-the-badge&logo=android&logoColor=white)](https://github.com/mini-page/iReader/releases/latest/download/app-x86_64-github-release.apk) |

<p>
  <a href="https://rookieenough.github.io/Orion-Data/app/?id=ireader-android">
    <img src="https://raw.githubusercontent.com/RookieEnough/Orion-Store/main/assets/orion-badge.png" alt="Get it on Orion Store" height="60">
  </a>
</p>

<p>
  <a href="https://github.com/mini-page/iReader/releases/latest"><strong>View All Releases & Changelogs →</strong></a>
</p>

</div>

---

## Screenshots

### Home & Reading Experience

| 1. Home | 2. Hybrid RSVP Reader | 3. AI Actions & Quick Settings |
| :---: | :---: | :---: |
| <img src="docs/screenshots/01-home.png" alt="Home Screen" width="260" /> | <img src="docs/screenshots/02-reader.png" alt="Minimal Readings RSVP Reader" width="260" /> | <img src="docs/screenshots/03-reader-controls.png" alt="Reader AI Tools and Quick Settings" width="260" /> |
| Calm dashboard with quick paste, documents, continue reading, and bookmarks. | Focused RSVP focal chamber with ORP anchoring, live WPM ramp, and paragraph context. | Summarize, simplify, translate, switch RSVP/Scroll mode, chunk size, WPM, and fonts. |

### Library, Documents & Insights

| 4. Library | 5. Open Documents | 6. Session Review |
| :---: | :---: | :---: |
| <img src="docs/screenshots/04-library.png" alt="Library View" width="260" /> | <img src="docs/screenshots/05-open-documents.png" alt="Open Documents Explorer" width="260" /> | <img src="docs/screenshots/06-session-review.png" alt="Session Review Dictionary" width="260" /> |
| Searchable saved reading sessions with progress bars and expandable quick-add FAB. | Scans device storage in the background for PDF, DOCX, TXT, and MD files. | Review bookmarked words with pronunciation and dictionary definitions. |

### Analytics & Customization

| 7. Cognitive Analytics | 8. Settings |
| :---: | :---: |
| <img src="docs/screenshots/07-analytics.png" alt="Cognitive Analytics" width="260" /> | <img src="docs/screenshots/08-settings.png" alt="Settings" width="260" /> |
| Track total words read, average WPM, time saved, and daily activity streaks. | Configure default WPM, chunk size, font size/style, gradual speed-up, and theme. |

---

## Features

- **Hybrid RSVP + Context Reader** — Anchored Optimal Recognition Point (ORP) display in 1-word or 3-word chunks alongside toggleable paragraph context.
- **Drift-Aware Speed Engine** — Adaptive punctuation/length pauses, live gradual WPM auto-ramp, accurate drag & tap-to-seek progress bar, and throttled paragraph auto-scroll.
- **Audio & TTS Support** — Built-in paragraph text-to-speech toggle synchronized with playback.
- **AI Reading Studio** — Summarize, simplify, translate, and research topics on demand using Gemini.
- **In-App Document Viewer & Explorer** — Native visual PDF viewer, background isolate text extraction for PDF/DOCX/TXT/MD, Latin-1 fallback for non-UTF8 files, and offline `.txt` saving.
- **Dictionary & Session Review** — Tap words while reading to bookmark them and review definitions & pronunciation later.
- **Reading Analytics** — Local Hive-backed stats showing words read, sessions, average WPM, and time saved.
- **Adaptive Light / Dark / OLED Themes** — Full `ThemeMode.system` support across all screens.

---

## Build From Source

```bash
flutter pub get
flutter test
flutter build apk --release --split-per-abi
```

Split release APKs are generated in:
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`
- `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk`
- `build/app/outputs/flutter-apk/app-x86_64-release.apk`

---

## Changelog

### `v0.3` (Happy New Year 2027 🎉)
- **New**: Multi-provider BYOK AI Hub (Google Gemini, OpenRouter, Groq, OpenAI, Anthropic Claude, DeepSeek, Custom/Ollama) with collapsible API guides, key tester, missing-key prompt, and readable errors; modular 17-format Document Engine with 2-column PDF layout reflow & EPUB3/2 TOC/covers; fluid circular-reveal theme switching; dual Light/Dark paper themes (`Auto`, `OLED`/`Pure`, `Slate`, `Cream`/`Warm`, `Sepia`/`Espresso`); session filter pills + unified search/sort across Open Docs, Library & Bookmarks + grouped Markdown export; 1-tap Reader bookmark button; web speed reader & landing page; Orion Store distribution badge.
- **Fixed**: Eliminated dual startup splash flash; fixed paused RSVP blank context area; full tap-absorbing popup dismiss barrier; missing `Material` ancestor inside Reader popup; Windows NTFS cache LRU race; missing HTTP timeouts & raw JSON error crashes.
- **Modified**: Unified `AiHubIconButton` & anchored popup design across Paste (bottom-right), File Viewer (bottom-right), and Player; rebalanced Open Documents search/sort/pick layout; redesigned Search Topics via AI bottom sheet; trimmed Settings to app-wide options only; centered `iReader` header; hardened security (`x-goog-api-key` header, `allowBackup="false"`, SHA-256 SAF cache pruning).
- **Removed**: Deprecated ML Kit hardcoded-Spanish translation, personal gallery/easter-egg assets, dead duplicate providers, and redundant Flutter `/splash` route.

### `v0.1.0`
- **Reader Reliability**: Fixed active session resets on settings changes, eliminated `pause()`/`_onTick()` async race, fixed collapsed RSVP single-word `FittedBox`/`Expanded` layout crash, fixed fat progress bar scrub math + added tap-to-seek, added throttled paragraph auto-scroll, and improved WPM ramp & chunk delay calculation.
- **File Importing & Viewing**: Moved PDF text extraction and device storage scanning to background isolates, added Latin-1 fallback for non-UTF8 text files, hardened `ArticleService` URL validation/timeouts, added clear EPUB unsupported messaging, and fixed null-path handling from `FilePicker`.
- **UI & Polish**: Fixed Home action card bottom overflow, unified `ThemeMode.system` brightness checks across Reader and Document Viewer screens, and tightened LRC metadata sanitization.
