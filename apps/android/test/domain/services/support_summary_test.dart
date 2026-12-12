import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/services/diagnostic_event.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/support_summary.dart';
import 'package:songjog/l10n/app_text.dart';

void main() {
  test('summary includes useful build data but omits untrusted event text', () {
    final report = DiagnosticReport(
      appVersion: '1.2.3',
      buildNumber: '4',
      platform: 'android',
      deviceModel: 'Test phone',
      osVersion: '16',
      runtimeMode: 'debug',
      locale: 'bn',
      events: [
        DiagnosticEvent(
          timestamp: DateTime.utc(2026),
          level: 'error',
          category: 'database',
          message: 'private message',
          id: 'private-id',
          operation: 'private-operation',
          error: 'private-error token=secret',
          stackTrace: 'private-stack',
          details: const {'customer': 'private-customer'},
        ),
        DiagnosticEvent(
          timestamp: DateTime.utc(2026),
          level: 'private-level',
          category: 'private-category',
          message: 'private-message',
        ),
      ],
    );
    final json = SupportSummary.create(
      report: report,
      locale: AppLocale.english,
      buildRevision: 'ABCDEF1234567890',
      generatedAt: DateTime.utc(2026, 12, 11),
    );
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    expect(decoded['app_version'], '1.2.3');
    expect(decoded['build_revision'], 'abcdef1234567890');
    expect(decoded['selected_language'], 'english');
    expect(decoded['retained_event_count'], 2);
    expect(decoded['event_counts_by_level'], {'error': 1, 'other': 1});
    expect(decoded['event_counts_by_category'], {'database': 1, 'other': 1});
    expect(json, isNot(contains('private')));
    expect(json, isNot(contains('secret')));
  });

  test('invalid build revision is replaced rather than copied', () {
    const report = DiagnosticReport(
      appVersion: '1', buildNumber: '2', platform: 'android', deviceModel: 'device', events: [],
    );
    final json = SupportSummary.create(
      report: report,
      locale: AppLocale.bangla,
      buildRevision: 'private-identifier',
      generatedAt: DateTime.utc(2026),
    );
    expect(jsonDecode(json)['build_revision'], 'unknown');
    expect(json, isNot(contains('private-identifier')));
  });
}
