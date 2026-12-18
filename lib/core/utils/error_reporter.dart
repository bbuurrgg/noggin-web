import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../config/sentry_config.dart';

/// Lightweight wrapper around Sentry for reporting caught exceptions.
///
/// Every [reportError] call sends the exception to Sentry (when a DSN is
/// configured) and also prints to the console in debug mode.  This is designed
/// to be called from existing `catch` blocks without changing their structure.
///
/// Usage:
///
/// ```dart
/// } catch (error, stackTrace) {
///   reportError(error, stackTrace, hint: 'renaming board');
///   // ... show snackbar as before
/// }
/// ```
///
/// For catch blocks that only capture `error` (no `stackTrace`), the caller
/// can pass [StackTrace.current] or omit it — the reporter will synthesize a
/// trace.

/// Reports [error] to Sentry and (in debug mode) to the console.
///
/// [stackTrace] should come from the catch clause.  When it is unavailable,
/// a synthetic stack trace is captured automatically.
///
/// [hint] is an optional short string (e.g. `'deleting task'`) that is
/// attached as extra context in the Sentry event.
void reportError(Object error, [StackTrace? stackTrace, String? hint]) {
  stackTrace ??= StackTrace.current;

  // Always print in debug mode so the developer sees it immediately.
  if (kDebugMode) {
    debugPrint('[reportError] ${hint ?? ''} $error');
    debugPrint('$stackTrace');
  }

  if (!SentryConfig.enabled) {
    return;
  }

  Sentry.captureException(
    error,
    stackTrace: stackTrace,
    hint: hint != null ? Hint.withMap({'context': hint}) : null,
  );
}

/// Reports a non-fatal message to Sentry (breadcrumb-level).
///
/// Use this for important state transitions or warnings that aren't exceptions.
void reportMessage(String message, {SentryLevel level = SentryLevel.info}) {
  if (kDebugMode) {
    debugPrint('[reportMessage] $message');
  }

  if (!SentryConfig.enabled) {
    return;
  }

  Sentry.captureMessage(message, level: level);
}
