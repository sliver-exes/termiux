import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'controller.dart';

/// Termux's TerminalView as a Flutter widget (Android only).
///
/// Uses Hybrid Composition: Termux's text-selection handles, the floating
/// Copy/Paste/More menu and the soft-keyboard connection are real Android
/// windows and views, and work best when the view is a real child of the
/// activity's view tree.
class TermuxTerminalView extends StatefulWidget {
  const TermuxTerminalView({super.key, required this.controller});

  final TermuxTerminalController controller;

  @override
  State<TermuxTerminalView> createState() => _TermuxTerminalViewState();
}

class _TermuxTerminalViewState extends State<TermuxTerminalView> {
  @override
  void dispose() {
    widget.controller.detachView();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return PlatformViewLink(
      viewType: TermuxTerminalController.viewType,
      surfaceFactory: (context, controller) {
        return AndroidViewSurface(
          controller: controller as AndroidViewController,
          gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          },
          hitTestBehavior: PlatformViewHitTestBehavior.opaque,
        );
      },
      onCreatePlatformView: (params) {
        return PlatformViewsService.initExpensiveAndroidView(
            id: params.id,
            viewType: TermuxTerminalController.viewType,
            layoutDirection: TextDirection.ltr,
            creationParams: {
              ...widget.controller.config.toMap(),
              if (widget.controller.sessionId != null)
                'sessionId': widget.controller.sessionId,
            },
            creationParamsCodec: const StandardMessageCodec(),
            onFocus: () => params.onFocusChanged(true),
          )
          ..addOnPlatformViewCreatedListener((id) {
            params.onPlatformViewCreated(id);
            widget.controller.attachView(id);
          })
          ..create();
      },
    );
  }
}
