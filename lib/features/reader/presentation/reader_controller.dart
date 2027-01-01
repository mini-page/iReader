import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:uuid/uuid.dart';

import 'package:red_reader/core/services/ai_service.dart';
import 'package:red_reader/core/services/smart_backup_service.dart';
import 'package:red_reader/features/bookmarks/data/bookmark_repository.dart';
import 'package:red_reader/features/bookmarks/domain/bookmark.dart';
import 'package:red_reader/features/bookmarks/presentation/bookmarks_provider.dart';
import 'package:red_reader/features/home/data/sessions_provider.dart';
import 'package:red_reader/features/library/data/session_repository.dart';
import 'package:red_reader/features/reader/domain/reader_engine.dart';
import 'package:red_reader/features/reader/domain/smart_chunk.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/features/stats/data/stats_repository.dart';
import 'package:red_reader/shared/models/app_settings.dart';
import 'package:red_reader/shared/models/session.dart';

export 'package:red_reader/features/bookmarks/presentation/bookmarks_provider.dart'
    show bookmarkRepositoryProvider;
export 'package:red_reader/features/home/data/sessions_provider.dart'
    show sessionRepositoryProvider;

enum ReadingMode { rsvp, scroll }

class ReaderState {
  final String sessionId;
  final String title;
  final String content;
  final List<Token> tokens;
  final List<Paragraph> paragraphs;
  final int index;
  final int wpm;
  final int effectiveWpm; // Tracks live speed ramp
  final bool isPlaying;
  final int chunkSize; // strictly 1 or 3
  final bool isCompleted;
  final ReadingMode mode;
  final bool isLoadingAI;
  final bool showContext;
  final bool isAudioEnabled;
  final Set<int> bookmarks;
  final bool isReviewMode;

  const ReaderState({
    required this.sessionId,
    required this.title,
    required this.content,
    required this.tokens,
    required this.paragraphs,
    required this.index,
    required this.wpm,
    int? effectiveWpm,
    required this.isPlaying,
    this.chunkSize = 1,
    this.isCompleted = false,
    this.mode = ReadingMode.rsvp,
    this.isLoadingAI = false,
    this.showContext = true,
    this.isAudioEnabled = false,
    this.bookmarks = const {},
    this.isReviewMode = false,
  }) : effectiveWpm = effectiveWpm ?? wpm;

  int get currentParagraphIndex => paragraphIndexForToken(index);

  int paragraphIndexForToken(int tokenIndex) {
    if (paragraphs.isEmpty) return 0;
    final safeIdx =
        tokens.isEmpty ? 0 : tokenIndex.clamp(0, tokens.length - 1);
    for (int i = 0; i < paragraphs.length; i++) {
      final p = paragraphs[i];
      if (safeIdx >= p.globalStartIndex &&
          safeIdx < p.globalStartIndex + p.tokens.length) {
        return i;
      }
    }
    return 0;
  }

  bool get isSmartChunk => chunkSize != 1;

  List<Token> tokensForCount(int count) => tokensAt(index, count);

  List<Token> tokensAt(int startIdx, int count) {
    if (tokens.isEmpty) return const [];
    final safeStart = startIdx.clamp(0, tokens.length - 1);
    final end = (safeStart + count).clamp(safeStart + 1, tokens.length);
    return tokens.sublist(safeStart, end);
  }

  String sentenceAt(int tokenIndex) {
    if (paragraphs.isEmpty || tokens.isEmpty) return '';
    final p = paragraphs[paragraphIndexForToken(tokenIndex)];
    final safeIdx = tokenIndex.clamp(0, tokens.length - 1);
    final offset = safeIdx - p.globalStartIndex;
    return extractActiveSentence(p, offset);
  }

  String get activeSentence => sentenceAt(index);

  List<Token> get current {
    if (tokens.isEmpty) return const [];
    final safeStart = index.clamp(0, tokens.length - 1);
    final end = (safeStart + chunkSize).clamp(0, tokens.length);
    if (safeStart >= end) return [tokens[safeStart]];
    return tokens.sublist(safeStart, end);
  }

  double get progress =>
      tokens.isEmpty ? 0 : (index / tokens.length).clamp(0.0, 1.0);

