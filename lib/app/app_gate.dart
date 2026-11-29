import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/view/home/home_screen.dart';
import 'package:termiux/view/home/welcome_screen.dart';
import 'package:termiux/view/settings/settings_screen.dart';

const onboardedPrefKey = 'termiux.onboarded';

/// Shows the welcome screen until the person picks "Continue without sync"
/// (or "Set up sync") once, then the shell.
class AppGate extends StatefulWidget {
  const AppGate({super.key});

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  bool? _onboarded;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var done = false;
    try {
      done =
          (await SharedPreferences.getInstance()).getBool(onboardedPrefKey) ??
          false;
    } on Object {
      // Preferences unavailable: show the shell rather than block the app.
      done = true;
    }
    if (mounted) {
      setState(() => _onboarded = done);
    }
  }

  Future<void> _finish({required bool openSync}) async {
    setState(() => _onboarded = true);
    try {
      await (await SharedPreferences.getInstance()).setBool(
        onboardedPrefKey,
        true,
      );
    } on Object {
      // Shown again next start; harmless.
    }
    if (openSync && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final onboarded = _onboarded;
    if (onboarded == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    return onboarded
        ? const HomeScreen()
        : WelcomeScreen(
            onDone: ({required openSync}) => _finish(openSync: openSync),
          );
  }
}
