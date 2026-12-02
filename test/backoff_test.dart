import 'dart:math';

import 'package:retry_policy/retry_policy.dart';
import 'package:test/test.dart';

void main() {
  const ms = Duration(milliseconds: 1);

  group('constant', () {
    test('returns the same delay every time', () {
      const b = Backoff.constant(Duration(seconds: 2));
      expect(b.delayFor(1), const Duration(seconds: 2));
      expect(b.delayFor(50), const Duration(seconds: 2));
    });
  });

  group('exponential', () {
    const b = Backoff.exponential(
      initial: Duration(milliseconds: 100),
      multiplier: 2,
      max: Duration(seconds: 1),
    );

    test('doubles then caps', () {
      expect(b.delayFor(1), ms * 100);
      expect(b.delayFor(2), ms * 200);
      expect(b.delayFor(3), ms * 400);
      expect(b.delayFor(4), ms * 800);
      expect(b.delayFor(5), const Duration(seconds: 1));
      expect(b.delayFor(500), const Duration(seconds: 1));
    });

    test('fractional multiplier', () {
      const f = ExponentialBackoff(
          initial: Duration(milliseconds: 100), multiplier: 1.5);
      expect(f.delayFor(2), ms * 150);
      expect(f.delayFor(3), ms * 225);
    });

    test('multiplier 1 is constant', () {
      const f = ExponentialBackoff(
          initial: Duration(milliseconds: 50), multiplier: 1);
      expect(f.delayFor(10), ms * 50);
    });

    test('huge retry numbers cap instead of overflowing', () {
      expect(b.delayFor(100000), const Duration(seconds: 1));
    });

    test('rejects invalid input', () {
      expect(() => b.delayFor(0), throwsRangeError);
      expect(() => const ExponentialBackoff(multiplier: 0.5).delayFor(1),
          throwsStateError);
    });
  });

  group('jitter', () {
    const base = Backoff.constant(Duration(milliseconds: 1000));

    test('full jitter stays within [0, d]', () {
      final j = base.withJitter(random: Random(1));
      for (var i = 1; i <= 500; i++) {
        final d = j.delayFor(i);
        expect(d, greaterThanOrEqualTo(Duration.zero));
        expect(d, lessThanOrEqualTo(ms * 1000));
      }
    });

    test('equal jitter stays within [d/2, d]', () {
      final j = base.withJitter(kind: JitterKind.equal, random: Random(2));
      for (var i = 1; i <= 500; i++) {
        final d = j.delayFor(i);
        expect(d, greaterThanOrEqualTo(ms * 500));
        expect(d, lessThanOrEqualTo(ms * 1000));
      }
    });

    test('actually varies and is reproducible with a seed', () {
      final a = base.withJitter(random: Random(7));
      final b = base.withJitter(random: Random(7));
      final seqA = [for (var i = 1; i <= 20; i++) a.delayFor(i)];
      final seqB = [for (var i = 1; i <= 20; i++) b.delayFor(i)];
      expect(seqA, seqB);
      expect(seqA.toSet().length, greaterThan(10));
    });

    test('zero base gives zero', () {
      final j = const Backoff.constant(Duration.zero).withJitter();
      expect(j.delayFor(1), Duration.zero);
    });

    test('works with delays longer than 32-bit microseconds', () {
      final j = const Backoff.constant(Duration(hours: 3))
          .withJitter(random: Random(3));
      expect(j.delayFor(1), lessThanOrEqualTo(const Duration(hours: 3)));
    });
  });
}
