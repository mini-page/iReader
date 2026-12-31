import 'package:flutter/material.dart';

class AppSettings {
  final int defaultWpm;
  final int defaultChunkSize; // Only 1 or 3
  final double fontSize; // 20.0 to 36.0
  final bool pauseOnPunctuation;
  final int orpColorValue;
  final ThemeMode themeMode;
  final bool showOledBlack;
  final String fontFamily;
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
    this.orpColorValue = 0xFFFF3B3B,
    this.themeMode = ThemeMode.dark,
    this.showOledBlack = true,
    this.fontFamily = 'Inter',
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

  AppSettings copyWith({
    int? defaultWpm,
    int? defaultChunkSize,
    double? fontSize,
    bool? pauseOnPunctuation,
    int? orpColorValue,
    ThemeMode? themeMode,
    bool? showOledBlack,
    String? fontFamily,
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
        fontSize: fontSize != null
            ? fontSize.clamp(20.0, 36.0)
            : this.fontSize,
        pauseOnPunctuation: pauseOnPunctuation ?? this.pauseOnPunctuation,
        orpColorValue: orpColorValue ?? this.orpColorValue,
        themeMode: themeMode ?? this.themeMode,
        showOledBlack: showOledBlack ?? this.showOledBlack,
        fontFamily: fontFamily ?? this.fontFamily,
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
