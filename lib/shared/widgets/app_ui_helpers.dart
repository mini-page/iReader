import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shared modal drag handle pill used across bottom sheets and anchored popups.
class AppSheetHandle extends StatelessWidget {
  final Color onSurface;

  const AppSheetHandle({super.key, required this.onSurface});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: onSurface.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Centralized themed floating snackbar helper for consistent UX across screens.
class AppToast {
  static void show(
    BuildContext context,
    String message, {
    bool isError = false,
    bool isSuccess = false,
    Color? accent,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isError
        ? (accent ?? const Color(0xFFFF3B3B))
        : isSuccess
            ? const Color(0xFF34C759)
            : (isDark ? const Color(0xFF2C2C2E) : Colors.white);
    final fg = (isError || isSuccess)
        ? (bg.computeLuminance() > 0.55 ? Colors.black : Colors.white)
        : (isDark ? Colors.white : Colors.black);

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          backgroundColor: bg,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          margin: const EdgeInsets.all(18),
        ),
      );
  }
}

const List<String> kSupportedTranslationLanguages = [
  'English',
  'Hindi',
  'Spanish',
  'French',
  'German',
  'Japanese',
  'Chinese',
  'Arabic',
  'Portuguese',
  'Russian',
];

/// Unified translation target language picker sheet shared across Reader,
/// Paste Screen, and Document Viewer.
Future<String?> showLanguagePickerSheet(
  BuildContext context, {
  required Color surfaceColor,
  required Color onSurface,
  required Color accent,
  String title = 'Translate To',
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(ctx).height * 0.58,
      ),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            AppSheetHandle(onSurface: onSurface),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  style: GoogleFonts.lexend(
                    color: onSurface,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: kSupportedTranslationLanguages.length,
                itemBuilder: (_, i) {
                  final lang = kSupportedTranslationLanguages[i];
                  return ListTile(
                    title: Text(lang, style: TextStyle(color: onSurface)),
                    trailing: Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 13,
                      color: onSurface.withValues(alpha: 0.3),
                    ),
                    onTap: () => Navigator.pop(ctx, lang),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}
