import 'package:flutter/material.dart';

/// Shows a short message in the themed SnackBar (fg fill, bg ink).
void showBToast(BuildContext context, String message, {Duration? duration}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration ?? const Duration(seconds: 4),
      ),
    );
}
