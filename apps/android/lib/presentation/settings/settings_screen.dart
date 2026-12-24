import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/theme_preference.dart';
import '../../data/local/sqlite_store.dart';
import '../../domain/services/export_payload.dart';
import '../../domain/services/export_type.dart';
import '../../l10n/app_text.dart';
import '../../application/auth/auth_service.dart';
import '../../application/security/app_lock.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../auth/account_screen.dart';
import '../common/change_history_screen.dart';
import '../../app/workspace_directory.dart';
import '../own_page/own_page_screen.dart';
import '../staff/staff_access_screen.dart';
import 'organization_settings.dart';
import 'backup_restore_flow.dart';
import 'document_style_screen.dart';
import 'fee_heads_screen.dart';
import 'grading_scale_screen.dart';
import 'support_report_page.dart';
import 'theme_designer_screen.dart';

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
  BusinessProfile? _profile;
  WorkspaceProfile? _workspace;

  @override
  void initState() {
    super.initState();
    _loadWorkspace();
  }

  Future<void> _loadWorkspace() async {
    try {
      final profile = await widget.services.repository.getProfile();
      final modules = await widget.services.settings.customModules();
      if (!mounted || profile == null) return;
      setState(() {
        _profile = profile;
        _workspace = WorkspaceProfileRegistry.forProfile(profile, customModules: modules);
      });
    } catch (_) {
      // Settings still work without the organization part.
    }
  }

  Future<void> _toggleLock(bool on) async {
    final lock = widget.services.appLock;
    final messenger = ScaffoldMessenger.of(context);
    final result = on ? await lock.turnOn(t('app_lock_reason')) : await lock.turnOff(t('app_lock_reason'));
    final message = switch (result) {
      LockChange.done => t(on ? 'app_lock_on' : 'app_lock_off'),
      LockChange.noScreenLock => t('app_lock_no_screen_lock'),
      LockChange.notConfirmed => t('app_unlock_failed'),
    };
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('sign_out_confirm_title')),
        content: Text(t('sign_out_confirm_message')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('sign_out'))),
        ],
      ),
    );
    if (confirmed == true) await widget.services.auth.signOut();
  }

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  Widget _heading(String key) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(t(key), style: Theme.of(context).textTheme.titleSmall),
      );

  Widget _accountSection() {
    final auth = widget.services.auth;
    final lock = widget.services.appLock;
    return Card(
      child: Column(
        children: [
          ValueListenableBuilder<StoredSession?>(
            valueListenable: auth.session,
            builder: (context, session, _) => Column(
              children: [
                ListTile(
                  key: const Key('settings_online_account'),
                  leading: const Icon(Icons.account_circle_outlined),
                  title: Text(t('online_account')),
                  subtitle: Text(session == null ? t('online_account_offline') : '${t('signed_in_as')}: ${session.label}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(AccountScreen(services: widget.services, locale: _locale)),
                ),
                if (session != null) ...[
                  const Divider(height: 1),
                  ListTile(
                    key: const Key('settings_sign_out'),
                    leading: const Icon(Icons.logout),
                    title: Text(t('sign_out')),
                    onTap: _signOut,
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('settings_switch_workspace'),
            leading: const Icon(Icons.swap_horiz),
            title: Text(t('workspace_switch')),
            subtitle: Text(t('workspace_switch_hint')),
            onTap: _leaveWorkspace,
          ),
          const Divider(height: 1),
          ValueListenableBuilder<bool>(
            valueListenable: lock.enabled,
            builder: (context, enabled, _) => Column(
              children: [
                SwitchListTile(
                  key: const Key('app_lock_switch'),
                  secondary: const Icon(Icons.fingerprint),
                  title: Text(t('app_lock')),
                  subtitle: Text(t('app_lock_hint')),
                  value: enabled,
                  onChanged: _toggleLock,
                ),
                if (enabled) ...[
                  const Divider(height: 1),
                  ListTile(
                    key: const Key('app_lock_now'),
                    leading: const Icon(Icons.lock_outline),
                    title: Text(t('app_lock_now')),
                    subtitle: Text(t('app_lock_now_hint')),
                    onTap: lock.lockNow,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Leaves this organization for the list of organizations on the phone.
  /// Its records stay; opening it again brings them back.
  Future<void> _leaveWorkspace() async {
    if (!widget.services.session.isOwner) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_owner_only'))));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('workspace_switch')),
        content: Text(t('workspace_leave_confirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(key: const Key('workspace_leave_yes'), onPressed: () => Navigator.pop(ctx, true), child: Text(t('workspace_switch'))),
        ],
      ),
    );
    if (ok != true) return;
    final dir = await WorkspaceDirectory.load();
    final profile = await widget.services.repository.getProfile();
    final active = dir.active;
    if (active != null && profile != null) dir.describe(active.id, name: profile.name, type: profile.businessType.name);
    dir.activeId = null;
    await dir.save();
    AppRestart.request();
  }

  Widget _organizationSection() {
    final profile = _profile!;
    final workspace = _workspace!;
    return Card(
      child: Column(
        children: [
          ListTile(
            key: const Key('open_org_info'),
            leading: const Icon(Icons.apartment_outlined),
            title: Text(t('org_info')),
            subtitle: Text(profile.name),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(OrganizationInfoScreen(services: widget.services, profile: profile, locale: _locale)),
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('open_rename_terms'),
            leading: const Icon(Icons.drive_file_rename_outline),
            title: Text(t('rename_terms')),
            subtitle: Text(t('rename_terms_short')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(RenameTermsScreen(services: widget.services, workspace: workspace, locale: _locale)),
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('open_staff_access'),
            leading: const Icon(Icons.manage_accounts_outlined),
            title: Text(t('staff_access_title')),
            subtitle: Text(t('staff_access_short')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(StaffAccessScreen(services: widget.services, workspace: workspace, locale: _locale)),
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('open_own_page'),
            leading: const Icon(Icons.storefront_outlined),
            title: Text(t('own_page_title')),
            subtitle: Text(t('own_page_short')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(OwnPageScreen(services: widget.services, locale: _locale)),
          ),
          if (workspace.isInstitution) ...[
            const Divider(height: 1),
            ListTile(
              key: const Key('open_fee_heads'),
              leading: const Icon(Icons.category_outlined),
              title: Text(t('fee_heads_title')),
              subtitle: Text(t('fee_heads_short_${workspace.personKind!.name}')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _push(FeeHeadsScreen(services: widget.services, kind: workspace.personKind!, locale: _locale)),
            ),
            if (workspace.has(WorkspaceModule.exams)) ...[
              const Divider(height: 1),
              ListTile(
                key: const Key('open_grading'),
                leading: const Icon(Icons.grading_outlined),
                title: Text(t('grading_title')),
                subtitle: Text(t('grading_short')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _push(GradingScaleScreen(services: widget.services, locale: _locale)),
              ),
            ],
          ],
          if (!workspace.isInstitution) ...[
            const Divider(height: 1),
            ListTile(
              key: const Key('open_loyalty'),
              leading: const Icon(Icons.loyalty_outlined),
              title: Text(t('loyalty_title')),
              subtitle: Text(t('loyalty_short')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _push(LoyaltySettingsScreen(services: widget.services, locale: _locale)),
            ),
          ],
          const Divider(height: 1),
          ListTile(
            key: const Key('open_change_log'),
            leading: const Icon(Icons.history),
            title: Text(t('change_log')),
            subtitle: Text(t('change_log_short')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(ChangeHistoryScreen(services: widget.services, locale: _locale, title: t('change_log'))),
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('open_document_style'),
            leading: const Icon(Icons.design_services_outlined),
            title: Text(t('document_style')),
            subtitle: Text(t('document_style_short')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(DocumentStyleScreen(services: widget.services, locale: _locale)),
          ),
        ],
      ),
    );
  }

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
          _heading('settings_account'),
          _accountSection(),
          if (_profile != null && _workspace != null) ...[
            _heading('settings_organization'),
            _organizationSection(),
          ],
          _heading('settings_app'),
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
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              key: const Key('open_theme_designer'),
              leading: const Icon(Icons.palette_outlined),
              title: Text(t('theme_designer')),
              subtitle: Text(t('theme_designer_sub')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ThemeDesignerScreen(services: widget.services, locale: _locale),
              )),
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
