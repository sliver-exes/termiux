/// How long the app may stay in the background before it locks again.
enum AppLockTimeout {
  immediately(Duration.zero),
  oneMinute(Duration(minutes: 1)),
  fiveMinutes(Duration(minutes: 5));

  const AppLockTimeout(this.duration);

  final Duration duration;

  static AppLockTimeout fromName(String? name) =>
      AppLockTimeout.values.firstWhere(
        (v) => v.name == name,
        orElse: () => AppLockTimeout.immediately,
      );
}

/// Pure decision: should the app lock when it comes back to the foreground?
///
/// [backgroundedAt] is null when the app was not backgrounded since the last
/// unlock (nothing to decide). A clock that went backwards locks, to be safe.
bool shouldLockOnResume({
  required bool enabled,
  required DateTime? backgroundedAt,
  required DateTime now,
  required AppLockTimeout timeout,
}) {
  if (!enabled || backgroundedAt == null) {
    return false;
  }
  final away = now.difference(backgroundedAt);
  if (away.isNegative) {
    return true;
  }
  return away >= timeout.duration;
}
