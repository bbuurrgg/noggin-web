import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/feature_flags.dart';
import 'core/config/sentry_config.dart';
import 'core/config/supabase_config.dart';
import 'core/utils/error_reporter.dart';
import 'features/ai_control/data/gemma_runtime.dart';
import 'src/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (FeatureFlags.offlineAiEnabled) {
    await GemmaRuntime.initialize();
  }

  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );

  if (SentryConfig.enabled) {
    await SentryFlutter.init((options) {
      options.dsn = SentryConfig.dsn;
      options.environment = SentryConfig.environment;
      // Capture a sample of performance transactions in non-debug builds.
      options.tracesSampleRate = kDebugMode ? 1.0 : 0.2;
      // Attach stack traces to all logged events.
      options.attachStacktrace = true;
      // Don't send events in debug mode to avoid noise during development.
      // Set to true if you want events in debug builds too.
      options.debug = kDebugMode;
    }, appRunner: () => _runApp());
  } else {
    // No Sentry DSN — run without Sentry but still catch async errors.
    _runApp();
  }
}

void _runApp() {
  // Catch uncaught Flutter framework errors (e.g. build/layout exceptions).
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    reportError(
      details.exception,
      details.stack,
      'FlutterError: ${details.library ?? 'unknown'}',
    );
  };

  // Catch uncaught async errors (e.g. unhandled Future rejections).
  PlatformDispatcher.instance.onError = (error, stack) {
    reportError(error, stack, 'PlatformDispatcher.onError');
    return true;
  };

  runApp(const ProviderScope(child: CraneTaskApp()));
}
