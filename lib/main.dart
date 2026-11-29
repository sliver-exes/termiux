import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/app/termiux_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Services.init();
  runApp(const TermiuxApp());
}
