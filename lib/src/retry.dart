import 'dart:async';

import 'backoff.dart';

/// Thrown by [RetryPolicy.run] when [RetryPolicy.maxAttempts] is used up.
///
/// It is only thrown when [RetryPolicy.wrapExhausted] is true. Otherwise the
/// last error is rethrown unchanged.
class RetryExhaustedException implements Exception {
  /// Creates the exception.
  const RetryExhaustedException(this.attempts, this.lastError, this.lastStack);

  /// How many attempts were made.
  final int attempts;

  /// The error from the final attempt.
  final Object lastError;

  /// The stack trace of [lastError].
  final StackTrace lastStack;

  @override
  String toString() =>
      'RetryExhaustedException: gave up after $attempts attempts: $lastError';
}

/// Runs an async operation again when it fails.
///
/// The policy is immutable and reusable. [sleep] is injectable, so tests can
/// run without real waiting.
class RetryPolicy {
  /// Creates a policy.
  ///
  /// [maxAttempts] counts the first try, so 3 means one try and two retries.
  /// [retryIf] decides whether an error is worth retrying; by default every
  /// [Exception] is retried and [Error]s are not. [onRetry] is called before
  /// each wait. [sleep] defaults to [Future.delayed].
  const RetryPolicy({
    this.maxAttempts = 3,
    this.backoff = const ExponentialBackoff(),
    this.retryIf = _defaultRetryIf,
    this.onRetry,
    this.sleep = _defaultSleep,
    this.wrapExhausted = false,
    this.maxTotalDelay,
  }) : assert(maxAttempts >= 1, 'maxAttempts must be at least 1');

  /// Total number of tries, including the first.
  final int maxAttempts;

  /// How long to wait between tries.
  final Backoff backoff;

  /// Returns true if [error] should be retried.
  final bool Function(Object error) retryIf;

  /// Called before each wait with the failing [attempt] number (1-based), the
  /// [error] and the [delay] about to be slept.
  final void Function(int attempt, Object error, Duration delay)? onRetry;

  /// Waits for a [Duration]. Replace it in tests.
  final Future<void> Function(Duration delay) sleep;

  /// When true, running out of attempts throws [RetryExhaustedException].
  final bool wrapExhausted;

  /// Stops retrying once the waits added up would exceed this budget.
  /// The last error is then thrown. Null means no budget.
  final Duration? maxTotalDelay;

  /// Runs [operation], retrying according to this policy.
  ///
  /// [operation] receives the 1-based attempt number. Returns its first
  /// successful value. If a non-retryable error is thrown, it is rethrown
  /// straight away with its original stack trace.
  Future<T> run<T>(FutureOr<T> Function(int attempt) operation) async {
    var waited = Duration.zero;
    for (var attempt = 1;; attempt++) {
      try {
        return await operation(attempt);
      } catch (error, stack) {
        if (!retryIf(error)) rethrow;
        if (attempt >= maxAttempts) {
          if (wrapExhausted) {
            throw RetryExhaustedException(attempt, error, stack);
          }
          rethrow;
        }
        final delay = backoff.delayFor(attempt);
        final budget = maxTotalDelay;
        if (budget != null && waited + delay > budget) {
          if (wrapExhausted) {
            throw RetryExhaustedException(attempt, error, stack);
          }
          rethrow;
        }
        onRetry?.call(attempt, error, delay);
        await sleep(delay);
        waited += delay;
      }
    }
  }
}

bool _defaultRetryIf(Object error) => error is Exception;

Future<void> _defaultSleep(Duration delay) => Future<void>.delayed(delay);
