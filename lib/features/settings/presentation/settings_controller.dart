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

    state = state.copyWith(
      defaultWpm: prefs.getInt('defaultWpm') ?? state.defaultWpm,
      defaultChunkSize: savedChunk == 3 ? 3 : 1,
      fontSize: savedFontSize.clamp(20.0, 36.0),
      pauseOnPunctuation:
          prefs.getBool('pauseOnPunctuation') ?? state.pauseOnPunctuation,
      orpColorValue: prefs.getInt('orpColorValue') ?? state.orpColorValue,
      themeMode:
          ThemeMode.values[prefs.getInt('themeMode') ?? state.themeMode.index],
      showOledBlack: prefs.getBool('showOledBlack') ?? state.showOledBlack,
      fontFamily: prefs.getString('fontFamily') ?? state.fontFamily,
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
    await prefs.setInt('orpColorValue', state.orpColorValue);
    await prefs.setInt('themeMode', state.themeMode.index);
    await prefs.setBool('showOledBlack', state.showOledBlack);
    await prefs.setString('fontFamily', state.fontFamily);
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
