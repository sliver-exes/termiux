import 'dart:isolate';

/// Runs the top-level (or static) function [work] on [arg] in a background
/// isolate when [size] (bytes, rows, ...) is at least [threshold], otherwise
/// inline: small payloads cost less than the isolate hop, and tests with fake
/// time stay on the plain path. [work] must not capture `this`; pass
/// everything it needs through [arg].
Future<R> offload<A, R>(
  R Function(A arg) work,
  A arg, {
  required int size,
  int threshold = 32 * 1024,
}) => size < threshold ? Future<R>.sync(() => work(arg)) : Isolate.run(() => work(arg));
