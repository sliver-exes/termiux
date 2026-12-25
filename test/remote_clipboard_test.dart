import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/terminal/termux_glue.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('servers may copy to the clipboard by default, and it can be turned off', () async {
    final repo = AppSettingsRepository.instance;
    expect(await repo.getRemoteClipboard(), isTrue);
    await repo.setRemoteClipboard(false);
    expect(await repo.getRemoteClipboard(), isFalse);
    await repo.setRemoteClipboard(true);
    expect(await repo.getRemoteClipboard(), isTrue);
  });

  test('every remote copy is announced with the host name', () {
    expect(remoteCopyNotice('alpha'), 'Copied from alpha');
  });
}
