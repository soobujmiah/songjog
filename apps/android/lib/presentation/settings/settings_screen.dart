import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/theme_preference.dart';
import '../../data/local/sqlite_store.dart';
import '../../domain/services/export_payload.dart';
import '../../domain/services/export_type.dart';
import '../../l10n/app_text.dart';
import 'backup_restore_flow.dart';
import 'document_style_screen.dart';
import 'support_report_page.dart';

/// Settings & tools surface. Hosts the mandatory user-facing export entry
/// points (user data and diagnostics) plus debug-only diagnostics controls
/// and language toggle.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.services,
    this.locale = AppLocale.bangla,
    this.onLocaleChanged,
  });

  final AppServices services;
  final AppLocale locale;
  final ValueChanged<AppLocale>? onLocaleChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  late AppLocale _locale = widget.locale;

  String t(String key) => AppText.get(_locale, key);

  String localeName(AppLocale locale) => t(locale == AppLocale.bangla ? 'language_bangla' : 'language_english');

  Future<void> _runExport(ExportType type) async {
    setState(() => _busy = true);
    final operation = 'export_${type.name}';
    try {
      final payload = await widget.services.exportService.export(
        ExportRequest(type: type),
      );
      final adapter = await widget.services.exportFileAdapter();
      final path = await adapter.save(payload);
      widget.services.diagnostics.record(
        level: 'info',
        category: 'export',
        operation: operation,
        message: 'export saved',
        details: {
          'file': payload.filename,
          'mime_type': payload.mimeType,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('export_saved')),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: t('share'),
            onPressed: () => _share(path, payload),
          ),
        ),
      );
    } catch (error, stack) {
      widget.services.diagnostics.record(
        level: 'error',
        category: 'export',
        operation: operation,
        message: 'export failed',
        error: error.toString(),
        stackTrace: stack.toString(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('export_failed')),
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(String path, ExportPayload payload) async {
    final completed = await widget.services.shareService.shareFile(
      path: path,
      mimeType: payload.mimeType,
      title: payload.filename,
    );
    widget.services.diagnostics.record(
      level: completed ? 'info' : 'warning',
      category: 'export',
      operation: 'share_export',
      message: completed ? 'share dispatched' : 'share not completed',
      details: {'file': payload.filename},
    );
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    widget.services.setThemeMode(mode);
    try {
      await ThemePreference.save(mode);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('theme_save_failed'))),
        );
      }
    }
  }

  void _recordTestEvent() {
    widget.services.diagnostics.record(
      level: 'warning',
      category: 'other',
      operation: 'test_event',
      message: 'controlled test diagnostic event (requested from settings)',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t('test_event_recorded'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy;
    return Scaffold(
      appBar: AppBar(title: Text(t('settings_title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            t('language'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Card(
            child: RadioGroup<AppLocale>(
              groupValue: _locale,
              onChanged: (value) {
                if (value != null) {
                  setState(() => _locale = value);
                  widget.onLocaleChanged?.call(value);
                }
              },
              child: Column(
                children: [
                  RadioListTile<AppLocale>(
                    title: Text(t('language_bangla')),
                    value: AppLocale.bangla,
                  ),
                  const Divider(height: 1),
                  RadioListTile<AppLocale>(
                    title: Text(t('language_english')),
                    value: AppLocale.english,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(t('settings_documents'), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              key: const Key('open_document_style'),
              leading: const Icon(Icons.design_services_outlined),
              title: Text(t('document_style')),
              subtitle: Text(t('document_style_short')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => DocumentStyleScreen(services: widget.services, locale: _locale)),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            t('export_section'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: Text(t('export_my_data')),
                  subtitle: Text(t('export_my_data_hint')),
                  trailing: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: busy ? null : () => _runExport(ExportType.userData),
                ),
                if (widget.services.store is SqliteStore) ...[
                  const Divider(height: 1),
                  ListTile(
                    key: const Key('restore_backup'),
                    leading: const Icon(Icons.settings_backup_restore),
                    title: Text(t('restore_backup')),
                    subtitle: Text(t('restore_backup_hint')),
                    onTap: busy ? null : () => runBackupRestore(context, widget.services, _locale),
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.monitor_heart),
                  title: Text(t('export_diagnostics')),
                  subtitle: Text(t('export_diagnostics_hint')),
                  trailing: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: busy ? null : () => _runExport(ExportType.diagnostic),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.support_agent_outlined),
                  title: Text(t('support_report_title')),
                  subtitle: Text(t('support_report_hint')),
                  onTap: busy ? null : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SupportReportPage(services: widget.services, locale: _locale),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(t('appearance'), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: widget.services.themeChanges,
            builder: (context, mode, _) => Card(
              child: RadioGroup<ThemeMode>(
                groupValue: mode,
                onChanged: (value) { if (value != null) _setThemeMode(value); },
                child: Column(
                  children: [
                    RadioListTile<ThemeMode>(value: ThemeMode.system, title: Text(t('theme_system'))),
                    RadioListTile<ThemeMode>(value: ThemeMode.light, title: Text(t('theme_light'))),
                    RadioListTile<ThemeMode>(value: ThemeMode.dark, title: Text(t('theme_dark'))),
                  ],
                ),
              ),
            ),
          ),
          if (kDebugMode) ...[
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: Text(t('record_test_event')),
                onTap: _recordTestEvent,
              ),
            ),
          ],
          const SizedBox(height: 24),
          Center(
            child: Text(
              '${t('version')} ${widget.services.appVersionLabel}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
