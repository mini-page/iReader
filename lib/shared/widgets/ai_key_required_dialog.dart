import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:red_reader/features/settings/presentation/widgets/ai_provider_section.dart';
import 'package:red_reader/shared/widgets/app_ui_helpers.dart';

/// Prompts the user to add their own AI API key when an AI action is tapped
/// without a configured provider. Opens the setup sheet directly in-place so
/// the user never loses their reading spot.
Future<bool> showAiKeyRequiredDialog(
  BuildContext context, {
  Color accent = const Color(0xFFFF3B3B),
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final onSurface = isDark ? Colors.white : Colors.black;
  final onAccent =
      accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
  final sheetColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;

  final openSetup = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: sheetColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.keyRound, color: accent, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Add an AI key',
              style: GoogleFonts.lexend(
                color: onSurface,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        'AI features use your own API key so your reading stays private and free of subscriptions. Free tiers are available from Gemini, Groq, and OpenRouter — keys stay encrypted on this device only.',
        style: TextStyle(
          color: onSurface.withValues(alpha: 0.72),
          fontSize: 13.5,
          height: 1.45,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(
            'Later',
            style: TextStyle(color: onSurface.withValues(alpha: 0.6)),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: onAccent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text(
            'Set up AI key',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );

  if (openSetup != true || !context.mounted) return false;

  final saved = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.86,
        ),
        decoration: BoxDecoration(
          color: sheetColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppSheetHandle(onSurface: onSurface),
                const SizedBox(height: 16),
                AiProviderConfigSection(
                  compact: true,
                  onSaved: () => Navigator.pop(sheetCtx, true),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  return saved == true;
}
