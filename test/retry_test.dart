import 'dart:async';

import 'package:retry_policy/retry_policy.dart';
import 'package:test/test.dart';

void main() {
  late List<Duration> slept;
  Future<void> fakeSleep(Duration d) async => slept.add(d);
  setUp(() => slept = []);

  RetryPolicy policy({
    int maxAttempts = 3,
    bool Function(Object)? retryIf,
    bool wrap = false,
    Duration? budget,
    void Function(int, Object, Duration)? onRetry,
  }) =>
      RetryPolicy(
        maxAttempts: maxAttempts,
        backoff: const Backoff.exponential(
            initial: Duration(milliseconds: 10), max: Duration(seconds: 1)),
        retryIf: retryIf ?? (e) => e is Exception,
        sleep: fakeSleep,
        wrapExhausted: wrap,
        maxTotalDelay: budget,
        onRetry: onRetry,
      );

  test('returns immediately on success without sleeping', () async {
    expect(await policy().run((a) => 'ok'), 'ok');
    expect(slept, isEmpty);
  });

  test('retries until success and passes the attempt number', () async {
    final seen = <int>[];
    final v = await policy().run((a) {
      seen.add(a);
      if (a < 3) throw Exception('fail $a');
      return a * 10;
    });
    expect(v, 30);
    expect(seen, [1, 2, 3]);
    expect(slept, [
      const Duration(milliseconds: 10),
      const Duration(milliseconds: 20),
    ]);
  });

  test('accepts async operations', () async {
    var n = 0;
    final v = await policy().run((a) async {
      n++;
      if (n < 2) throw Exception('x');
      return 'done';
    });
    expect(v, 'done');
  });

  test('rethrows the last error when attempts run out', () async {
    var calls = 0;
    await expectLater(
      policy(maxAttempts: 3).run((a) {
        calls++;
        throw Exception('e$a');
      }),
      throwsA(predicate((e) => e.toString().contains('e3'))),
    );
    expect(calls, 3);
    expect(slept.length, 2);
  });

  test('maxAttempts 1 never retries', () async {
    var calls = 0;
    await expectLater(
      policy(maxAttempts: 1).run((a) {
        calls++;
        throw Exception('x');
      }),
      throwsException,
    );
    expect(calls, 1);
    expect(slept, isEmpty);
  });

  test('does not retry when retryIf says no', () async {
    var calls = 0;
    await expectLater(
      policy(retryIf: (e) => e is TimeoutException).run((a) {
        calls++;
        throw const FormatException('bad');
      }),
      throwsFormatException,
    );
    expect(calls, 1);
  });

  test('by default Errors are not retried', () async {
    var calls = 0;
    await expectLater(
      RetryPolicy(sleep: fakeSleep).run((a) {
        calls++;
        throw StateError('bug');
      }),
      throwsStateError,
    );
    expect(calls, 1);
  });

  test('wrapExhausted throws RetryExhaustedException', () async {
    await expectLater(
      policy(wrap: true).run((a) => throw Exception('boom')),
      throwsA(isA<RetryExhaustedException>()
          .having((e) => e.attempts, 'attempts', 3)
          .having(
              (e) => e.lastError.toString(), 'lastError', contains('boom'))),
    );
  });

  test('exception toString mentions attempts', () {
    final e = RetryExhaustedException(2, 'x', StackTrace.empty);
    expect(e.toString(), contains('2 attempts'));
  });

  test('onRetry is called before each wait', () async {
    final log = <String>[];
    await policy(onRetry: (a, e, d) => log.add('$a:${d.inMilliseconds}'))
        .run((a) {
      if (a < 3) throw Exception('x');
      return 1;
    });
    expect(log, ['1:10', '2:20']);
  });

  test('maxTotalDelay stops retrying early', () async {
    var calls = 0;
    await expectLater(
      policy(maxAttempts: 10, budget: const Duration(milliseconds: 35))
          .run((a) {
        calls++;
        throw Exception('x');
      }),
      throwsException,
    );
    // waits would be 10, 20, 40: 10+20=30 fits, +40 does not.
    expect(calls, 3);
    expect(slept.length, 2);
  });

  test('maxTotalDelay with wrapExhausted', () async {
    await expectLater(
      policy(maxAttempts: 10, budget: Duration.zero, wrap: true)
          .run((a) => throw Exception('x')),
      throwsA(isA<RetryExhaustedException>()),
    );
  });

  test('an error thrown by retryIf propagates', () async {
    await expectLater(
      policy(retryIf: (e) => throw StateError('predicate'))
          .run((a) => throw Exception('x')),
      throwsStateError,
    );
  });

  test('works with the real clock for tiny delays', () async {
    var n = 0;
    final v = await RetryPolicy(
      backoff: const Backoff.constant(Duration(milliseconds: 1)),
    ).run((a) {
      if (++n < 2) throw Exception('x');
      return n;
    });
    expect(v, 2);
  });
}
