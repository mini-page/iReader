import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../shared/models/app_settings.dart';

class SettingsController extends Notifier<AppSettings> {
  Future<void>? _loadFuture;

  @override
  AppSettings build() {
    _loadFuture = _load();
    return const AppSettings();
  }

  /// Resolves once persisted preferences have been loaded into [state].
  Future<void> ensureLoaded() => _loadFuture ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final hideStatusBar = prefs.getBool('hideStatusBar') ?? state.hideStatusBar;
    final savedChunk = prefs.getInt('defaultChunkSize') ?? state.defaultChunkSize;
    final savedFontSize = prefs.getDouble('fontSize') ?? state.fontSize;
    final rawThemeIdx = prefs.getInt('themeMode') ?? state.themeMode.index;
    final safeThemeIdx = rawThemeIdx.clamp(0, ThemeMode.values.length - 1);

    state = state.copyWith(
      defaultWpm: prefs.getInt('defaultWpm') ?? state.defaultWpm,
      defaultChunkSize: savedChunk == 3 ? 3 : 1,
      fontSize: savedFontSize.clamp(20.0, 36.0),
      pauseOnPunctuation:
          prefs.getBool('pauseOnPunctuation') ?? state.pauseOnPunctuation,
      commaPauseScale:
          (prefs.getDouble('commaPauseScale') ?? state.commaPauseScale)
              .clamp(1.0, 2.5),
      sentencePauseScale:
          (prefs.getDouble('sentencePauseScale') ?? state.sentencePauseScale)
              .clamp(1.0, 3.5),
      paragraphPauseScale:
          (prefs.getDouble('paragraphPauseScale') ?? state.paragraphPauseScale)
              .clamp(1.0, 4.5),
      adaptiveWordLength:
          prefs.getBool('adaptiveWordLength') ?? state.adaptiveWordLength,
      orpColorValue: prefs.getInt('orpColorValue') ?? state.orpColorValue,
      themeMode: ThemeMode.values[safeThemeIdx],
      readerThemePreset:
          prefs.getString('readerThemePreset') ?? state.readerThemePreset,
      showOledBlack: prefs.getBool('showOledBlack') ?? state.showOledBlack,
      fontFamily: prefs.getString('fontFamily') ?? state.fontFamily,
      readingRuler: prefs.getBool('readingRuler') ?? state.readingRuler,
      volumeKeyStepping:
          prefs.getBool('volumeKeyStepping') ?? state.volumeKeyStepping,
      ttsVoiceName: prefs.getString('ttsVoiceName'),
      ttsVoiceLocale: prefs.getString('ttsVoiceLocale'),
      ttsPitch: (prefs.getDouble('ttsPitch') ?? state.ttsPitch).clamp(0.6, 1.5),
      ttsRateMultiplier:
          (prefs.getDouble('ttsRateMultiplier') ?? state.ttsRateMultiplier)
              .clamp(0.6, 1.4),
      useInAppDocumentBrowser: prefs.getBool('useInAppDocumentBrowser') ??
          state.useInAppDocumentBrowser,
      hasCompletedOnboarding: prefs.getBool('hasCompletedOnboarding') ??
          state.hasCompletedOnboarding,
      hasRunDemo: prefs.getBool('hasRunDemo') ?? state.hasRunDemo,
      hideStatusBar: hideStatusBar,
      showNavLabels: prefs.getBool('showNavLabels') ?? state.showNavLabels,
      gradualSpeedUp: prefs.getBool('gradualSpeedUp') ?? state.gradualSpeedUp,
      bionicReading: prefs.getBool('bionicReading') ?? state.bionicReading,
      hasCompletedTour:
          prefs.getBool('hasCompletedTour') ?? state.hasCompletedTour,
      hasShownStarPrompt:
          prefs.getBool('hasShownStarPrompt') ?? state.hasShownStarPrompt,
    );
    _applySystemUi(hideStatusBar);
  }

  void _applySystemUi(bool hide) {
    if (hide) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  Future<void> update(AppSettings next) async {
    final hideStatusBarChanged = state.hideStatusBar != next.hideStatusBar;
    final sanitizedChunk = next.defaultChunkSize == 3 ? 3 : 1;
    final sanitizedFontSize = next.fontSize.clamp(20.0, 36.0);
    state = next.copyWith(
      defaultChunkSize: sanitizedChunk,
      fontSize: sanitizedFontSize,
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('defaultWpm', state.defaultWpm);
    await prefs.setInt('defaultChunkSize', state.defaultChunkSize);
    await prefs.setDouble('fontSize', state.fontSize);
    await prefs.setBool('pauseOnPunctuation', state.pauseOnPunctuation);
    await prefs.setDouble('commaPauseScale', state.commaPauseScale);
    await prefs.setDouble('sentencePauseScale', state.sentencePauseScale);
    await prefs.setDouble('paragraphPauseScale', state.paragraphPauseScale);
    await prefs.setBool('adaptiveWordLength', state.adaptiveWordLength);
    await prefs.setInt('orpColorValue', state.orpColorValue);
    await prefs.setInt('themeMode', state.themeMode.index);
    await prefs.setString('readerThemePreset', state.readerThemePreset);
    await prefs.setBool('showOledBlack', state.showOledBlack);
    await prefs.setString('fontFamily', state.fontFamily);
    await prefs.setBool('readingRuler', state.readingRuler);
    await prefs.setBool('volumeKeyStepping', state.volumeKeyStepping);
    if (state.ttsVoiceName != null) {
      await prefs.setString('ttsVoiceName', state.ttsVoiceName!);
    } else {
      await prefs.remove('ttsVoiceName');
    }
    if (state.ttsVoiceLocale != null) {
      await prefs.setString('ttsVoiceLocale', state.ttsVoiceLocale!);
    } else {
      await prefs.remove('ttsVoiceLocale');
    }
    await prefs.setDouble('ttsPitch', state.ttsPitch);
    await prefs.setDouble('ttsRateMultiplier', state.ttsRateMultiplier);
    await prefs.setBool(
        'useInAppDocumentBrowser', state.useInAppDocumentBrowser);
    await prefs.setBool('hasCompletedOnboarding', state.hasCompletedOnboarding);
    await prefs.setBool('hasRunDemo', state.hasRunDemo);
    await prefs.setBool('hideStatusBar', state.hideStatusBar);
    await prefs.setBool('showNavLabels', state.showNavLabels);
    await prefs.setBool('gradualSpeedUp', state.gradualSpeedUp);
    await prefs.setBool('bionicReading', state.bionicReading);
    await prefs.setBool('hasCompletedTour', state.hasCompletedTour);
    await prefs.setBool('hasShownStarPrompt', state.hasShownStarPrompt);

    if (hideStatusBarChanged) {
      _applySystemUi(state.hideStatusBar);
    }
  }

  Future<void> completeOnboarding() async {
    await update(state.copyWith(hasCompletedOnboarding: true));
  }

  Future<void> completeDemo() async {
    await update(state.copyWith(hasRunDemo: true));
  }

  Future<void> completeTour() async {
    await update(state.copyWith(hasCompletedTour: true));
  }

  Future<void> completeStarPrompt() async {
    await update(state.copyWith(hasShownStarPrompt: true));
  }

  Future<void> resetAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    state = AppSettings.initial();
    _applySystemUi(state.hideStatusBar);
  }
}

final settingsProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);
