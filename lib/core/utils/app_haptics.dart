import 'package:flutter/services.dart';

/// Centralized semantic haptic feedback helper for iReader.
class AppHaptics {
  AppHaptics._();

  /// Light tactile tap for cards, buttons, play/pause, and FAB actions.
  static Future<void> tap() => HapticFeedback.lightImpact();

  /// Crisp selection tick for tabs, sort options, filters, and scrubbing.
  static Future<void> select() => HapticFeedback.selectionClick();

  /// Medium confirmation pulse for bookmarks, deletions, or completions.
  static Future<void> confirm() => HapticFeedback.mediumImpact();
}
