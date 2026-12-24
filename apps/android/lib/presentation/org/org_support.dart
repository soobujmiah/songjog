import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/models/org_records.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../documents/receipt_documents.dart';
import '../common/document_kit.dart';
import '../lms/lesson_media.dart';
import '../../application/google/google_calendar.dart';

/// Labels for the money methods, in the workspace's language.
Map<String, String> methodOptions(AppLocale locale) => {
      for (final m in CollectionMethod.values) m.name: AppText.get(locale, 'collection_method_${m.name}'),
    };

String methodLabel(String method, AppLocale locale) =>
    AppText.get(locale, 'collection_method_${CollectionMethod.values.any((m) => m.name == method) ? method : 'cash'}');

/// Members as choices, with "none" first.
Future<Map<String, String>> memberOptions(AppServices services, AppLocale locale, {bool allowNone = true}) async {
  final people = await services.institution.getPeople();
  return {
    if (allowNone) '': AppText.get(locale, 'org_none'),
    for (final p in people) p.id: p.identifier == null ? p.name : '${p.name} (${p.identifier})',
  };
}

/// Open projects as choices, with "none" first.
Future<Map<String, String>> projectOptions(AppServices services, AppLocale locale) async {
  final projects = await services.org.all(kind: OrgKind.project);
  return {
    '': AppText.get(locale, 'org_none'),
    for (final p in projects) p.id: p.text('name'),
  };
}

/// Saves [record], logging an add or an edit with readable [fields].
Future<void> saveOrgRecord(
  AppServices services,
  OrgRecord record, {
  required String label,
  OrgRecord? before,
  required Map<String, String> Function(OrgRecord) fields,
}) async {
  await services.org.save(record);
  if (before == null) {
    await services.changes.added('org_${record.kind.name}', record.id, label: label, fields: fields(record));
  } else {
    await services.changes.edited('org_${record.kind.name}', record.id,
        label: label, before: fields(before), after: fields(record));
  }
}

/// The printable receipt for a donation or an event fee.
Future<void> openOrgReceipt(
  BuildContext context, {
  required AppServices services,
  required AppLocale locale,
  required OrgRecord record,
  required String purpose,
  List<(String, String)> details = const [],
}) {
  String t(String key) => AppText.get(locale, key);
  final title = t(record.kind == OrgKind.donation ? 'donation_receipt' : 'event_receipt');
  return Navigator.of(context).push<void>(MaterialPageRoute<void>(
    builder: (_) => PrintableScreen(
      services: services,
      locale: locale,
      title: title,
      filename: 'receipt_${safeFilename(shortReceiptNumber(record.id))}',
      pageSize: (_) => halfA4,
      build: (doc) => GeneralReceiptPage(
        doc: doc,
        id: record.id,
        at: record.at,
        title: title,
        receivedFrom: record.text('name'),
        purpose: purpose,
        method: methodLabel(record.text('method'), locale),
        amountMinor: record.incomeMinor,
        details: details,
      ),
    ),
  ));
}

/// A summary strip of two or three figures above a list.
class OrgTotals extends StatelessWidget {
  const OrgTotals(this.tiles, {super.key});

  final List<(IconData, String, String)> tiles;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(Space.md),
        child: ResponsiveGrid(children: [
          for (final (icon, label, value) in tiles) StatTile(icon: icon, label: label, value: value),
        ]),
      );
}

/// A one-line explanation under the app bar when a list is empty.
class OrgEmpty extends StatelessWidget {
  const OrgEmpty({super.key, required this.icon, required this.title, required this.hint});

  final IconData icon;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: EmptyState(icon: icon, title: title, message: hint),
      );
}

/// Opens Google Calendar's new-event page for a day-long item.
Future<void> openInGoogleCalendar(BuildContext context, AppLocale locale,
    {required String title, required DateTime on, String? details, String? place}) async {
  final messenger = ScaffoldMessenger.of(context);
  final opened = await LessonMedia.openLink(googleCalendarLink(title: title, start: on, allDay: true, details: details, location: place));
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(AppText.get(locale, 'page_link_failed'))));
}
