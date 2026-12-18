/// Sentry configuration resolved from compile-time `--dart-define` values.
///
/// Pass your Sentry DSN at build time:
///
/// ```sh
/// flutter run --dart-define=SENTRY_DSN=https://examplePublicKey@o0.ingest.sentry.io/0
/// ```
///
/// When [dsn] is empty, Sentry initialization is skipped and errors are only
/// logged to the console.
class SentryConfig {
  static const dsn = String.fromEnvironment('SENTRY_DSN');

  /// Optional environment label (e.g. `production`, `staging`).
  static const environment = String.fromEnvironment(
    'SENTRY_ENVIRONMENT',
    defaultValue: 'development',
  );

  /// Whether a valid DSN was provided at compile time.
  static bool get enabled => dsn.isNotEmpty;
}
