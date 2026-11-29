import 'dart:math';

import 'package:termiux/ssh/ssh_connector.dart';

/// Why a terminal session ended, as far as auto-reconnect cares.
enum DisconnectReason {
  /// Transport, EOF or network error on an established session: retry.
  transport,

  /// The user closed the tab or chose Disconnect: never retry.
  userClosed,

  /// The remote shell ended with an exit status (`exit`, logout): no retry.
  remoteExit,

  /// The shell stream ended with no status but the connection stayed up.
  remoteEnded,

  /// The server refused the stored credentials: no retry.
  authFailed,

  /// Host key rejected or changed (never auto-trusted): no retry.
  hostKey,

  /// Needs the user (passphrase, keyboard-interactive prompt, no stored
  /// secret, unknown host): no retry.
  needsInteraction,
}

/// Only a transport-level loss is retried silently.
bool reasonAllowsReconnect(DisconnectReason r) =>
    r == DisconnectReason.transport;

/// A reconnect attempt that needs the user (see [DisconnectReason.needsInteraction]).
class ReconnectNeedsUser extends SshException {
  const ReconnectNeedsUser(super.message);
}

/// Classifies an error thrown while reconnecting. Anything that is not clearly
/// an auth, host-key or interaction problem is treated as a transport error
/// (timeouts, refused connections, DNS) and retried.
DisconnectReason classifyConnectError(Object e) {
  if (e is SshAuthFailed) return DisconnectReason.authFailed;
  if (e is SshHostKeyRejected) return DisconnectReason.hostKey;
  if (e is SshKeyPassphraseException || e is ReconnectNeedsUser) {
    return DisconnectReason.needsInteraction;
  }
  return DisconnectReason.transport;
}

/// Exponential backoff with jitter, bounded by attempts and total time. Pure:
/// the caller passes the random source and the elapsed time.
class BackoffPolicy {
  const BackoffPolicy({
    this.base = const Duration(seconds: 1),
    this.cap = const Duration(seconds: 30),
    this.maxAttempts = 10,
    this.maxElapsed = const Duration(minutes: 5),
    this.jitter = 0.2,
  });

  final Duration base;
  final Duration cap;
  final int maxAttempts;
  final Duration maxElapsed;

  /// Fraction of the delay added or removed at random (0.2 = plus/minus 20%).
  final double jitter;

  /// Delay without jitter before attempt [attempt] (1-based): base * 2^(n-1),
  /// capped.
  Duration nominalDelay(int attempt) {
    final n = max(1, attempt) - 1;
    final ms = base.inMilliseconds * (1 << min(n, 20));
    return Duration(milliseconds: min(ms, cap.inMilliseconds));
  }

  /// Delay before attempt [attempt], jittered and never above [cap].
  Duration delay(int attempt, Random random) {
    final nominal = nominalDelay(attempt).inMilliseconds;
    final factor = 1 + (random.nextDouble() * 2 - 1) * jitter;
    return Duration(
      milliseconds: min((nominal * factor).round(), cap.inMilliseconds),
    );
  }

  /// True when no further attempt should be made after [attemptsMade]
  /// attempts, [elapsed] after the drop.
  bool exhausted(int attemptsMade, Duration elapsed) =>
      attemptsMade >= maxAttempts || elapsed >= maxElapsed;
}
