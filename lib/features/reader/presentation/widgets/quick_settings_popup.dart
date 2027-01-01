import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:red_reader/core/services/ai_service.dart';
import 'package:red_reader/core/theme/reader_theme.dart';
import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/reader/presentation/reader_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/features/settings/presentation/settings_screen.dart';
import 'package:red_reader/shared/models/app_settings.dart';
import 'package:red_reader/shared/widgets/app_ui_helpers.dart';
import 'package:red_reader/shared/widgets/circular_theme_reveal.dart';

class QuickSettingsPopup extends ConsumerStatefulWidget {
  final Future<void> Function(Future<String> Function(AIProvider p) action)
      onRunTransform;
  final VoidCallback? onClose;

  const QuickSettingsPopup({
    super.key,
    required this.onRunTransform,
    this.onClose,
  });

  @override
  ConsumerState<QuickSettingsPopup> createState() => _QuickSettingsPopupState();
}

class _QuickSettingsPopupState extends ConsumerState<QuickSettingsPopup> {
  bool _pacingExpanded = false;
  final GlobalKey _lightToggleKey = GlobalKey();
  final GlobalKey _darkToggleKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final settingsCtrl = ref.read(settingsProvider.notifier);
    final readerCtrl = ref.read(readerProvider.notifier);
    final readerState = ref.watch(readerProvider);

    final systemBrightness = MediaQuery.platformBrightnessOf(context);
    final palette = ReaderPalette.resolve(settings, systemBrightness);
    final themeIsDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = palette.text;
    final cardColor = palette.surface;
    final accent = palette.accent;

