import 'package:flutter/material.dart';

import '../../shared/models/app_settings.dart';

enum ReaderThemePreset {
  auto('auto', 'Auto', 'Auto'),
  oled('oled', 'Pure', 'OLED'),
  slate('slate', 'Slate', 'Slate'),
  cream('cream', 'Cream', 'Warm'),
  sepia('sepia', 'Sepia', 'Espresso');

  final String id;
  final String lightLabel;
  final String darkLabel;

  const ReaderThemePreset(this.id, this.lightLabel, this.darkLabel);

  String get label => darkLabel;

  String labelFor(bool isDark) => isDark ? darkLabel : lightLabel;

  static ReaderThemePreset fromId(String? id) {
    for (final preset in values) {
      if (preset.id == id) return preset;
    }
    return ReaderThemePreset.auto;
  }
}

class ReaderPalette {
  final ReaderThemePreset preset;
  final Color background;
  final Color surface;
  final Color text;
  final Color muted;
  final Color accent;
  final bool isDark;

  const ReaderPalette({
    required this.preset,
    required this.background,
    required this.surface,
    required this.text,
    required this.muted,
    required this.accent,
    required this.isDark,
  });

  Color get onAccent =>
      accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;

  Color get swatchColor => background;

  /// Resolves the active reader palette from [settings] and [systemBrightness].
  ///
  /// Every paper preset now provides both a tuned **Light** and **Dark**
  /// version so toggling Dark/Light mode always preserves the user's chosen
  /// paper family.
  static ReaderPalette resolve(
    AppSettings settings,
    Brightness systemBrightness, {
    bool? forceDark,
  }) {
    final preset = ReaderThemePreset.fromId(settings.readerThemePreset);
    final effectiveDark = forceDark ??
        (settings.themeMode == ThemeMode.dark ||
            (settings.themeMode == ThemeMode.system &&
                systemBrightness == Brightness.dark));
    final userAccent = Color(settings.orpColorValue);
    final hasCustomAccent = settings.orpColorValue != 0xFFFF3B3B;

    switch (preset) {
      case ReaderThemePreset.oled:
        if (effectiveDark) {
          return ReaderPalette(
            preset: preset,
            background: const Color(0xFF000000),
            surface: const Color(0xFF141416),
            text: const Color(0xFFF5F5F7),
            muted: const Color(0xFF8E8E93),
            accent: userAccent,
            isDark: true,
          );
        }
        return ReaderPalette(
          preset: preset,
          background: const Color(0xFFFFFFFF),
          surface: const Color(0xFFF4F5F7),
          text: const Color(0xFF0C0C0E),
          muted: const Color(0xFF63636A),
          accent: userAccent,
          isDark: false,
        );

      case ReaderThemePreset.slate:
        if (effectiveDark) {
          return ReaderPalette(
            preset: preset,
            background: const Color(0xFF151A22),
            surface: const Color(0xFF1F2632),
            text: const Color(0xFFE6EBF3),
            muted: const Color(0xFF8E9AAF),
            accent: hasCustomAccent ? userAccent : const Color(0xFF5FA8FF),
            isDark: true,
          );
        }
        return ReaderPalette(
          preset: preset,
          background: const Color(0xFFEEF2F7),
          surface: const Color(0xFFFFFFFF),
          text: const Color(0xFF1A222E),
          muted: const Color(0xFF5E6B7E),
          accent: hasCustomAccent ? userAccent : const Color(0xFF2B6CB0),
          isDark: false,
        );

      case ReaderThemePreset.cream:
        if (effectiveDark) {
          return ReaderPalette(
            preset: preset,
            background: const Color(0xFF1A1714),
            surface: const Color(0xFF25211C),
            text: const Color(0xFFEDE4D6),
            muted: const Color(0xFF9F9483),
            accent: hasCustomAccent ? userAccent : const Color(0xFFE06A4E),
            isDark: true,
          );
        }
        return ReaderPalette(
          preset: preset,
          background: const Color(0xFFFBF6EC),
          surface: const Color(0xFFF2EADF),
          text: const Color(0xFF27211B),
          muted: const Color(0xFF6E6253),
          accent: hasCustomAccent ? userAccent : const Color(0xFFC83E2B),
          isDark: false,
        );

      case ReaderThemePreset.sepia:
        if (effectiveDark) {
          return ReaderPalette(
            preset: preset,
            background: const Color(0xFF211A12),
            surface: const Color(0xFF2E2419),
            text: const Color(0xFFE8D8BC),
            muted: const Color(0xFFA08B6D),
            accent: hasCustomAccent ? userAccent : const Color(0xFFD9773A),
            isDark: true,
          );
        }
        return ReaderPalette(
          preset: preset,
          background: const Color(0xFFF2E4C8),
          surface: const Color(0xFFE7D6B5),
          text: const Color(0xFF3A2B1A),
          muted: const Color(0xFF705A3F),
          accent: hasCustomAccent ? userAccent : const Color(0xFFA63A1E),
          isDark: false,
        );

      case ReaderThemePreset.auto:
        if (effectiveDark) {
          return ReaderPalette(
            preset: preset,
            background: settings.showOledBlack
                ? const Color(0xFF000000)
                : const Color(0xFF121214),
            surface: const Color(0xFF1C1C1E),
            text: const Color(0xFFFFFFFF),
            muted: const Color(0xFF98989F),
            accent: userAccent,
            isDark: true,
          );
        }
        return ReaderPalette(
          preset: preset,
          background: const Color(0xFFF7F7F8),
          surface: const Color(0xFFFFFFFF),
          text: const Color(0xFF111113),
          muted: const Color(0xFF64646B),
          accent: userAccent,
          isDark: false,
        );
    }
  }
}
