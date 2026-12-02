import 'dart:math';

/// Decides how long to wait before a retry.
///
/// [delayFor] receives the 1-based number of the retry about to happen: 1 for
/// the wait before the first retry. Implementations must be pure for a given
/// input, apart from any [Random] they are given.
abstract class Backoff {
  /// Creates a backoff.
  const Backoff();

  /// A constant [delay] between every attempt.
  const factory Backoff.constant(Duration delay) = ConstantBackoff;

  /// Exponential growth: `initial * multiplier^(retry - 1)`, capped at [max].
  const factory Backoff.exponential({
    Duration initial,
    double multiplier,
    Duration max,
  }) = ExponentialBackoff;

  /// The wait before retry number [retry] (1-based).
  Duration delayFor(int retry);

  /// Wraps this backoff with jitter.
  ///
  /// With [JitterKind.full] the delay is uniform in `[0, d]`. With
  /// [JitterKind.equal] it is `d/2` plus uniform in `[0, d/2]`. Pass a seeded
  /// [random] for reproducible tests.
  Backoff withJitter({JitterKind kind = JitterKind.full, Random? random}) =>
      JitteredBackoff(this, kind: kind, random: random);
}

/// Waits the same time before every retry.
class ConstantBackoff extends Backoff {
  /// Creates a constant backoff.
  const ConstantBackoff(this.delay);

  /// The fixed wait.
  final Duration delay;

  @override
  Duration delayFor(int retry) => delay;
}

/// Exponentially growing waits with an upper bound.
class ExponentialBackoff extends Backoff {
  /// Creates an exponential backoff.
  ///
  /// [multiplier] must be at least 1.
  const ExponentialBackoff({
    this.initial = const Duration(milliseconds: 200),
    this.multiplier = 2.0,
    this.max = const Duration(seconds: 30),
  });

  /// The wait before the first retry.
  final Duration initial;

  /// Growth factor per retry.
  final double multiplier;

  /// The longest wait ever returned.
  final Duration max;

  @override
  Duration delayFor(int retry) {
    if (retry < 1) throw RangeError.value(retry, 'retry', 'must be at least 1');
    if (multiplier < 1) {
      throw StateError('multiplier must be at least 1, was $multiplier');
    }
    final micros = initial.inMicroseconds * pow(multiplier, retry - 1);
    if (micros.isNaN || micros >= max.inMicroseconds) return max;
    return Duration(microseconds: micros.round());
  }
}

/// How [JitteredBackoff] spreads delays.
enum JitterKind {
  /// Uniform in `[0, d]`.
  full,

  /// `d/2` plus uniform in `[0, d/2]`.
  equal,
}

/// Adds randomness to another [Backoff] so many clients do not retry in step.
class JitteredBackoff extends Backoff {
  /// Creates a jittered view of [inner].
  JitteredBackoff(this.inner, {this.kind = JitterKind.full, Random? random})
      : _random = random ?? Random();

  /// The backoff being randomised.
  final Backoff inner;

  /// The jitter strategy.
  final JitterKind kind;

  final Random _random;

  @override
  Duration delayFor(int retry) {
    final base = inner.delayFor(retry).inMicroseconds;
    switch (kind) {
      case JitterKind.full:
        return Duration(microseconds: (base * _random.nextDouble()).round());
      case JitterKind.equal:
        final half = base ~/ 2;
        return Duration(
            microseconds:
                half + ((base - half) * _random.nextDouble()).round());
    }
  }
}
