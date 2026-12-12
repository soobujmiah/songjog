import 'dart:convert';

import '../../l10n/app_text.dart';
import 'diagnostic_report.dart';

/// Deliberately limited, user-reviewed support information. It never includes
/// event messages, exception strings, stack traces, details or business rows.
class SupportSummary {
  static const _categories = {
    'database', 'export', 'sync', 'lifecycle', 'render', 'network',
    'onboarding', 'other',
  };
  static const _levels = {'debug', 'info', 'warning', 'error'};

  static String create({
    required DiagnosticReport report,
    required AppLocale locale,
    required String buildRevision,
    required DateTime generatedAt,
  }) {
    final categories = <String, int>{};
    final levels = <String, int>{};
    for (final event in report.events) {
      final category = _categories.contains(event.category) ? event.category! : 'other';
      final level = _levels.contains(event.level) ? event.level : 'other';
      categories[category] = (categories[category] ?? 0) + 1;
      levels[level] = (levels[level] ?? 0) + 1;
    }
    final revision = RegExp(r'^[0-9a-fA-F]{7,40}$').hasMatch(buildRevision)
        ? buildRevision.toLowerCase()
        : 'unknown';
    return const JsonEncoder.withIndent('  ').convert({
      'schema_version': 1,
      'generated_at_utc': generatedAt.toUtc().toIso8601String(),
      'app_version': report.appVersion,
      'build_number': report.buildNumber,
      'build_revision': revision,
      'platform': report.platform,
      'device_model': report.deviceModel,
      'os_version': report.osVersion,
      'runtime_mode': report.runtimeMode,
      'selected_language': locale.name,
      'retained_event_count': report.events.length,
      'event_counts_by_level': levels,
      'event_counts_by_category': categories,
    });
  }
}
