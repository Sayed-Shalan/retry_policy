// ignore_for_file: avoid_print
import 'package:retry_policy/retry_policy.dart';

Future<void> main() async {
  var calls = 0;

  final policy = RetryPolicy(
    maxAttempts: 5,
    backoff: const Backoff.exponential(
      initial: Duration(milliseconds: 50),
      max: Duration(seconds: 2),
    ).withJitter(kind: JitterKind.equal),
    retryIf: (e) => e is FormatException,
    onRetry: (attempt, error, delay) =>
        print('attempt $attempt failed ($error), retrying in $delay'),
  );

  final result = await policy.run((attempt) async {
    calls++;
    if (attempt < 3) throw const FormatException('flaky');
    return 'succeeded on attempt $attempt';
  });

  print('$result after $calls calls');
}
