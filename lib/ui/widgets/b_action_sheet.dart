import 'package:flutter/material.dart';

import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/widgets/b_sheet.dart';

/// One row of an action sheet (the "create" menu of the vault pages).
class BSheetItem {
  const BSheetItem(
    this.icon,
    this.label,
    this.onTap, {
    this.key,
    this.dividerBefore = false,
  });

  /// Draws a hairline and a larger gap above this row (separates the create
  /// actions from the import action).
  final bool dividerBefore;

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Key? key;
}

/// Bottom sheet with icon rows. Tapping a row closes the sheet, then runs it.
Future<void> showBActionSheet(
  BuildContext context,
  List<BSheetItem> items, {
  String? title,
}) {
  return showBSheet<void>(
    context: context,
    builder: (sheetContext) {
      final b = sheetContext.b;
      final text = Theme.of(sheetContext).textTheme;
      return BSheet(
        title: title,
        children: [
          for (final item in items) ...[
            if (item.dividerBefore)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Divider(height: 1, thickness: 1, color: b.line),
              ),
            InkWell(
              key: item.key,
              onTap: () {
                Navigator.pop(sheetContext);
                item.onTap();
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Icon(item.icon, size: 18, color: b.fg2),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item.label,
                          style: text.labelLarge?.copyWith(
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      );
    },
  );
}
