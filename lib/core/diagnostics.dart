import 'dart:ffi' show Abi;
import 'dart:io' show Platform;

import 'package:termiux/app/licenses.dart';

/// Text for bug reports. Only build facts: no hostnames, accounts or keys.
String buildDiagnostics({
  String appVersion = kAppVersion,
  String? os,
  String? abi,
  String? dart,
}) {
  final lines = [
    '$kAppName $appVersion',
    'OS: ${os ?? '${Platform.operatingSystem} ${Platform.operatingSystemVersion}'}',
    'ABI: ${abi ?? Abi.current()}',
    'Dart: ${dart ?? Platform.version.split(' ').first}',
  ];
  return lines.join('\n');
}
