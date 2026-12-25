import 'package:flutter/material.dart';

import 'package:termiux/app/licenses.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/app/store_recovery_screen.dart';
import 'package:termiux/app/termiux_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The app shows a handful of small icons; the framework default (100 MiB,
  // 1000 images) only lets decoded bitmaps pile up.
  PaintingBinding.instance.imageCache
    ..maximumSize = 100
    ..maximumSizeBytes = 24 << 20;
  registerBundledLicenses();
  StoreRecovery? recovery;
  await Services.init(
    onKeyMissing: (_) async => recovery = await askStoreRecovery(),
  );
  runApp(TermiuxApp(restoreOnStart: recovery == StoreRecovery.restore));
}
