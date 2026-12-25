import 'package:flutter/material.dart';

/// Bottom sheet in the B style (12 dp top radius, scrim only, no blur). The
/// look comes from the theme's `bottomSheetTheme`.
Future<T?> showBSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useRootNavigator = true,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  Color? backgroundColor,
}) => showModalBottomSheet<T>(
  context: context,
  builder: builder,
  isScrollControlled: isScrollControlled,
  useRootNavigator: useRootNavigator,
  useSafeArea: useSafeArea,
  isDismissible: isDismissible,
  enableDrag: enableDrag,
  showDragHandle: showDragHandle,
  backgroundColor: backgroundColor,
);

/// Content wrapper of a sheet: safe-area padding and an optional title.
class BSheet extends StatelessWidget {
  const BSheet({
    super.key,
    required this.children,
    this.title,
    this.scrollable = true,
  });

  final String? title;
  final List<Widget> children;

  /// Wrap [children] in a scroll view under the title. Pass false when a child
  /// is itself Flexible/Expanded (it brings its own scrolling).
  final bool scrollable;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: Text(title!, style: Theme.of(context).textTheme.titleMedium),
          ),
        if (scrollable)
          // Rows scroll under the fixed title when the sheet is height-capped
          // (large text scale, landscape).
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          )
        else
          ...children,
      ],
    ),
  );
}
