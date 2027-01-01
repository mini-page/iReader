import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_info.dart';
import '../../../core/services/app_config_service.dart';
import '../../../core/services/smart_backup_service.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/widgets/star_repo_dialog.dart';
import '../../home/data/sessions_provider.dart';
import 'settings_controller.dart';
import 'widgets/ai_provider_section.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  static const List<String> availableFonts = [
    'Inter',
    'Atkinson Hyperlegible',
    'Atkinson Hyperlegible Next',
    'Lexend',
    'Literata',
    'Roboto',
    'Montserrat',
    'Open Sans',
    'Poppins',
    'Lato',
    'Source Sans 3',
    'Merriweather',
    'EB Garamond',
    'Playfair Display',
    'JetBrains Mono',
    'Space Grotesk',
    'Work Sans',
  ];

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final sectionTitleColor = onSurface.withValues(alpha: 0.3);
    final bottomPadding = MediaQuery.of(context).padding.bottom +
        (settings.showNavLabels ? 124 : 110);

    return Scaffold(
      backgroundColor: isDark
          ? (settings.showOledBlack ? Colors.black : const Color(0xFF121212))
          : const Color(0xFFF6F6F6),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Settings',
          style: GoogleFonts.lexend(
              color: onSurface, fontWeight: FontWeight.bold, fontSize: 20),
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 24, 20, bottomPadding),
        children: [
          _buildSectionHeader('FILES & SCANNER', sectionTitleColor),
          _buildSettingsCard([
            _buildScannerToggle(settings, controller, isDark),
          ], isDark),
          const SizedBox(height: 32),
          _buildSectionHeader('AI INTELLIGENCE', sectionTitleColor),
          _buildSettingsCard([
            const AiProviderConfigSection(),
          ], isDark),
          const SizedBox(height: 32),
          _buildSectionHeader('APPEARANCE', sectionTitleColor),
          _buildSettingsCard([
            _buildSwitchTile(
              title: 'Dark mode',
              subtitle: 'OLED true black',
              value: isDark,
              onChanged: (v) => controller.update(settings.copyWith(
                  themeMode: v ? ThemeMode.dark : ThemeMode.light)),
              isDark: isDark,
            ),
            _buildDivider(isDark),
            _buildSwitchTile(
              title: 'Hide status bar',
              subtitle: 'Immersive mode',
              value: settings.hideStatusBar,
              onChanged: (v) =>
                  controller.update(settings.copyWith(hideStatusBar: v)),
              isDark: isDark,
            ),
            _buildDivider(isDark),
            _buildSwitchTile(
              title: 'Bionic reading',
              subtitle: 'Bold leading letters across viewer & player',
              value: settings.bionicReading,
              onChanged: (v) {
                AppHaptics.select();
                controller.update(settings.copyWith(bionicReading: v));
              },
              isDark: isDark,
            ),
            _buildDivider(isDark),
            _buildSwitchTile(
              title: 'Show navigation labels',
              subtitle: 'Bottom bar text',
              value: settings.showNavLabels,
              onChanged: (v) =>
                  controller.update(settings.copyWith(showNavLabels: v)),
              isDark: isDark,
            ),
          ], isDark),
          const SizedBox(height: 32),
          _buildSectionHeader('DATA', sectionTitleColor),
          _buildSettingsCard([
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              title: Text(
                'Smart local backup',
                style: TextStyle(
                  color: onSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: FutureBuilder<BackupInfo>(
                future: ref.read(smartBackupServiceProvider).getBackupInfo(),
                builder: (context, snapshot) {
                  final info = snapshot.data;
                  if (info == null || !info.exists) {
                    return Text(
                      'Auto-saves sessions & bookmarks locally',
                      style: TextStyle(color: onSurface.withValues(alpha: 0.4)),
                    );
                  }
                  return Text(
                    '${info.sessionsCount} sessions • ${info.bookmarksCount} bookmarks (${info.formattedSize})',
                    style: TextStyle(color: onSurface.withValues(alpha: 0.4)),
                  );
                },
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Backup now',
                    icon: const Icon(LucideIcons.save, size: 19),
                    color: const Color(0xFFFF3B3B),
                    onPressed: () async {
                      AppHaptics.confirm();
                      final info = await ref
                          .read(smartBackupServiceProvider)
                          .createBackup();
                      if (!context.mounted) return;
                      setState(() {});
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            info.exists
                                ? 'Backup saved (${info.sessionsCount} sessions, ${info.formattedSize}).'
                                : 'Backup failed.',
                          ),
                        ),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Restore backup',
                    icon: const Icon(LucideIcons.rotateCcw, size: 19),
                    color: onSurface.withValues(alpha: 0.7),
                    onPressed: () async {
                      AppHaptics.confirm();
                      final restored = await ref
                          .read(smartBackupServiceProvider)
                          .restoreLatest();
                      if (!context.mounted) return;
                      if (restored != null) {
                        ref.read(sessionsProvider.notifier).refresh();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Restored ${restored.sessions} sessions & ${restored.bookmarks} bookmarks.',
                            ),
                          ),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('No local backup found yet.'),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
            _buildDivider(isDark),
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              title: Text(
                'Replay feature tour',
                style: TextStyle(
                  color: onSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                'Interactive guide to gestures, Define, Bionic & EPUBs',
                style: TextStyle(color: onSurface.withValues(alpha: 0.4)),
              ),
              trailing: const Icon(
                LucideIcons.compass,
                color: Color(0xFFFF3B3B),
                size: 20,
              ),
              onTap: () {
                AppHaptics.select();
                context.push('/tour');
              },
            ),
            _buildDivider(isDark),
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              title: const Text('Clear library',
                  style: TextStyle(
                      color: Color(0xFFFF3B3B), fontWeight: FontWeight.bold)),
              subtitle: FutureBuilder<int>(
                future: ref
                    .read(sessionRepositoryProvider)
                    .all()
                    .then((value) => value.length),
                builder: (context, snapshot) {
                  return Text('${snapshot.data ?? 0} sessions stored',
                      style:
                          TextStyle(color: onSurface.withValues(alpha: 0.4)));
                },
              ),
              trailing: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: const Color(0xFFFF3B3B).withValues(alpha: 0.1),
                    shape: BoxShape.circle),
                child: const Icon(Icons.delete_sweep_rounded,
                    color: Color(0xFFFF3B3B), size: 20),
              ),
              onTap: () => _showClearDialog(context, ref),
            ),
            _buildDivider(isDark),
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              title: const Text('Reset Everything',
                  style: TextStyle(
                      color: Color(0xFFFF3B3B), fontWeight: FontWeight.bold)),
              subtitle: Text('Restore app to initial state',
                  style: TextStyle(color: onSurface.withValues(alpha: 0.4))),
              trailing: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: const Color(0xFFFF3B3B).withValues(alpha: 0.1),
                    shape: BoxShape.circle),
                child: const Icon(Icons.refresh_rounded,
                    color: Color(0xFFFF3B3B), size: 20),
              ),
              onTap: () => _showResetDialog(context, ref),
            ),
          ], isDark),
          const SizedBox(height: 32),
          _buildSectionHeader('ABOUT', sectionTitleColor),
          _buildSettingsCard([
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              title: Text(
                'Star on GitHub',
                style: TextStyle(
                  color: onSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                AppInfo.repoUrl.replaceFirst('https://', ''),
                style: TextStyle(color: onSurface.withValues(alpha: 0.45)),
              ),
              trailing: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFB300).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.star,
                  color: Color(0xFFFFB300),
                  size: 18,
                ),
              ),
              onTap: () async {
                AppHaptics.confirm();
                await openProjectRepo();
              },
            ),
          ], isDark),
          const SizedBox(height: 16),
          _buildAboutCard(onSurface, isDark),
          const SizedBox(height: 48),
          Center(
            child: Text(
              '${AppInfo.appName} • v${AppInfo.version} • Built for focus',
              style: TextStyle(
                  color: onSurface.withValues(alpha: 0.2),
                  fontSize: 13,
                  fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 12),
      child: Text(
        title,
        style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2),
      ),
    );
  }

  Widget _buildSettingsCard(List<Widget> children, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: isDark
            ? []
            : [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 15,
                    offset: const Offset(0, 8))
              ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildDivider(bool isDark) {
    return Divider(
        height: 1,
        thickness: 1,
        color: isDark
            ? Colors.white.withValues(alpha: 0.03)
            : Colors.black.withValues(alpha: 0.02));
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required bool value,
    required Function(bool) onChanged,
    required bool isDark,
  }) {
    final onSurface = isDark ? Colors.white : Colors.black;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      title: Text(title,
          style: TextStyle(
              color: onSurface, fontSize: 17, fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle,
          style:
              TextStyle(color: onSurface.withValues(alpha: 0.4), fontSize: 13)),
      trailing: Transform.scale(
        scale: 0.9,
        child: Switch.adaptive(
          value: value,
          onChanged: onChanged,
          activeTrackColor: const Color(0xFFFF3B3B),
        ),
      ),
    );
  }

  Widget _buildScannerToggle(
    AppSettings settings,
    SettingsController controller,
    bool isDark,
  ) {
    final buildConfig =
        ref.watch(appBuildConfigProvider).value ?? AppBuildConfig.fallback;
    return _buildSwitchTile(
      title: 'In-app document browser',
      subtitle: buildConfig.allowFullScan
          ? (settings.useInAppDocumentBrowser
              ? 'On: scans device folders inside Open Documents'
              : 'Off: opens system file picker directly (no storage permission)')
          : (settings.useInAppDocumentBrowser
              ? 'On: browse your linked folders (Play Store safe SAF)'
              : 'Off: opens system file picker directly (zero permissions)'),
      value: settings.useInAppDocumentBrowser,
      onChanged: (v) {
        AppHaptics.select();
        controller.update(settings.copyWith(useInAppDocumentBrowser: v));
      },
      isDark: isDark,
    );
  }

  Widget _buildAboutCard(Color onSurface, bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1C1C1E), Color(0xFF2B1214)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: isDark
            ? []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 15,
                  offset: const Offset(0, 8),
                )
              ],
      ),
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF3B3B).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  color: Color(0xFFFF3B3B),
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Dedicated to Shalu',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'By Raghavan S',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'I built iReader because my loved one, Shalu, would often get lost in long texts and lose her place while reading. This side project was my way of helping her focus.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              height: 1.6,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Open-source, local-first, and built for calm, focused reading.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
              height: 1.5,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  void _showResetDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1C1C1E)
            : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Reset Everything?'),
        content: const Text(
            'This will clear your entire library and reset all settings to their initial state. This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF3B3B),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12))),
            onPressed: () async {
              await ref.read(sessionRepositoryProvider).clearAll();
              await ref.read(settingsProvider.notifier).resetAll();
              if (context.mounted) {
                Navigator.pop(context);
                context.go('/onboarding');
              }
            },
            child: const Text('Reset All'),
          ),
        ],
      ),
    );
  }

  void _showClearDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1C1C1E)
            : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Clear Library?'),
        content: const Text(
            'This will delete all saved sessions. This action cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF3B3B),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12))),
            onPressed: () async {
              await ref.read(sessionRepositoryProvider).clearAll();
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }
}