    final size = MediaQuery.of(context).size;
    final width = (size.width * 0.80).clamp(270.0, 360.0);
    final height = (size.height * 0.68).clamp(380.0, 620.0);

    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 260),
      tween: Tween(begin: 0.0, end: 1.0),
      curve: Curves.easeOutBack,
      builder: (context, val, child) {
        return Transform.scale(
          scale: val,
          alignment: Alignment.topRight,
          child: Opacity(
            opacity: val.clamp(0.0, 1.0),
            child: child,
          ),
        );
      },
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: palette.isDark ? 0.55 : 0.12),
              blurRadius: 40,
              offset: const Offset(0, 18),
            ),
          ],
          border: Border.all(color: onSurface.withValues(alpha: 0.08)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                children: [
                  _buildSectionTitle('AI ACTIONS', palette),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 74,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _buildAiActionItem(
                          icon: LucideIcons.fileText,
                          label: 'Summarize',
                          onTap: () {
                            widget.onClose?.call();
                            widget.onRunTransform(
                                (p) => p.summarize(readerState.content));
                          },
                          palette: palette,
                        ),
                        _buildAiActionItem(
                          icon: LucideIcons.wand2,
                          label: 'Simplify',
                          onTap: () {
                            widget.onClose?.call();
                            widget.onRunTransform(
                                (p) => p.simplify(readerState.content));
                          },
                          palette: palette,
                        ),
                        _buildAiActionItem(
                          icon: LucideIcons.languages,
                          label: 'Translate',
                          onTap: () => _showLanguagePicker(
                              context, readerState, palette),
                          palette: palette,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _buildSectionTitle('READING MODES', palette),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _buildModeToggle(
                        icon: LucideIcons.zap,
                        label: 'RSVP',
                        isSelected: readerState.mode == ReadingMode.rsvp,
                        onTap: () => readerCtrl.setMode(ReadingMode.rsvp),
                        palette: palette,
                      ),
                      const SizedBox(width: 10),
                      _buildModeToggle(
                        icon: LucideIcons.alignLeft,
                        label: 'Scroll',
                        isSelected: readerState.mode == ReadingMode.scroll,
                        onTap: () => readerCtrl.setMode(ReadingMode.scroll),
                        palette: palette,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _buildSectionTitle('FOCUS CHUNK', palette),
                  const SizedBox(height: 10),
                  Row(
                    children: [1, 3].map((s) {
                      final isSel = readerState.chunkSize == s;
                      final label = s == 1 ? '1 Word' : 'Smart';
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: s == 1 ? 8 : 0),
                          child: GestureDetector(
                            onTap: () => readerCtrl.setChunkSize(s),
                            child: Container(
                              height: 38,
                              decoration: BoxDecoration(
                                color: isSel
                                    ? accent
                                    : onSurface.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                label,
                                style: TextStyle(
                                  color: isSel
                                      ? palette.onAccent
                                      : onSurface.withValues(alpha: 0.72),
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  _buildSectionTitle('WPM (${readerState.wpm})', palette),
                  _buildThickSlider(
                    value: readerState.wpm.toDouble(),
                    min: 100,
                    max: 1200,
                    onChanged: (v) => readerCtrl.setWpm(v),
                    onAdjust: (delta) =>
                        readerCtrl.setWpm((readerState.wpm + delta).toDouble()),
                    onSurface: onSurface,
                    accent: accent,
                  ),
                  const SizedBox(height: 16),
                  _buildSectionTitle(
                      'FONT SIZE (${settings.fontSize.toInt()}px)', palette),
                  _buildThickSlider(
                    value: settings.fontSize.clamp(20.0, 36.0),
                    min: 20,
                    max: 36,
                    divisions: 8,
                    onChanged: (v) =>
                        settingsCtrl.update(settings.copyWith(fontSize: v)),
                    onAdjust: (delta) => settingsCtrl.update(settings.copyWith(
                      fontSize: (settings.fontSize + (delta > 0 ? 2 : -2))
                          .clamp(20.0, 36.0),
                    )),
                    onSurface: onSurface,
                    accent: accent,
                  ),
                  const SizedBox(height: 18),
                  _buildSectionTitle('THEME', palette),
                  const SizedBox(height: 10),
                  _buildThemeModeToggle(
                    themeIsDark: themeIsDark,
                    settings: settings,
                    settingsCtrl: settingsCtrl,
                    palette: palette,
                  ),
                  const SizedBox(height: 14),
                  _buildSectionTitle('PAPER THEME', palette),
                  const SizedBox(height: 10),
                  _buildPaperPresetRow(
                    settings,
                    settingsCtrl,
                    palette,
                    systemBrightness,
                    themeIsDark,
                  ),
                  const SizedBox(height: 18),
                  _buildSectionTitle('FONT STYLE', palette),
                  const SizedBox(height: 8),
                  _buildFontSelector(context, settings, settingsCtrl, palette),
                  const SizedBox(height: 18),
                  _buildSectionTitle('FOCAL COLOR', palette),
                  const SizedBox(height: 10),
                  _buildColorPicker(settings, settingsCtrl, onSurface),
                  const SizedBox(height: 18),
                  _buildSectionTitle('VOICE & AUDIO', palette),
                  const SizedBox(height: 8),
                  _buildVoiceSelectorTile(context, settings, palette),
                  const SizedBox(height: 18),
                  _buildCollapsiblePacing(settings, settingsCtrl, palette),
                  const SizedBox(height: 12),
                  _buildSectionTitle('OPTIONS', palette),
                  _buildToggle(
                    'Bionic Reading',
                    settings.bionicReading,
                    (v) =>
                        settingsCtrl.update(settings.copyWith(bionicReading: v)),
                    onSurface: onSurface,
                    accentColor: accent,
                  ),
                  _buildToggle(
                    'Gradually Speed Up',
                    settings.gradualSpeedUp,
                    (v) => settingsCtrl
                        .update(settings.copyWith(gradualSpeedUp: v)),
                    onSurface: onSurface,
                    accentColor: accent,
                  ),
                  _buildToggle(
                    'Pause on Punctuation',
                    settings.pauseOnPunctuation,
                    (v) => settingsCtrl
                        .update(settings.copyWith(pauseOnPunctuation: v)),
                    onSurface: onSurface,
                    accentColor: accent,
                  ),
                  _buildToggle(
                    'Reading Ruler (Scroll)',
                    settings.readingRuler,
                    (v) =>
                        settingsCtrl.update(settings.copyWith(readingRuler: v)),
                    onSurface: onSurface,
                    accentColor: accent,
                  ),
                  _buildToggle(
                    'Volume Keys Step/WPM',
                    settings.volumeKeyStepping,
                    (v) => settingsCtrl
                        .update(settings.copyWith(volumeKeyStepping: v)),
                    onSurface: onSurface,
                    accentColor: accent,
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThemeModeToggle({
    required bool themeIsDark,
    required AppSettings settings,
    required SettingsController settingsCtrl,
    required ReaderPalette palette,
  }) {
    final fgActive = palette.onAccent;
    final fgInactive = palette.text.withValues(alpha: 0.7);

    void selectMode(bool wantDark, GlobalKey sourceKey) {
      if (wantDark == themeIsDark) return;
      AppHaptics.select();
      final origin = CircularThemeRevealScope.centerOf(sourceKey);
      CircularThemeRevealScope.run(
        context,
        origin: origin,
        applyTheme: () {
          // Keep the user's chosen paper preset so each paper theme smoothly
          // flips between its dedicated Light and Dark variants.
          settingsCtrl.update(
            ref.read(settingsProvider).copyWith(
                  themeMode: wantDark ? ThemeMode.dark : ThemeMode.light,
                ),
          );
        },
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.text.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              key: _lightToggleKey,
              behavior: HitTestBehavior.opaque,
              onTap: () => selectMode(false, _lightToggleKey),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: !themeIsDark ? palette.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.wb_sunny_rounded,
                      size: 15,
                      color: !themeIsDark ? fgActive : fgInactive,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Light',
                      style: TextStyle(
                        color: !themeIsDark ? fgActive : fgInactive,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              key: _darkToggleKey,
              behavior: HitTestBehavior.opaque,
              onTap: () => selectMode(true, _darkToggleKey),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: themeIsDark ? palette.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.nightlight_round,
                      size: 15,
                      color: themeIsDark ? fgActive : fgInactive,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Dark',
                      style: TextStyle(
                        color: themeIsDark ? fgActive : fgInactive,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaperPresetRow(
    AppSettings settings,
    SettingsController ctrl,
    ReaderPalette activePalette,
    Brightness systemBrightness,
    bool themeIsDark,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: ReaderThemePreset.values.map((preset) {
          final isSelected = settings.readerThemePreset == preset.id;
          final preview = ReaderPalette.resolve(
            settings.copyWith(readerThemePreset: preset.id),
            systemBrightness,
            forceDark: themeIsDark,
          );
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                AppHaptics.select();
                ctrl.update(settings.copyWith(readerThemePreset: preset.id));
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected
                      ? activePalette.accent.withValues(alpha: 0.16)
                      : activePalette.text.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isSelected
                        ? activePalette.accent
                        : activePalette.text.withValues(alpha: 0.10),
                    width: isSelected ? 1.4 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: preview.swatchColor,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: activePalette.text.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      preset.labelFor(themeIsDark),
                      style: TextStyle(
                        color: isSelected
                            ? activePalette.accent
                            : activePalette.text.withValues(alpha: 0.8),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCollapsiblePacing(
    AppSettings settings,
    SettingsController ctrl,
    ReaderPalette palette,
  ) {
    final summary =
        '${settings.commaPauseScale.toStringAsFixed(2)}× · ${settings.sentencePauseScale.toStringAsFixed(1)}× · ${settings.paragraphPauseScale.toStringAsFixed(1)}×';

    return Container(
      decoration: BoxDecoration(
        color: palette.text.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _pacingExpanded = !_pacingExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.slidersHorizontal,
                    size: 14,
                    color: palette.accent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'PACING',
                    style: TextStyle(
                      color: palette.text.withValues(alpha: 0.85),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    summary,
                    style: TextStyle(
                      color: palette.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _pacingExpanded
                        ? LucideIcons.chevronUp
                        : LucideIcons.chevronDown,
                    size: 15,
                    color: palette.muted,
                  ),
                ],
              ),
            ),
          ),
          if (_pacingExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCompactScaleSlider(
                    label: 'Comma pause',
                    value: settings.commaPauseScale,
                    min: 1.0,
                    max: 2.5,
                    divisions: 15,
                    palette: palette,
                    onChanged: (v) =>
                        ctrl.update(settings.copyWith(commaPauseScale: v)),
                  ),
                  _buildCompactScaleSlider(
                    label: 'Sentence pause',
                    value: settings.sentencePauseScale,
                    min: 1.0,
                    max: 3.5,
                    divisions: 25,
                    palette: palette,
                    onChanged: (v) =>
                        ctrl.update(settings.copyWith(sentencePauseScale: v)),
                  ),
                  _buildCompactScaleSlider(
                    label: 'Paragraph pause',
                    value: settings.paragraphPauseScale,
                    min: 1.0,
                    max: 4.5,
                    divisions: 35,
                    palette: palette,
                    onChanged: (v) =>
                        ctrl.update(settings.copyWith(paragraphPauseScale: v)),
                  ),
                  _buildToggle(
                    'Adaptive word length',
                    settings.adaptiveWordLength,
                    (v) => ctrl
                        .update(settings.copyWith(adaptiveWordLength: v)),
                    onSurface: palette.text,
                    accentColor: palette.accent,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCompactScaleSlider({
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ReaderPalette palette,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                color: palette.text.withValues(alpha: 0.78),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              '${value.toStringAsFixed(2)}×',
              style: TextStyle(
                color: palette.accent,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            activeTrackColor: palette.accent,
            inactiveTrackColor: palette.text.withValues(alpha: 0.1),
            thumbColor: palette.accent,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _buildVoiceSelectorTile(
    BuildContext context,
    AppSettings settings,
    ReaderPalette palette,
  ) {
    final voiceLabel = settings.ttsVoiceName ?? 'System Default';
    final meta =
        'Pitch ${settings.ttsPitch.toStringAsFixed(2)}× · Speed ${settings.ttsRateMultiplier.toStringAsFixed(2)}×';

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _TtsVoiceSheet(palette: palette),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: palette.text.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.mic, size: 16, color: palette.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    voiceLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    meta,
                    style: TextStyle(
                      color: palette.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: palette.muted, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildAiActionItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required ReaderPalette palette,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 18),
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: palette.text.withValues(alpha: 0.05),
                shape: BoxShape.circle,
                border: Border.all(color: palette.text.withValues(alpha: 0.05)),
              ),
              child: Icon(icon, color: palette.accent, size: 22),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: palette.text.withValues(alpha: 0.65),
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeToggle({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    required ReaderPalette palette,
  }) {
    final fg = isSelected
        ? (palette.text.computeLuminance() > 0.5 ? Colors.black : Colors.white)
        : palette.muted;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color:
                isSelected ? palette.text : palette.text.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Icon(icon, color: fg, size: 19),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, ReaderPalette palette) {
    return Text(
      title,
      style: TextStyle(
        color: palette.muted.withValues(alpha: 0.85),
        fontSize: 10,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
      ),
    );
  }

  Widget _buildThickSlider({
    required double value,
    required double min,
    required double max,
    int? divisions,
    required ValueChanged<double> onChanged,
    required ValueChanged<int> onAdjust,
    required Color onSurface,
    required Color accent,
  }) {
    return Row(
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: Icon(
            Icons.remove_circle_outline_rounded,
            color: onSurface.withValues(alpha: 0.35),
            size: 20,
          ),
          onPressed: () => onAdjust(-25),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 10,
              activeTrackColor: onSurface,
              inactiveTrackColor: onSurface.withValues(alpha: 0.07),
              thumbColor: accent,
              overlayColor: accent.withValues(alpha: 0.14),
              thumbShape:
                  const RoundSliderThumbShape(enabledThumbRadius: 8, elevation: 4),
              trackShape: const RoundedRectSliderTrackShape(),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: Icon(
            Icons.add_circle_outline_rounded,
            color: onSurface.withValues(alpha: 0.35),
            size: 20,
          ),
          onPressed: () => onAdjust(25),
        ),
      ],
    );
  }

  Widget _buildToggle(
    String title,
    bool value,
    ValueChanged<bool> onChanged, {
    required Color onSurface,
    required Color accentColor,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      title: Text(
        title,
        style: TextStyle(
          color: onSurface.withValues(alpha: 0.85),
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: Transform.scale(
        scale: 0.8,
        child: Switch.adaptive(
          value: value,
          onChanged: onChanged,
          activeThumbColor: accentColor,
        ),
      ),
    );
  }

  Widget _buildFontSelector(
    BuildContext context,
    AppSettings settings,
    SettingsController ctrl,
    ReaderPalette palette,
  ) {
    return GestureDetector(
      onTap: () {
        showModalBottomSheet(
          context: context,
          backgroundColor: Colors.transparent,
          builder: (context) => Container(
            height: MediaQuery.of(context).size.height * 0.42,
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.text.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                    itemCount: SettingsScreen.availableFonts.length,
                    itemBuilder: (context, i) {
                      final font = SettingsScreen.availableFonts[i];
                      final isSelected = settings.fontFamily == font;
                      return ListTile(
                        onTap: () {
                          ctrl.update(settings.copyWith(fontFamily: font));
                          Navigator.pop(context);
                        },
                        title: Text(
                          font,
                          style: GoogleFonts.getFont(
                            font,
                            color: palette.text,
                            fontSize: 16,
                          ),
                        ),
                        trailing: isSelected
                            ? Icon(Icons.check_circle_rounded,
                                color: palette.accent)
                            : null,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: palette.text.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              settings.fontFamily,
              style: GoogleFonts.getFont(
                settings.fontFamily,
                color: palette.text,
                fontSize: 14,
              ),
            ),
            Icon(Icons.unfold_more_rounded, color: palette.muted, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildColorPicker(
    AppSettings settings,
    SettingsController ctrl,
    Color onSurface,
  ) {
    const colors = [
      0xFFFF3B3B,
      0xFFFF9500,
      0xFFFFCC00,
      0xFF4CD964,
      0xFF007AFF,
      0xFFAF52DE,
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: colors.map((c) {
        final isSel = settings.orpColorValue == c;
        return GestureDetector(
          onTap: () => ctrl.update(settings.copyWith(orpColorValue: c)),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: Color(c),
              shape: BoxShape.circle,
              border: Border.all(
                color: isSel ? onSurface : Colors.transparent,
                width: 2,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Future<void> _showLanguagePicker(
    BuildContext context,
    ReaderState state,
    ReaderPalette palette,
  ) async {
    final lang = await showLanguagePickerSheet(
      context,
      surfaceColor: palette.surface,
      onSurface: palette.text,
      accent: palette.accent,
    );
    if (lang != null && mounted) {
      widget.onClose?.call();
      widget.onRunTransform((p) => p.translate(state.content, lang));
    }
  }
}

class _TtsVoiceSheet extends ConsumerStatefulWidget {
  final ReaderPalette palette;

  const _TtsVoiceSheet({required this.palette});

  @override
  ConsumerState<_TtsVoiceSheet> createState() => _TtsVoiceSheetState();
}

class _TtsVoiceSheetState extends ConsumerState<_TtsVoiceSheet> {
  List<Map<String, String>>? _voices;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadVoices();
  }

  Future<void> _loadVoices() async {
    final voices = await ref.read(readerProvider.notifier).listVoices();
    if (!mounted) return;
    setState(() {
      _voices = voices;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final readerCtrl = ref.read(readerProvider.notifier);
    final p = widget.palette;

    return Container(
      height: MediaQuery.of(context).size.height * 0.68,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: p.text.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 8),
              child: Row(
                children: [
                  Text(
                    'TTS Voice & Pitch',
                    style: GoogleFonts.lexend(
                      color: p.text,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => readerCtrl.speakWords(
                      'Reading feels calm and clear at your own pace.',
                    ),
                    icon: Icon(LucideIcons.volume2, size: 16, color: p.accent),
                    label: Text(
                      'Preview',
                      style: TextStyle(
                        color: p.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Pitch',
                          style: TextStyle(
                              color: p.text.withValues(alpha: 0.8),
                              fontSize: 13)),
                      Text('${settings.ttsPitch.toStringAsFixed(2)}×',
                          style: TextStyle(
                              color: p.accent,
                              fontWeight: FontWeight.w700,
                              fontSize: 12)),
                    ],
                  ),
                  Slider(
                    value: settings.ttsPitch.clamp(0.6, 1.5),
                    min: 0.6,
                    max: 1.5,
                    divisions: 18,
                    activeColor: p.accent,
                    onChanged: (v) =>
                        ctrl.update(settings.copyWith(ttsPitch: v)),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('TTS rate multiplier',
                          style: TextStyle(
                              color: p.text.withValues(alpha: 0.8),
                              fontSize: 13)),
                      Text('${settings.ttsRateMultiplier.toStringAsFixed(2)}×',
                          style: TextStyle(
                              color: p.accent,
                              fontWeight: FontWeight.w700,
                              fontSize: 12)),
                    ],
                  ),
                  Slider(
                    value: settings.ttsRateMultiplier.clamp(0.6, 1.4),
                    min: 0.6,
                    max: 1.4,
                    divisions: 16,
                    activeColor: p.accent,
                    onChanged: (v) =>
                        ctrl.update(settings.copyWith(ttsRateMultiplier: v)),
                  ),
                ],
              ),
            ),
            Divider(color: p.text.withValues(alpha: 0.08), height: 1),
            ListTile(
              leading: Icon(LucideIcons.audioLines, color: p.accent, size: 18),
              title: Text(
                'System Default',
                style: TextStyle(
                  color: p.text,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              trailing: settings.ttsVoiceName == null
                  ? Icon(Icons.check_circle_rounded, color: p.accent)
                  : null,
              onTap: () => ctrl.update(settings.copyWith(
                ttsVoiceName: null,
                ttsVoiceLocale: null,
              )),
            ),
            Expanded(
              child: _loading
                  ? Center(
                      child: CircularProgressIndicator(color: p.accent),
                    )
                  : (_voices == null || _voices!.isEmpty)
                      ? Center(
                          child: Text(
                            'No additional device voices reported.',
                            style: TextStyle(color: p.muted, fontSize: 13),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _voices!.length,
                          itemBuilder: (context, index) {
                            final voice = _voices![index];
                            final name = voice['name'] ?? '';
                            final locale = voice['locale'] ?? '';
                            final isSelected =
                                settings.ttsVoiceName == name &&
                                    settings.ttsVoiceLocale == locale;
                            return ListTile(
                              title: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.text,
                                  fontSize: 13.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              subtitle: locale.isNotEmpty
                                  ? Text(
                                      locale,
                                      style: TextStyle(
                                          color: p.muted, fontSize: 11.5),
                                    )
                                  : null,
                              trailing: isSelected
                                  ? Icon(Icons.check_circle_rounded,
                                      color: p.accent)
                                  : null,
                              onTap: () => ctrl.update(settings.copyWith(
                                ttsVoiceName: name,
                                ttsVoiceLocale: locale,
                              )),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
