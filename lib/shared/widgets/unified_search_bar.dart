import 'package:flutter/material.dart';
import 'package:red_reader/core/utils/app_haptics.dart';

class UnifiedSortOption<T> {
  final T value;
  final String label;

  const UnifiedSortOption({required this.value, required this.label});
}

/// Shared rounded search bar with optional integrated Sort control (right side
/// inside the same block, separated by a hairline divider) and optional external
/// trailing action button (used by Open Documents for "Pick single file").
class UnifiedSearchBar extends StatelessWidget {
  final String hintText;
  final TextEditingController? controller;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;
  final void Function(Offset globalPosition)? onSortTapDown;
  final String sortTooltip;
  final Widget? trailingAction;

  const UnifiedSearchBar({
    super.key,
    required this.hintText,
    this.controller,
    required this.query,
    required this.onChanged,
    this.onClear,
    this.onSortTapDown,
    this.sortTooltip = 'Sort',
    this.trailingAction,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;

    final searchBlock = Container(
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: TextStyle(color: onSurface, fontSize: 14),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(
                  color: onSurface.withValues(alpha: 0.35),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: onSurface.withValues(alpha: 0.4),
                  size: 20,
                ),
                suffixIcon: query.isNotEmpty
                    ? IconButton(
                        icon: Icon(
                          Icons.clear_rounded,
                          size: 18,
                          color: onSurface.withValues(alpha: 0.5),
                        ),
                        onPressed: () {
                          controller?.clear();
                          if (onClear != null) {
                            onClear!();
                          } else {
                            onChanged('');
                          }
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          if (onSortTapDown != null) ...[
            Container(
              width: 1,
              height: 22,
              color: onSurface.withValues(alpha: 0.09),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                AppHaptics.select();
                onSortTapDown!(details.globalPosition);
              },
              child: Tooltip(
                message: sortTooltip,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 12,
                  ),
                  child: Icon(
                    Icons.sort_rounded,
                    color: onSurface.withValues(alpha: 0.72),
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (trailingAction == null) return searchBlock;

    return Row(
      children: [
        Expanded(child: searchBlock),
        const SizedBox(width: 10),
        trailingAction!,
      ],
    );
  }
}

/// Shows a smooth rounded sort popup anchored under the sort icon tap position.
Future<void> showUnifiedSortPopup<T>(
  BuildContext context, {
  required Offset anchorGlobalPosition,
  required List<UnifiedSortOption<T>> options,
  required T selected,
  required bool ascending,
  required Color accent,
  required ValueChanged<T> onSelected,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final onSurface = isDark ? Colors.white : Colors.black;
  final screenWidth = MediaQuery.sizeOf(context).width;
  final left = (anchorGlobalPosition.dx - 185).clamp(16.0, screenWidth - 224.0);

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Sort',
    barrierColor: Colors.black.withValues(alpha: isDark ? 0.22 : 0.08),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => const SizedBox.shrink(),
    transitionBuilder: (dialogCtx, anim1, _, _) {
      final curved = CurvedAnimation(parent: anim1, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim1,
        child: Stack(
          children: [
            Positioned(
              left: left,
              top: anchorGlobalPosition.dy + 12,
              child: ScaleTransition(
                scale: curved,
                alignment: Alignment.topRight,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    width: 208,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2C2C2E) : Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: onSurface.withValues(alpha: 0.08),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black
                              .withValues(alpha: isDark ? 0.45 : 0.18),
                          blurRadius: 32,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: options.map((opt) {
                        final isSel = opt.value == selected;
                        return ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 18),
                          title: Text(
                            opt.label,
                            style: TextStyle(
                              color: isSel ? accent : onSurface,
                              fontWeight:
                                  isSel ? FontWeight.bold : FontWeight.w500,
                              fontSize: 13.5,
                            ),
                          ),
                          trailing: isSel
                              ? Icon(
                                  ascending
                                      ? Icons.arrow_upward_rounded
                                      : Icons.arrow_downward_rounded,
                                  color: accent,
                                  size: 16,
                                )
                              : null,
                          onTap: () {
                            AppHaptics.select();
                            onSelected(opt.value);
                            Navigator.pop(dialogCtx);
                          },
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
