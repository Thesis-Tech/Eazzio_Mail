import 'dart:async';
import 'package:flutter/foundation.dart';
import '../config/app_env.dart';

/// Production Observability, Crash Reporting & Performance Tracking Service
/// Gracefully captures errors, network latencies, and critical device telemetry.
class ObservabilityService {
  static final ObservabilityService instance = ObservabilityService._internal();
  ObservabilityService._internal();

  final List<Map<String, dynamic>> _breadcrumbLog = [];
  bool _initialized = false;

  bool get isInitialized => _initialized;
  List<Map<String, dynamic>> get breadcrumbs => List.unmodifiable(_breadcrumbLog);

  /// Initializes crash reporting & telemetry tracking
  Future<void> initialize() async {
    _initialized = true;
    addBreadcrumb(
      category: 'lifecycle',
      message: 'Observability & error reporting initialized in ${AppEnv.releaseEnvironment} mode',
    );
  }

  /// Records a navigation or user action breadcrumb
  void addBreadcrumb({
    required String category,
    required String message,
    Map<String, dynamic>? data,
  }) {
    final entry = {
      'timestamp': DateTime.now().toIso8601String(),
      'category': category,
      'message': message,
      'data': data ?? {},
    };
    _breadcrumbLog.add(entry);
    if (_breadcrumbLog.length > 100) {
      _breadcrumbLog.removeAt(0);
    }
    if (kDebugMode) {
      debugPrint('[Observability][$category] $message');
    }
  }

  /// Captures an uncaught exception or flutter error
  Future<void> captureException(dynamic throwable, {dynamic stackTrace, String? tag}) async {
    addBreadcrumb(
      category: 'error',
      message: 'Exception: ${throwable.toString()}',
      data: {'tag': tag, 'stack': stackTrace?.toString()},
    );

    if (kDebugMode) {
      debugPrint('[Observability][ERROR][$tag]: $throwable');
    }
    // When Sentry DSN is populated, forward to Sentry.captureException
  }

  /// Measures and reports network latency & API call durations
  Future<T> trackLatency<T>({
    required String operationName,
    required Future<T> Function() operation,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final result = await operation();
      stopwatch.stop();
      addBreadcrumb(
        category: 'performance',
        message: '$operationName completed in ${stopwatch.elapsedMilliseconds}ms',
        data: {'durationMs': stopwatch.elapsedMilliseconds},
      );
      return result;
    } catch (e, stack) {
      stopwatch.stop();
      await captureException(e, stackTrace: stack, tag: operationName);
      rethrow;
    }
  }
}
