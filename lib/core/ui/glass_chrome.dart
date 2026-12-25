import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_tokens.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';

/// A flat surface: solid fill, optional border and radius. Kept under its
/// old name for the screens that still use it; there is no blur.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.border,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.glass.chromeFill,
      borderRadius: borderRadius,
      border: border,
    ),
    child: child,
  );
}

/// Bottom sheet on a flat surface with rounded top.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool showDragHandle = false,
  bool useRootNavigator = false,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  return showTxSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    backgroundColor: Colors.transparent,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    builder: (sheetContext) {
      final glass = sheetContext.glass;
      return GlassSurface(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        border: Border(top: BorderSide(color: glass.cardBorder)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDragHandle)
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      sheetContext,
                    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Flexible(child: builder(sheetContext)),
          ],
        ),
      );
    },
  );
}

/// Dialog with a fade-in and a flat scrim (see [showBDialog]).
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showBDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: builder,
);
