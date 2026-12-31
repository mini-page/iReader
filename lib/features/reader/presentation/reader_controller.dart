import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:uuid/uuid.dart';

import 'package:red_reader/features/library/data/session_repository.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/shared/models/session.dart';
import 'package:red_reader/features/reader/domain/reader_engine.dart';
import 'package:red_reader/features/reader/domain/smart_chunk.dart';
import 'package:red_reader/core/services/ai_service.dart';
import 'package:red_reader/core/services/smart_backup_service.dart';
import 'package:red_reader/features/stats/data/stats_repository.dart';
import 'package:red_reader/features/bookmarks/presentation/bookmarks_provider.dart';
import 'package:red_reader/features/bookmarks/data/bookmark_repository.dart';
import 'package:red_reader/features/bookmarks/domain/bookmark.dart';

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

  int get currentParagraphIndex {
    if (paragraphs.isEmpty) return 0;
    final safeIdx = tokens.isEmpty ? 0 : index.clamp(0, tokens.length - 1);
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

  List<Token> tokensForCount(int count) {
    if (tokens.isEmpty) return const [];
    final safeStart = index.clamp(0, tokens.length - 1);
    final end = (safeStart + count).clamp(safeStart + 1, tokens.length);
    return tokens.sublist(safeStart, end);
  }

  String get activeSentence {
    if (paragraphs.isEmpty || tokens.isEmpty) return '';
    final p = paragraphs[currentParagraphIndex];
    final safeIdx = index.clamp(0, tokens.length - 1);
    final offset = safeIdx - p.globalStartIndex;
    return extractActiveSentence(p, offset);
  }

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
    final safeIndex = newTokens.isEmpty
        ? 0
        : targetIndex.clamp(0, newTokens.length - 1);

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

final bookmarkRepositoryProvider = Provider((ref) => BookmarkRepository());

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

  void updateViewportMetrics({
    required double width,
    required double fontSize,
    required String fontFamily,
  }) {
    _viewportWidth = width;
    _viewportFontSize = fontSize;
    _viewportFontFamily = fontFamily;
  }

  int _resolveCurrentStepCount() {
    if (!state.isSmartChunk) return 1;
    return resolveSmartChunkCount(
      tokens: state.tokens,
      startIndex: state.index,
      availableWidth: _viewportWidth,
      fontSize: _viewportFontSize,
      fontFamily: _viewportFontFamily,
    );
  }

  @override
  ReaderState build() {
    final settings = ref.read(settingsProvider);
    if (!_ttsInitialized) {
      _initTts();
      _ttsInitialized = true;
    }
    ref.onDispose(() {
      _timer?.cancel();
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
    _tts.setErrorHandler((_) {
      // Avoid crashing or leaving reader stuck if TTS engine fails
    });
  }

  SessionRepository get _repo => ref.read(sessionRepositoryProvider);
  BookmarkRepository get _bookmarkRepo => ref.read(bookmarkRepositoryProvider);
  Timer? _timer;
  DateTime? _nextTickAt;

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
      await _bookmarkRepo.add(Bookmark(
        id: bookmarkId,
        word: currentWord,
        index: idx,
        sessionId: state.sessionId,
        sessionTitle: state.title,
        createdAt: DateTime.now(),
      ));
    } else {
      await _bookmarkRepo.delete(bookmarkId);
    }

    ref.invalidate(bookmarksProvider);
  }

  Future<void> speakWords(String text) async {
    await _tts.speak(text);
  }

  Future<void> loadText(String title, String content,
      {int? start, int? wpm, int? chunkSize}) async {
    final paragraphs = paragraphize(content);
    final tokens = paragraphs.expand((p) => p.tokens).toList();
    final id = _uuid.v4();
    final settings = ref.read(settingsProvider);

    final targetWpm = wpm ?? settings.defaultWpm;
    _currentEffectiveWpm = settings.gradualSpeedUp
        ? (targetWpm * 0.75).clamp(160, targetWpm).round()
        : targetWpm;

    final effectiveChunk = (chunkSize ?? settings.defaultChunkSize) == 3 ? 3 : 1;
    final safeIndex = tokens.isEmpty ? 0 : (start ?? 0).clamp(0, tokens.length - 1);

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
    final paragraphs = paragraphize(s.content);
    final tokens = paragraphs.expand((p) => p.tokens).toList();
    final settings = ref.read(settingsProvider);

    final bks = await _bookmarkRepo.bySession(s.id);
    final bookmarkIndices = bks.map((b) => b.index).toSet();

    _currentEffectiveWpm = settings.gradualSpeedUp
        ? (s.wpm * 0.75).clamp(160, s.wpm).round()
        : s.wpm;

    final safeIndex = tokens.isEmpty ? 0 : s.position.clamp(0, tokens.length - 1);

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
    if (state.isPlaying && !newValue) _tts.stop();
    state = state.copyWith(isAudioEnabled: newValue);
    if (state.isPlaying && newValue) _speakCurrentParagraph();
  }

  void play() {
    if (state.tokens.isEmpty || state.isCompleted) return;
    _wordsReadInCurrentSession = 0;
    _nextRampAt = 30;
    _sessionStartTime = DateTime.now();

    final settings = ref.read(settingsProvider);
    if (settings.gradualSpeedUp) {
      _currentEffectiveWpm = (state.wpm * 0.75).clamp(160, state.wpm).round();
    } else {
      _currentEffectiveWpm = state.wpm;
    }

    state = state.copyWith(
      isPlaying: true,
      effectiveWpm: _currentEffectiveWpm,
    );

    if (state.isAudioEnabled) {
      _speakCurrentParagraph();
    }
    _scheduleNextTick(baseDelayForWpm(_currentEffectiveWpm));
  }

  /// Resumes after a temporary lookup pause, rewinding a few words and
  /// restarting at a gentler ramp-up pace so the reader regains momentum.
  Future<void> resumeWithRampBack({int rewindWords = 4}) async {
    if (state.tokens.isEmpty) return;
    final rewound = (state.index - rewindWords).clamp(0, state.tokens.length - 1);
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
      _speakCurrentParagraph();
    }
    _scheduleNextTick(baseDelayForWpm(_currentEffectiveWpm));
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

    try {
      await _tts.stop();
    } catch (_) {}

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

  void _speakCurrentParagraph() async {
    if (!state.isPlaying || !state.isAudioEnabled || state.paragraphs.isEmpty) {
      return;
    }

    final currentP = state.paragraphs[state.currentParagraphIndex];
    double rate = (_currentEffectiveWpm / 380).clamp(0.2, 1.0);
    await _tts.setSpeechRate(rate);
    await _tts.speak(currentP.text);
  }

  void _onParagraphComplete() {
    if (!state.isPlaying || !state.isAudioEnabled) return;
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
  }

  void setChunkSize(int size) {
    final validChunk = size == 3 ? 3 : 1;
    state = state.copyWith(chunkSize: validChunk);
    ref.read(settingsProvider.notifier).update(
          ref.read(settingsProvider).copyWith(defaultChunkSize: validChunk),
        );
  }

  Future<void> seekTo(double percent) async {
    if (state.tokens.isEmpty) return;
    final maxIdx = state.tokens.length - 1;
    final newIndex = (percent * maxIdx).round().clamp(0, maxIdx);
    final oldParaIndex = state.currentParagraphIndex;
    state = state.copyWith(index: newIndex, isCompleted: false);

    if (state.isPlaying &&
        state.isAudioEnabled &&
        state.currentParagraphIndex != oldParaIndex) {
      _tts.stop();
      _speakCurrentParagraph();
    }
    await _persist();
  }

  Future<void> jumpToIndex(int i) async {
    if (state.tokens.isEmpty) return;
    final maxIdx = state.tokens.length - 1;
    final oldParaIndex = state.currentParagraphIndex;
    state = state.copyWith(
        index: i.clamp(0, maxIdx), isCompleted: false);

    if (state.isPlaying &&
        state.isAudioEnabled &&
        state.currentParagraphIndex != oldParaIndex) {
      _tts.stop();
      _speakCurrentParagraph();
    }
    await _persist();
  }

  Future<String?> transform(
      Future<String> Function(AIProvider provider) action) async {
    final aiService = ref.read(aiServiceProvider);
    final provider = await aiService.getProvider();
    if (provider == null) return "AI Provider not configured";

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
        return "Empty response from AI";
      }
    } catch (e) {
      state = state.copyWith(isLoadingAI: false);
      return e.toString().replaceAll("Exception: ", "");
    }
  }

  Future<void> nextParagraph() async {
    if (state.paragraphs.isEmpty) return;
    final currentPara = state.currentParagraphIndex;
    if (currentPara < state.paragraphs.length - 1) {
      jumpToIndex(state.paragraphs[currentPara + 1].globalStartIndex);
    }
  }

  Future<void> previousParagraph() async {
    if (state.paragraphs.isEmpty) return;
    final currentPara = state.currentParagraphIndex;
    if (currentPara > 0) {
      jumpToIndex(state.paragraphs[currentPara - 1].globalStartIndex);
    }
  }

  Future<void> skipWords(int count) async {
    jumpToIndex(state.index + count);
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
    if (state.index >= state.tokens.length - 1) {
      state = state.copyWith(isPlaying: false, isCompleted: true);
      pause();
      return;
    }

    final oldParaIndex = state.currentParagraphIndex;
    final step = _resolveCurrentStepCount();
    final chunkTokens = state.tokensForCount(step);
    final nextIndex =
        (state.index + step).clamp(0, state.tokens.length - 1);
    _wordsReadInCurrentSession += step;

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

    if (state.isAudioEnabled && state.currentParagraphIndex != oldParaIndex) {
      _tts.stop();
      _speakCurrentParagraph();
    }

    final base = baseDelayForWpm(_currentEffectiveWpm);
    Duration delay = Duration.zero;
    for (final token in chunkTokens) {
      delay += adjustDelay(
        token.word,
        base,
        pauseOnPunctuation: settings.pauseOnPunctuation,
      );
    }
    if (delay == Duration.zero) {
      delay = base;
    }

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

final sessionRepositoryProvider =
    Provider<SessionRepository>((ref) => SessionRepository());
final readerProvider =
    NotifierProvider<ReaderController, ReaderState>(ReaderController.new);