  ReaderState copyWith({
    String? sessionId,
    String? title,
    String? content,
    List<Token>? tokens,
    List<Paragraph>? paragraphs,
    int? index,
    int? wpm,
    int? effectiveWpm,
    bool? isPlaying,
    int? chunkSize,
    bool? isCompleted,
    ReadingMode? mode,
    bool? isLoadingAI,
    bool? showContext,
    bool? isAudioEnabled,
    Set<int>? bookmarks,
    bool? isReviewMode,
  }) {
    final newTokens = tokens ?? this.tokens;
    final targetIndex = index ?? this.index;
    final safeIndex =
        newTokens.isEmpty ? 0 : targetIndex.clamp(0, newTokens.length - 1);

    return ReaderState(
      sessionId: sessionId ?? this.sessionId,
      title: title ?? this.title,
      content: content ?? this.content,
      tokens: newTokens,
      paragraphs: paragraphs ?? this.paragraphs,
      index: safeIndex,
      wpm: wpm ?? this.wpm,
      effectiveWpm: effectiveWpm ?? this.effectiveWpm,
      isPlaying: isPlaying ?? this.isPlaying,
      chunkSize: chunkSize != null
          ? (chunkSize == 3 ? 3 : 1)
          : this.chunkSize,
      isCompleted: isCompleted ?? this.isCompleted,
      mode: mode ?? this.mode,
      isLoadingAI: isLoadingAI ?? this.isLoadingAI,
      showContext: showContext ?? this.showContext,
      isAudioEnabled: isAudioEnabled ?? this.isAudioEnabled,
      bookmarks: bookmarks ?? this.bookmarks,
      isReviewMode: isReviewMode ?? this.isReviewMode,
    );
  }
}

class ReaderController extends Notifier<ReaderState> {
  final FlutterTts _tts = FlutterTts();
  final _uuid = const Uuid();
  DateTime? _sessionStartTime;
  int _wordsReadInCurrentSession = 0;
  int _nextRampAt = 30;
  int _currentEffectiveWpm = 350;
  bool _ttsInitialized = false;
  double _viewportWidth = 360.0;
  double _viewportFontSize = 32.0;
  String _viewportFontFamily = 'Inter';

  Timer? _timer;
  DateTime? _nextTickAt;

  // TTS synchronization & calibration state
  SpeechRateValidRange? _rateRange;
  double _normalRate = 0.5;
  String? _appliedVoiceKey;
  int _ttsParagraphIndex = -1;
  int _ttsStartTokenOffset = 0;
  List<int> _ttsTokenOffsets = const [];
  int _ttsEpoch = 0;
  bool _ttsGotProgress = false;
  bool _ttsUsingFallback = false;
  Timer? _ttsFallbackTimer;
  Timer? _wpmPersistTimer;

  bool get isCurrentlyPlaying => state.isPlaying;

  void updateViewportMetrics({
    required double width,
    required double fontSize,
    required String fontFamily,
  }) {
    _viewportWidth = width;
    _viewportFontSize = fontSize;
    _viewportFontFamily = fontFamily;
  }

  int _resolveStepCountAt(int startIndex) {
    if (!state.isSmartChunk || state.tokens.isEmpty) return 1;
    return resolveSmartChunkCount(
      tokens: state.tokens,
      startIndex: startIndex,
      availableWidth: _viewportWidth,
      fontSize: _viewportFontSize,
      fontFamily: _viewportFontFamily,
    );
  }

  int _resolveCurrentStepCount() => _resolveStepCountAt(state.index);

  @override
  ReaderState build() {
    final settings = ref.read(settingsProvider);
    if (!_ttsInitialized) {
      _initTts();
      _ttsInitialized = true;
    }
    ref.onDispose(() {
      _timer?.cancel();
      _ttsFallbackTimer?.cancel();
      _wpmPersistTimer?.cancel();
      _ttsEpoch++;
      _ttsParagraphIndex = -1;
      _tts.stop();
    });
    _currentEffectiveWpm = settings.defaultWpm;
    return ReaderState(
      sessionId: '',
      title: '',
      content: '',
      tokens: const [],
      paragraphs: const [],
      index: 0,
      wpm: settings.defaultWpm,
      effectiveWpm: settings.defaultWpm,
      isPlaying: false,
      chunkSize: settings.defaultChunkSize == 3 ? 3 : 1,
      isCompleted: false,
      mode: ReadingMode.rsvp,
      isLoadingAI: false,
      bookmarks: const {},
    );
  }

