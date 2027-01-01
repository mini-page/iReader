import 'package:flutter/material.dart';

class AppSettings {
  final int defaultWpm;
  final int defaultChunkSize; // Only 1 or 3
  final double fontSize; // 20.0 to 36.0
  final bool pauseOnPunctuation;
  final double commaPauseScale; // 1.0 to 2.5
  final double sentencePauseScale; // 1.0 to 3.5
  final double paragraphPauseScale; // 1.0 to 4.5
  final bool adaptiveWordLength;
  final int orpColorValue;
  final ThemeMode themeMode;
  final String readerThemePreset; // 'auto' | 'oled' | 'slate' | 'cream' | 'sepia'
  final bool showOledBlack;
  final String fontFamily;
  final bool readingRuler;
  final bool volumeKeyStepping;
  final String? ttsVoiceName;
  final String? ttsVoiceLocale;
  final double ttsPitch; // 0.6 to 1.5
  final double ttsRateMultiplier; // 0.6 to 1.4
  final bool useInAppDocumentBrowser; // Default OFF: opens system picker directly
  final bool hasCompletedOnboarding;
  final bool hasRunDemo;
  final bool hideStatusBar;
  final bool showNavLabels;
  final bool gradualSpeedUp;
  final bool bionicReading;
  final bool hasCompletedTour;
  final bool hasShownStarPrompt;

  const AppSettings({
    this.defaultWpm = 350,
    this.defaultChunkSize = 1,
    this.fontSize = 32.0,
    this.pauseOnPunctuation = true,
    this.commaPauseScale = 1.45,
    this.sentencePauseScale = 2.10,
    this.paragraphPauseScale = 2.80,
    this.adaptiveWordLength = true,
    this.orpColorValue = 0xFFFF3B3B,
    this.themeMode = ThemeMode.dark,
    this.readerThemePreset = 'auto',
    this.showOledBlack = true,
    this.fontFamily = 'Inter',
    this.readingRuler = true,
    this.volumeKeyStepping = false,
    this.ttsVoiceName,
    this.ttsVoiceLocale,
    this.ttsPitch = 1.0,
    this.ttsRateMultiplier = 1.0,
    this.useInAppDocumentBrowser = false,
    this.hasCompletedOnboarding = false,
    this.hasRunDemo = false,
    this.hideStatusBar = false,
    this.showNavLabels = true,
    this.gradualSpeedUp = true,
    this.bionicReading = false,
    this.hasCompletedTour = false,
    this.hasShownStarPrompt = false,
  });

  factory AppSettings.initial() => const AppSettings();

  static const _sentinel = Object();

  AppSettings copyWith({
    int? defaultWpm,
    int? defaultChunkSize,
    double? fontSize,
    bool? pauseOnPunctuation,
    double? commaPauseScale,
    double? sentencePauseScale,
    double? paragraphPauseScale,
    bool? adaptiveWordLength,
    int? orpColorValue,
    ThemeMode? themeMode,
    String? readerThemePreset,
    bool? showOledBlack,
    String? fontFamily,
    bool? readingRuler,
    bool? volumeKeyStepping,
    Object? ttsVoiceName = _sentinel,
    Object? ttsVoiceLocale = _sentinel,
    double? ttsPitch,
    double? ttsRateMultiplier,
    bool? useInAppDocumentBrowser,
    bool? hasCompletedOnboarding,
    bool? hasRunDemo,
    bool? hideStatusBar,
    bool? showNavLabels,
    bool? gradualSpeedUp,
    bool? bionicReading,
    bool? hasCompletedTour,
    bool? hasShownStarPrompt,
  }) =>
      AppSettings(
        defaultWpm: defaultWpm ?? this.defaultWpm,
        defaultChunkSize: defaultChunkSize != null
            ? (defaultChunkSize == 3 ? 3 : 1)
            : this.defaultChunkSize,
        fontSize:
            fontSize != null ? fontSize.clamp(20.0, 36.0) : this.fontSize,
        pauseOnPunctuation: pauseOnPunctuation ?? this.pauseOnPunctuation,
        commaPauseScale: commaPauseScale != null
            ? commaPauseScale.clamp(1.0, 2.5)
            : this.commaPauseScale,
        sentencePauseScale: sentencePauseScale != null
            ? sentencePauseScale.clamp(1.0, 3.5)
            : this.sentencePauseScale,
        paragraphPauseScale: paragraphPauseScale != null
            ? paragraphPauseScale.clamp(1.0, 4.5)
            : this.paragraphPauseScale,
        adaptiveWordLength: adaptiveWordLength ?? this.adaptiveWordLength,
        orpColorValue: orpColorValue ?? this.orpColorValue,
        themeMode: themeMode ?? this.themeMode,
        readerThemePreset: readerThemePreset ?? this.readerThemePreset,
        showOledBlack: showOledBlack ?? this.showOledBlack,
        fontFamily: fontFamily ?? this.fontFamily,
        readingRuler: readingRuler ?? this.readingRuler,
        volumeKeyStepping: volumeKeyStepping ?? this.volumeKeyStepping,
        ttsVoiceName: identical(ttsVoiceName, _sentinel)
            ? this.ttsVoiceName
            : ttsVoiceName as String?,
        ttsVoiceLocale: identical(ttsVoiceLocale, _sentinel)
            ? this.ttsVoiceLocale
            : ttsVoiceLocale as String?,
        ttsPitch:
            ttsPitch != null ? ttsPitch.clamp(0.6, 1.5) : this.ttsPitch,
        ttsRateMultiplier: ttsRateMultiplier != null
            ? ttsRateMultiplier.clamp(0.6, 1.4)
            : this.ttsRateMultiplier,
        useInAppDocumentBrowser:
            useInAppDocumentBrowser ?? this.useInAppDocumentBrowser,
        hasCompletedOnboarding:
            hasCompletedOnboarding ?? this.hasCompletedOnboarding,
        hasRunDemo: hasRunDemo ?? this.hasRunDemo,
        hideStatusBar: hideStatusBar ?? this.hideStatusBar,
        showNavLabels: showNavLabels ?? this.showNavLabels,
        gradualSpeedUp: gradualSpeedUp ?? this.gradualSpeedUp,
        bionicReading: bionicReading ?? this.bionicReading,
        hasCompletedTour: hasCompletedTour ?? this.hasCompletedTour,
        hasShownStarPrompt: hasShownStarPrompt ?? this.hasShownStarPrompt,
      );
}
