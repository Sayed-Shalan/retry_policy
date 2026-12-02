# retry_policy

[![CI](https://github.com/Sayed-Shalan/retry_policy/actions/workflows/ci.yml/badge.svg)](https://github.com/Sayed-Shalan/retry_policy/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Retry async operations with exponential backoff, jitter and clear stopping
rules. Pure Dart, no dependencies, and the waiting is injectable so tests run
instantly.

## Install

```sh
dart pub add retry_policy
```

## Usage

```dart
import 'package:retry_policy/retry_policy.dart';

final policy = RetryPolicy(
  maxAttempts: 5,
  backoff: const Backoff.exponential(
    initial: Duration(milliseconds: 200),
    max: Duration(seconds: 10),
  ).withJitter(kind: JitterKind.equal),
  retryIf: (e) => e is TimeoutException || e is SocketException,
  onRetry: (attempt, error, delay) => log('attempt $attempt failed, waiting $delay'),
);

final user = await policy.run((attempt) => api.fetchUser(id));
```

In tests, inject a fake sleep so nothing really waits:

```dart
final policy = RetryPolicy(sleep: (d) async => waits.add(d));
```

A runnable version is in [`example/main.dart`](example/main.dart).

## Behaviour

- `maxAttempts` counts the first try. `3` means one try and two retries.
- By default every `Exception` is retried and every `Error` (a bug) is not.
- When attempts run out, the last error is rethrown with its stack trace.
  Set `wrapExhausted: true` to get a `RetryExhaustedException` instead.
- `maxTotalDelay` stops retrying once the waits would exceed a budget.
- Jitter is `full` (uniform in `[0, d]`) or `equal` (`d/2` plus uniform in
  `[0, d/2]`). Pass a seeded `Random` for reproducible tests.

## Limitations

- It retries what throws. It does not inspect return values; throw inside the
  operation if a result such as an HTTP 503 should be retried.
- `maxTotalDelay` budgets time spent sleeping, not time spent running the
  operation. There is no per-attempt timeout; use `Future.timeout` inside the
  operation.
- No circuit breaker, rate limiting or shared state between runs.
- Delays are not clamped to what the platform's timers support.

## License

MIT. See [LICENSE](LICENSE).