  void _initTts() {
    _tts.setCompletionHandler(() {
      if (state.isPlaying && state.isAudioEnabled) {
        _onParagraphComplete();
      }
    });
    _tts.setProgressHandler((String text, int start, int end, String word) {
      _onTtsProgress(start);
    });
    _tts.setErrorHandler((_) {
      // Avoid crashing or leaving reader stuck if TTS engine fails.
    });
    unawaited(_ensureRateRange());
  }

  Future<void> _ensureRateRange() async {
    if (_rateRange != null) return;
    try {
      final range = await _tts.getSpeechRateValidRange;
      _rateRange = range;
      _normalRate = range.normal.clamp(range.min, range.max);
    } catch (_) {
      // Keep safe defaults until platform engine initializes.
    }
  }

  Future<List<Map<String, String>>> listVoices() async {
    try {
      final raw = await _tts.getVoices;
      if (raw is! List) return const [];
      final voices = <Map<String, String>>[];
      for (final item in raw) {
        if (item is Map) {
          final name = item['name']?.toString().trim() ?? '';
          final locale = item['locale']?.toString().trim() ?? '';
          if (name.isEmpty) continue;
          voices.add({'name': name, 'locale': locale});
        }
      }
      voices.sort((a, b) {
        final localeCmp = a['locale']!.compareTo(b['locale']!);
        if (localeCmp != 0) return localeCmp;
        return a['name']!.compareTo(b['name']!);
      });
      return voices;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _applyTtsSettings(
    AppSettings settings, {
    required bool useNormalRate,
  }) async {
    await _ensureRateRange();

    final targetVoiceKey =
        (settings.ttsVoiceName != null && settings.ttsVoiceLocale != null)
            ? '${settings.ttsVoiceName}|${settings.ttsVoiceLocale}'
            : '__default__';

    if (_appliedVoiceKey != targetVoiceKey) {
      try {
        if (settings.ttsVoiceName != null && settings.ttsVoiceLocale != null) {
          await _tts.setVoice({
            'name': settings.ttsVoiceName!,
            'locale': settings.ttsVoiceLocale!,
          });
        } else {
          await _tts.clearVoice();
        }
        _appliedVoiceKey = targetVoiceKey;
      } catch (_) {}
    }

    try {
      await _tts.setPitch(settings.ttsPitch.clamp(0.6, 1.5));
    } catch (_) {}

    final minR = _rateRange?.min ?? 0.1;
    final maxR = _rateRange?.max ?? 1.0;
    final rate = useNormalRate
        ? _normalRate.clamp(minR, maxR)
        : ((_currentEffectiveWpm / 350.0) * settings.ttsRateMultiplier)
            .clamp(minR, maxR);
    try {
      await _tts.setSpeechRate(rate);
    } catch (_) {}
  }

  SessionRepository get _repo => ref.read(sessionRepositoryProvider);
  BookmarkRepository get _bookmarkRepo => ref.read(bookmarkRepositoryProvider);

  Future<void> toggleBookmark([int? targetIndex]) async {
    final idx = targetIndex ?? state.index;
    if (idx < 0 || idx >= state.tokens.length) return;

    final currentWord = state.tokens[idx].word;
    final bookmarkId = '${state.sessionId}_$idx';

    final newBookmarks = Set<int>.from(state.bookmarks);
    final isAdding = !newBookmarks.contains(idx);

    if (isAdding) {
      newBookmarks.add(idx);
    } else {
      newBookmarks.remove(idx);
    }
    state = state.copyWith(bookmarks: newBookmarks);

    if (isAdding) {
      final snippet = state.sentenceAt(idx).trim();
      await _bookmarkRepo.add(Bookmark(
        id: bookmarkId,
        word: currentWord,
        index: idx,
        sessionId: state.sessionId,
        sessionTitle: state.title,
        createdAt: DateTime.now(),
        contextSnippet: snippet.isEmpty ? null : snippet,
      ));
    } else {
      await _bookmarkRepo.delete(bookmarkId);
    }

    ref.invalidate(bookmarksProvider);
  }

  Future<void> speakWords(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    if (state.isPlaying) {
      await pause();
    } else {
      await _stopTtsInternal();
    }

    final settings = ref.read(settingsProvider);
    await _applyTtsSettings(settings, useNormalRate: true);
    try {
      await _tts.speak(trimmed);
    } catch (_) {}
  }

  Future<void> _stopTtsInternal() async {
    _ttsFallbackTimer?.cancel();
    _ttsFallbackTimer = null;
    _ttsEpoch++;
    _ttsParagraphIndex = -1;
    _ttsStartTokenOffset = 0;
    _ttsTokenOffsets = const [];
    _ttsGotProgress = false;
    _ttsUsingFallback = false;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> loadText(
    String title,
    String content, {
    int? start,
    int? wpm,
    int? chunkSize,
  }) async {
    _timer?.cancel();
    _timer = null;
    await _stopTtsInternal();

    final paragraphs = paragraphize(content);
    final tokens = paragraphs.expand((p) => p.tokens).toList();
    final id = _uuid.v4();
    final settings = ref.read(settingsProvider);

    final targetWpm = wpm ?? settings.defaultWpm;
    _currentEffectiveWpm = settings.gradualSpeedUp
        ? (targetWpm * 0.75).clamp(160, targetWpm).round()
        : targetWpm;

    final effectiveChunk = (chunkSize ?? settings.defaultChunkSize) == 3 ? 3 : 1;
    final safeIndex =
        tokens.isEmpty ? 0 : (start ?? 0).clamp(0, tokens.length - 1);

    state = state.copyWith(
      sessionId: id,
      title: title,
      content: content,
      tokens: tokens,
      paragraphs: paragraphs,
      index: safeIndex,
      wpm: targetWpm,
      effectiveWpm: _currentEffectiveWpm,
      chunkSize: effectiveChunk,
      isPlaying: false,
      isCompleted: false,
      bookmarks: const {},
    );
    await _persist();
  }

  Future<void> loadSession(Session s) async {
    _timer?.cancel();
    _timer = null;
    await _stopTtsInternal();

    final paragraphs = paragraphize(s.content);
    final tokens = paragraphs.expand((p) => p.tokens).toList();
    final settings = ref.read(settingsProvider);

    final bks = await _bookmarkRepo.bySession(s.id);
    final bookmarkIndices = bks.map((b) => b.index).toSet();

    _currentEffectiveWpm = settings.gradualSpeedUp
        ? (s.wpm * 0.75).clamp(160, s.wpm).round()
        : s.wpm;

    final safeIndex =
        tokens.isEmpty ? 0 : s.position.clamp(0, tokens.length - 1);

    state = state.copyWith(
      sessionId: s.id,
      title: s.title,
      content: s.content,
      tokens: tokens,
      paragraphs: paragraphs,
      index: safeIndex,
      wpm: s.wpm,
      effectiveWpm: _currentEffectiveWpm,
      chunkSize: settings.defaultChunkSize == 3 ? 3 : 1,
      isPlaying: false,
      isCompleted: false,
      bookmarks: bookmarkIndices,
    );
  }

  void setMode(ReadingMode mode) {
    if (state.isPlaying) pause();
    state = state.copyWith(mode: mode);
  }

  void toggleContext() {
    state = state.copyWith(showContext: !state.showContext);
  }

  void toggleAudio() {
    final newValue = !state.isAudioEnabled;
    if (state.isPlaying && !newValue) {
      unawaited(_stopTtsInternal());
      state = state.copyWith(isAudioEnabled: false);
      _scheduleCurrentChunkDelay();
      return;
    }
    state = state.copyWith(isAudioEnabled: newValue);
    if (state.isPlaying && newValue) {
      _timer?.cancel();
      _timer = null;
      unawaited(_speakCurrentParagraph());
    }
  }

  Duration _delayForCurrentChunk({int? maxWpm}) {
    final settings = ref.read(settingsProvider);
    final wpm = maxWpm != null
        ? math.min(_currentEffectiveWpm, maxWpm)
        : _currentEffectiveWpm;
    final base = baseDelayForWpm(wpm);
    final step = _resolveCurrentStepCount();
    final chunk = state.tokensForCount(step);
    return adjustChunkDelay(
      chunk,
      base,
      pauseOnPunctuation: settings.pauseOnPunctuation,
      commaScale: settings.commaPauseScale,
      sentenceScale: settings.sentencePauseScale,
      paragraphScale: settings.paragraphPauseScale,
      adaptiveWordLength: settings.adaptiveWordLength,
    );
  }

  void _scheduleCurrentChunkDelay({int? maxWpm}) {
    final delay = _delayForCurrentChunk(maxWpm: maxWpm);
    _scheduleNextTick(delay);
  }

  void play() {
    if (state.tokens.isEmpty || state.isCompleted) return;
    _wordsReadInCurrentSession = 0;
    _nextRampAt = 30;
    _sessionStartTime = DateTime.now();

    final settings = ref.read(settingsProvider);
    _currentEffectiveWpm = settings.gradualSpeedUp
        ? (state.wpm * 0.75).clamp(160, state.wpm).round()
        : state.wpm;

    state = state.copyWith(
      isPlaying: true,
      effectiveWpm: _currentEffectiveWpm,
    );

    if (state.isAudioEnabled) {
      unawaited(_speakCurrentParagraph());
    } else {
      _scheduleCurrentChunkDelay();
    }
  }

  /// Resumes after a temporary lookup pause, rewinding a few words and
  /// restarting at a gentler ramp-up pace so the reader regains momentum.
  Future<void> resumeWithRampBack({int rewindWords = 4}) async {
    if (state.tokens.isEmpty) return;
    final rewound =
        (state.index - rewindWords).clamp(0, state.tokens.length - 1);
    _wordsReadInCurrentSession = 0;
    _nextRampAt = 24;
    _sessionStartTime = DateTime.now();
    _currentEffectiveWpm = (state.wpm * 0.65).clamp(150, state.wpm).round();

    state = state.copyWith(
      index: rewound,
      isPlaying: true,
      isCompleted: false,
      effectiveWpm: _currentEffectiveWpm,
    );

    if (state.isAudioEnabled) {
      await _speakCurrentParagraph();
    } else {
      _scheduleCurrentChunkDelay();
    }
  }

  /// Jumps to the start of the current sentence (if >2 words in) or the
  /// previous sentence, then resumes gently.
  Future<void> replayLastSentence() async {
    if (state.tokens.isEmpty || state.paragraphs.isEmpty) return;

    final pIdx = state.currentParagraphIndex;
    final currentP = state.paragraphs[pIdx];
    final offset = state.index - currentP.globalStartIndex;
    final target = offset > 2
        ? currentP.globalStartIndex
        : (pIdx > 0 ? state.paragraphs[pIdx - 1].globalStartIndex : 0);

    _timer?.cancel();
    _timer = null;
    await _stopTtsInternal();

    final settings = ref.read(settingsProvider);
    _wordsReadInCurrentSession = 0;
    _nextRampAt = 24;
    _sessionStartTime = DateTime.now();
    _currentEffectiveWpm = settings.gradualSpeedUp
        ? (state.wpm * 0.70).clamp(150, state.wpm).round()
        : state.wpm;

    state = state.copyWith(
      index: target,
      isPlaying: true,
      isCompleted: false,
      effectiveWpm: _currentEffectiveWpm,
    );
    await _persist();

    if (state.isAudioEnabled) {
      await _speakCurrentParagraph(fromStartOfParagraph: true);
    } else {
      _scheduleCurrentChunkDelay();
    }
  }

  Future<void> pause() async {
    _timer?.cancel();
    _timer = null;

    final startTime = _sessionStartTime;
    final wordsRead = _wordsReadInCurrentSession;
    _sessionStartTime = null;
    _wordsReadInCurrentSession = 0;

    if (state.isPlaying) {
      state = state.copyWith(isPlaying: false);
    }

    await _stopTtsInternal();

    if (startTime != null && wordsRead > 0) {
      final duration = DateTime.now().difference(startTime).inSeconds;
      if (duration > 0) {
        await ref.read(statsRepositoryProvider).addSession(
              wordsRead,
              duration,
              state.wpm.toDouble(),
            );
      }
    }

    await _persist();
  }

  Future<void> _completeSession() async {
    state = state.copyWith(isPlaying: false, isCompleted: true);
    await pause();
  }

  List<int> _computeTokenOffsets(Paragraph p) {
    final offsets = <int>[];
    var cursor = 0;
    final text = p.text;
    for (final t in p.tokens) {
      final found = text.indexOf(t.word, cursor);
      if (found >= 0) {
        offsets.add(found);
        cursor = found + t.word.length;
      } else {
        offsets.add(cursor.clamp(0, text.length));
        cursor += t.word.length + 1;
      }
    }
    return offsets;
  }

  int _findTokenOffsetForChar(int charStart) {
    final offsets = _ttsTokenOffsets;
    if (offsets.isEmpty) return 0;
    var low = 0;
    var high = offsets.length - 1;
    var best = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (offsets[mid] <= charStart) {
        best = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return best;
  }

  Future<void> _speakCurrentParagraph({bool fromStartOfParagraph = false}) async {
    if (!state.isPlaying || !state.isAudioEnabled || state.paragraphs.isEmpty) {
      return;
    }

    final settings = ref.read(settingsProvider);
    final pIdx = state.currentParagraphIndex;
    final currentP = state.paragraphs[pIdx];
    final fullOffsets = _computeTokenOffsets(currentP);
    if (fullOffsets.isEmpty) return;

    final startTokenOffset = fromStartOfParagraph
        ? 0
        : (state.index - currentP.globalStartIndex)
            .clamp(0, currentP.tokens.length - 1);
    final charBase = fullOffsets[startTokenOffset].clamp(0, currentP.text.length);
    final speakText =
        startTokenOffset == 0 ? currentP.text : currentP.text.substring(charBase);

    _ttsFallbackTimer?.cancel();
    _timer?.cancel();
    _timer = null;

    final epoch = ++_ttsEpoch;
    _ttsParagraphIndex = pIdx;
    _ttsStartTokenOffset = startTokenOffset;
    _ttsTokenOffsets = startTokenOffset == 0
        ? fullOffsets
        : fullOffsets
            .sublist(startTokenOffset)
            .map((o) => math.max(0, o - charBase))
            .toList(growable: false);
    _ttsGotProgress = false;
    _ttsUsingFallback = false;

    await _applyTtsSettings(settings, useNormalRate: false);
    if (epoch != _ttsEpoch || !state.isPlaying || !state.isAudioEnabled) return;

    // If the TTS engine doesn't emit onRangeStart callbacks, fall back smoothly.
    _ttsFallbackTimer = Timer(const Duration(milliseconds: 1200), () {
      if (epoch != _ttsEpoch ||
          !state.isPlaying ||
          !state.isAudioEnabled ||
          _ttsGotProgress) {
        return;
      }
      _ttsUsingFallback = true;
      _scheduleCurrentChunkDelay(maxWpm: 360);
    });

    try {
      await _tts.speak(speakText);
    } catch (_) {}
  }

  void _onTtsProgress(int charStart) {
    if (!state.isPlaying ||
        !state.isAudioEnabled ||
        _ttsParagraphIndex < 0 ||
        _ttsParagraphIndex >= state.paragraphs.length) {
      return;
    }

    _ttsGotProgress = true;
    _ttsUsingFallback = false;
    _ttsFallbackTimer?.cancel();
    _ttsFallbackTimer = null;
    _timer?.cancel();
    _timer = null;

    final para = state.paragraphs[_ttsParagraphIndex];
    final relToken = _findTokenOffsetForChar(charStart);
    final nextIdx = (para.globalStartIndex + _ttsStartTokenOffset + relToken)
        .clamp(0, state.tokens.length - 1);

    if (nextIdx != state.index) {
      if (nextIdx > state.index) {
        _wordsReadInCurrentSession += (nextIdx - state.index);
      }
      state = state.copyWith(index: nextIdx);
    }
  }

  void _onParagraphComplete() {
    if (!state.isPlaying || !state.isAudioEnabled || _ttsParagraphIndex < 0) {
      return;
    }

    _ttsFallbackTimer?.cancel();
    _ttsFallbackTimer = null;
    _timer?.cancel();
    _timer = null;
    _ttsUsingFallback = false;

    final finishedIdx = _ttsParagraphIndex;
    final nextParaIdx = finishedIdx + 1;
    if (nextParaIdx < state.paragraphs.length) {
      final nextStart = state.paragraphs[nextParaIdx].globalStartIndex;
      if (nextStart > state.index) {
        _wordsReadInCurrentSession += (nextStart - state.index);
      }
      final settings = ref.read(settingsProvider);
      if (settings.gradualSpeedUp && _currentEffectiveWpm < state.wpm) {
        if (_wordsReadInCurrentSession >= _nextRampAt) {
          _nextRampAt = _wordsReadInCurrentSession + 30;
          _currentEffectiveWpm =
              (_currentEffectiveWpm + 15).clamp(100, state.wpm);
        }
      }
      state = state.copyWith(
        index: nextStart,
        effectiveWpm: _currentEffectiveWpm,
      );
      unawaited(_speakCurrentParagraph(fromStartOfParagraph: true));
    } else {
      if (state.index < state.tokens.length) {
        _wordsReadInCurrentSession += (state.tokens.length - state.index);
      }
      unawaited(_completeSession());
    }
  }

  void setWpm(double value) {
    final newTarget = value.round().clamp(100, 2500);
    final settings = ref.read(settingsProvider);
    if (!settings.gradualSpeedUp) {
      _currentEffectiveWpm = newTarget;
    } else if (_currentEffectiveWpm > newTarget) {
      _currentEffectiveWpm = newTarget;
    }
    state = state.copyWith(
      wpm: newTarget,
      effectiveWpm: _currentEffectiveWpm,
    );
    _wpmPersistTimer?.cancel();
    _wpmPersistTimer = Timer(const Duration(milliseconds: 300), () {
      final latest = ref.read(settingsProvider);
      if (latest.defaultWpm != newTarget) {
        ref
            .read(settingsProvider.notifier)
            .update(latest.copyWith(defaultWpm: newTarget.clamp(100, 1200)));
      }
    });
  }

  void setChunkSize(int size) {
    final validChunk = size == 3 ? 3 : 1;
    state = state.copyWith(chunkSize: validChunk);
    ref.read(settingsProvider.notifier).update(
          ref.read(settingsProvider).copyWith(defaultChunkSize: validChunk),
        );
  }

  Future<void> seekTo(double percent, {bool persist = true}) async {
    if (state.tokens.isEmpty) return;
    final maxIdx = state.tokens.length - 1;
    final newIndex = (percent * maxIdx).round().clamp(0, maxIdx);
    final oldParaIndex = state.currentParagraphIndex;
    state = state.copyWith(index: newIndex, isCompleted: false);

    if (state.isPlaying &&
        state.isAudioEnabled &&
        state.currentParagraphIndex != oldParaIndex) {
      await _stopTtsInternal();
      unawaited(_speakCurrentParagraph());
    }
    if (persist) {
      await _persist();
    }
  }

  Future<void> commitSeek() async {
    await _persist();
  }

  Future<void> jumpToIndex(int i, {bool persist = true}) async {
    if (state.tokens.isEmpty) return;
    final maxIdx = state.tokens.length - 1;
    final oldParaIndex = state.currentParagraphIndex;
    state = state.copyWith(
      index: i.clamp(0, maxIdx),
      isCompleted: false,
    );

    if (state.isPlaying &&
        state.isAudioEnabled &&
        state.currentParagraphIndex != oldParaIndex) {
      await _stopTtsInternal();
      unawaited(_speakCurrentParagraph());
    }
    if (persist) {
      await _persist();
    }
  }

  /// Hardware volume-key handler:
  /// - When paused: steps ±1 chunk.
  /// - When playing: adjusts WPM ±25.
  void stepByChunk(int direction) {
    if (direction == 0 || state.tokens.isEmpty) return;
    final sign = direction > 0 ? 1 : -1;
    if (state.isPlaying) {
      setWpm((state.wpm + sign * 25).toDouble());
      return;
    }

    if (sign > 0) {
      final step = _resolveCurrentStepCount();
      unawaited(jumpToIndex(state.index + step));
    } else {
      final step = state.isSmartChunk ? 2 : 1;
      unawaited(jumpToIndex(state.index - step));
    }
  }

  static const String aiKeyRequiredSentinel = 'AI_KEY_REQUIRED';

  Future<String?> transform(
      Future<String> Function(AIProvider provider) action) async {
    final aiService = ref.read(aiServiceProvider);
    final provider = await aiService.getProvider();
    if (provider == null) return aiKeyRequiredSentinel;

    if (state.isPlaying) await pause();
    state = state.copyWith(isLoadingAI: true);

    try {
      final transformedText = await action(provider);
      if (transformedText.isNotEmpty) {
        final paragraphs = paragraphize(transformedText);
        state = state.copyWith(
          content: transformedText,
          tokens: paragraphs.expand((p) => p.tokens).toList(),
          paragraphs: paragraphs,
          index: 0,
          isCompleted: false,
          isLoadingAI: false,
        );
        await _persist();
        return null;
      } else {
        state = state.copyWith(isLoadingAI: false);
        return 'The AI returned an empty response. Please try again.';
      }
    } catch (e) {
      state = state.copyWith(isLoadingAI: false);
      return AiErrorMapper.friendly(e, providerName: provider.meta.name);
    }
  }

  Future<void> nextParagraph() async {
    if (state.paragraphs.isEmpty) return;
    final currentPara = state.currentParagraphIndex;
    if (currentPara < state.paragraphs.length - 1) {
      await jumpToIndex(state.paragraphs[currentPara + 1].globalStartIndex);
    }
  }

  Future<void> previousParagraph() async {
    if (state.paragraphs.isEmpty) return;
    final currentPara = state.currentParagraphIndex;
    if (currentPara > 0) {
      await jumpToIndex(state.paragraphs[currentPara - 1].globalStartIndex);
    }
  }

  Future<void> skipWords(int count) async {
    await jumpToIndex(state.index + count);
  }

  Future<void> skipForward() async => skipWords(state.chunkSize * 2);
  Future<void> skipBackward() async => skipWords(-state.chunkSize * 2);

  void _scheduleNextTick(Duration fromNow) {
    _timer?.cancel();
    _nextTickAt = DateTime.now().add(fromNow);
    _timer = Timer(fromNow, _onTick);
  }

  void _onTick() {
    if (!state.isPlaying || state.tokens.isEmpty) return;

    final step = _resolveCurrentStepCount();
    final endAfterStep = state.index + step;
    if (state.index >= state.tokens.length - 1 ||
        endAfterStep >= state.tokens.length) {
      _wordsReadInCurrentSession += (state.tokens.length - state.index);
      unawaited(_completeSession());
      return;
    }

    final oldParaIndex = state.currentParagraphIndex;
    final nextIndex = endAfterStep.clamp(0, state.tokens.length - 1);
    _wordsReadInCurrentSession += (nextIndex - state.index);

    final settings = ref.read(settingsProvider);

    // Gradual Acceleration Engine:
    // If enabled, ramp up WPM every 30 words read by +15 WPM until target state.wpm is reached.
    if (settings.gradualSpeedUp && _currentEffectiveWpm < state.wpm) {
      if (_wordsReadInCurrentSession >= _nextRampAt) {
        _nextRampAt = _wordsReadInCurrentSession + 30;
        _currentEffectiveWpm =
            (_currentEffectiveWpm + 15).clamp(100, state.wpm);
      }
    }

    state = state.copyWith(
      index: nextIndex,
      effectiveWpm: _currentEffectiveWpm,
    );

    if (state.isAudioEnabled &&
        !_ttsUsingFallback &&
        state.currentParagraphIndex != oldParaIndex) {
      unawaited(() async {
        await _stopTtsInternal();
        await _speakCurrentParagraph();
      }());
      return;
    }

    final delay = _delayForCurrentChunk(
      maxWpm: _ttsUsingFallback ? 360 : null,
    );

    final now = DateTime.now();
    final ideal = (_nextTickAt ?? now).add(delay);
    final driftAware = ideal.difference(now);
    _scheduleNextTick(driftAware.isNegative ? Duration.zero : driftAware);
  }

  Future<void> _persist() async {
    if (state.sessionId.isEmpty) return;
    await _repo.save(Session(
      id: state.sessionId,
      title: state.title,
      content: state.content,
      position: state.index,
      wpm: state.wpm,
      updatedAt: DateTime.now(),
    ));
    ref.read(smartBackupServiceProvider).scheduleAutoBackup();
  }
}

final readerProvider =
    NotifierProvider<ReaderController, ReaderState>(ReaderController.new);
