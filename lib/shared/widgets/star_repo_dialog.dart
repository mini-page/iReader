import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_info.dart';
import '../../core/utils/app_haptics.dart';
import 'ireader_logo_icon.dart';

/// Opens the iReader GitHub repository externally.
Future<bool> openProjectRepo() async {
  final uri = Uri.parse(AppInfo.repoUrl);
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// One-time centered popup inviting users to star the project on GitHub.
Future<void> showStarRepoDialog(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final onSurface = isDark ? Colors.white : Colors.black;
  final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;

  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (ctx) => Dialog(
      backgroundColor: cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: onSurface.withValues(alpha: 0.06),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: IReaderLogoIcon(size: 38, color: onSurface),
                ),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFB300),
                      shape: BoxShape.circle,
                      border: Border.all(color: cardColor, width: 2.5),
                    ),
                    child: const Icon(
                      Icons.star_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Star ${AppInfo.appName} v${AppInfo.version}',
              textAlign: TextAlign.center,
              style: GoogleFonts.lexend(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Enjoying the new floating dock, Smart RSVP & EPUB reader? A quick star on GitHub helps support the project!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: onSurface.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFF3B3B),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                icon: const Icon(LucideIcons.star, size: 18),
                label: const Text(
                  'Star on GitHub',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
                onPressed: () async {
                  AppHaptics.confirm();
                  Navigator.pop(ctx);
                  await openProjectRepo();
                },
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () {
                AppHaptics.tap();
                Navigator.pop(ctx);
              },
              child: Text(
                'Maybe Later',
                style: TextStyle(
                  color: onSurface.withValues(alpha: 0.5),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
