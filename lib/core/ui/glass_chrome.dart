import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_tokens.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

/// A real backdrop blur with a translucent tint. Used only on app bars,
/// sheets and dialogs; with "Reduce transparency" it is a solid surface.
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
  Widget build(BuildContext context) {
    final glass = context.glass;
    final decorated = DecoratedBox(
      decoration: BoxDecoration(
        color: glass.chromeFill,
        borderRadius: borderRadius,
        border: border,
      ),
      child: child,
    );
    // The tint is opaque today, so a blur behind it would be invisible and
    // only cost a saveLayer per frame: blur only a translucent fill.
    if (glass.reduceTransparency || glass.chromeFill.a >= 1) {
      return borderRadius == BorderRadius.zero
          ? decorated
          : ClipRRect(borderRadius: borderRadius, child: decorated);
    }
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: glass.blurSigma,
          sigmaY: glass.blurSigma,
        ),
        child: decorated,
      ),
    );
  }
}

/// Bottom sheet with a blurred, translucent surface and rounded top.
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
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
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

/// Dialog over a frosted, blurred scrim.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showTxDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (dialogContext) {
      final glass = dialogContext.glass;
      final dialog = builder(dialogContext);
      if (glass.reduceTransparency) {
        return dialog;
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          dialog,
        ],
      );
    },
  );
}
