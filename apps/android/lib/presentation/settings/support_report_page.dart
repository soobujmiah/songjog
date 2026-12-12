import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_services.dart';
import '../../domain/services/export_payload.dart';
import '../../domain/services/support_summary.dart';
import '../../l10n/app_text.dart';

const _buildRevision = String.fromEnvironment('SONGJOG_COMMIT', defaultValue: 'unknown');

/// A user-reviewed summary. Nothing is sent unless the user explicitly shares it.
class SupportReportPage extends StatefulWidget {
  const SupportReportPage({super.key, required this.services, required this.locale});

  final AppServices services;
  final AppLocale locale;

  @override
  State<SupportReportPage> createState() => _SupportReportPageState();
}

class _SupportReportPageState extends State<SupportReportPage> {
  late final DateTime _createdAt = DateTime.now().toUtc();
  late final String _content = SupportSummary.create(
    report: widget.services.diagnosticsReportSource.build(),
    locale: widget.locale,
    buildRevision: _buildRevision,
    generatedAt: _createdAt,
  );
  bool _busy = false;

  String t(String key) => AppText.get(widget.locale, key);

  void _message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: _content));
      _message(t('support_copied'));
    } catch (_) {
      _message(t('support_action_failed'));
    }
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final stamp = _createdAt.toIso8601String().replaceAll(RegExp(r'[^0-9]'), '');
      final payload = ExportPayload(
        filename: 'songjog_support_$stamp.json',
        mimeType: 'application/json',
        content: _content,
      );
      final adapter = await widget.services.exportFileAdapter();
      final path = await adapter.save(payload);
      final dispatched = await widget.services.shareService.shareFile(
        path: path,
        mimeType: payload.mimeType,
        title: payload.filename,
      );
      if (!dispatched) _message(t('support_not_shared'));
    } catch (_) {
      _message(t('support_action_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('support_report_title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(t('support_report_privacy')),
            const SizedBox(height: 16),
            SelectableText(_content),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _copy,
                  icon: const Icon(Icons.copy),
                  label: Text(t('support_copy')),
                ),
                FilledButton.icon(
                  onPressed: _busy ? null : _share,
                  icon: const Icon(Icons.share),
                  label: Text(t('support_share')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
