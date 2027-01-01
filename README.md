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

| Feature | Description | Since |
| :--- | :--- | :---: |
| **Hybrid RSVP + Context Reader** | Anchored ORP focus display with toggleable paragraph context, drift-aware timing, tap/drag progress seeking, and Scroll mode. | `v0.1.0` |
| **In-App Document Viewer & Explorer** | Native visual PDF viewer with background isolate extraction, offline `.txt` saving, and searchable library. | `v0.1.0` |
| **Dictionary & Reading Analytics** | Word bookmarks with definitions/pronunciation plus local Hive-backed words read, WPM, and time-saved stats. | `v0.1.0` |
| **Smart Mode (2–3 Word Phrases)** | Balanced midpoint focal anchoring, natural phrase chunking, and graduated punctuation pauses. | `v0.2.0` |
| **Bionic Reading & Long-Press Define** | Bold fixation contrast, inline dictionary/AI Explain with auto-pause and 4-word rewind ramp-back resume. | `v0.2.0` |
| **EPUB, Gestures & Smart Backup** | EPUB3/2 TOC & cover thumbnails, chapter resume, edge double-tap/swipe gestures, Android Share/Open-With intents, and local backup/restore. | `v0.2.0` |
| **17-Format Engine & PDF Reflow** | Modular offline parsers for PDF (2-column reflow & header/footer stripping), EPUB, DOCX, ODT, PPTX, FB2, RTF, MD, HTML, SRT, TXT, LRC, CSV, JSON & LOG. | `v0.3` |
| **Multi-Provider BYOK AI Hub** | Gemini, OpenRouter, Groq, OpenAI, Anthropic Claude, DeepSeek & Custom/Ollama — encrypted device-only keys, setup guides, key tester & readable errors. | `v0.3` |
| **Dual Light/Dark Paper Themes** | `Auto`, `Pure`/`OLED`, `Slate`, `Cream`/`Warm`, and `Sepia`/`Espresso` with fluid circular-reveal theme switching. | `v0.3` |
| **Unified UI & Bookmark Export** | Shared search & sort bars across Open Docs, Library & Bookmarks, session filter pills, 1-tap Reader bookmark button, and Markdown (`.md`) export. | `v0.3` |
| **Web Speed Reader** | Browser-based iReader mini-reader and app showcase hosted via GitHub Pages (`docs/index.html`). | `v0.3` |

---

## Build From Source

```bash
flutter pub get
flutter test
flutter build apk --release --flavor github --split-per-abi
```

Split release APKs are generated in:
- `build/app/outputs/flutter-apk/app-arm64-v8a-github-release.apk`
- `build/app/outputs/flutter-apk/app-armeabi-v7a-github-release.apk`
- `build/app/outputs/flutter-apk/app-x86_64-github-release.apk`

For full release notes, see [GitHub Releases](https://github.com/mini-page/iReader/releases).
