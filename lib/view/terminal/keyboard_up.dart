import 'package:flutter/material.dart';

/// Tells whether the soft keyboard is up. The Scaffold above the pane strips
/// the bottom inset from MediaQuery, so this reads the raw view insets.
class KeyboardUp extends StatefulWidget {
  const KeyboardUp({super.key, required this.builder});
  final Widget Function(BuildContext context, bool up) builder;

  @override
  State<KeyboardUp> createState() => KeyboardUpState();
}

class KeyboardUpState extends State<KeyboardUp> with WidgetsBindingObserver {
  bool _up = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _up = View.of(context).viewInsets.bottom > 0;
  }

  @override
  void didChangeMetrics() {
    final up = View.of(context).viewInsets.bottom > 0;
    if (up != _up && mounted) setState(() => _up = up);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _up);
}
