import 'package:flutter/material.dart';

import 'package:termiux/ui/tokens.dart';

/// Dialog that fades in over 150 ms. The scrim is a flat black 60%; nothing
/// is blurred.
Future<T?> showBDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
}) {
  // Like showDialog: keep the themes of the calling context in the route.
  final themes = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context, rootNavigator: useRootNavigator).context,
  );
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    transitionDuration: AppMotion.enter,
    pageBuilder: (dialogContext, _, _) =>
        themes.wrap(SafeArea(child: Builder(builder: builder))),
    transitionBuilder: (context, animation, _, child) {
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        return child;
      }
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: AppMotion.curve),
        child: child,
      );
    },
  );
}

/// Alert dialog with the shared title and button spacing.
class BDialog extends StatelessWidget {
  const BDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.scrollable = false,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final bool scrollable;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: title,
    content: content,
    actions: actions,
    scrollable: scrollable,
    actionsPadding: const EdgeInsets.fromLTRB(
      AppSpace.s18,
      0,
      AppSpace.s18,
      AppSpace.s12,
    ),
  );
}
