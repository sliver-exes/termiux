import 'package:flutter/material.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';

/// Path crumbs: the last two folders, "..." for what is above them.
class SftpBreadcrumb extends StatelessWidget {
  const SftpBreadcrumb({super.key, required this.path, required this.onGo});
  final String path;
  final void Function(String) onGo;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final text = Theme.of(context).textTheme.bodyMedium!;
    final parts = path.split('/').where((s) => s.isNotEmpty).toList();
    final targets = <String>[];
    var acc = '';
    for (final part in parts) {
      acc = '$acc/$part';
      targets.add(acc);
    }
    final crumbs = <(String, String, Key)>[];
    if (parts.length > 2) {
      crumbs.add((
        '...',
        targets[parts.length - 3],
        const Key('crumb_ellipsis'),
      ));
    } else {
      crumbs.add(('/', '/', const Key('crumb_root')));
    }
    for (
      var i = parts.length > 2 ? parts.length - 2 : 0;
      i < parts.length;
      i++
    ) {
      crumbs.add((parts[i], targets[i], Key('crumb_${targets[i]}')));
    }
    if (parts.isEmpty) {
      // Only the root: nothing else to show.
    }
    final children = <Widget>[];
    for (var i = 0; i < crumbs.length; i++) {
      final (label, target, key) = crumbs[i];
      final current = i == crumbs.length - 1;
      if (i > 0) {
        children.add(
          SizedBox(
            width: 4,
            child: OverflowBox(
              maxWidth: 20,
              child: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: b.fg3Text,
              ),
            ),
          ),
        );
      }
      children.add(
        InkWell(
          key: key,
          splashFactory: NoSplash.splashFactory,
          highlightColor: b.surf2,
          onTap: () => onGo(target),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: AppSize.hit,
              minHeight: MediaQuery.textScalerOf(context).scale(AppSize.hit),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Center(
                child: Text(
                  label,
                  style: text.copyWith(
                    fontFamily: AppFont.mono,
                    fontSize: 12.5,
                    fontWeight: current ? FontWeight.w600 : FontWeight.w500,
                    color: current ? b.fg : b.fg2,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Row(children: children),
        ),
      ),
    );
  }
}
