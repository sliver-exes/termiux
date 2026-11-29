import 'package:flutter/widgets.dart';

import 'package:termiux/l10n/generated/app_localizations.dart';

extension BuildContextLocalizations on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
