import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../data/remote/api_client.dart';
import '../../data/remote/organization_api.dart';
import '../../l10n/app_text.dart';
import '../auth/sign_in_screen.dart';
import '../common/ui_kit.dart';
import 'organization_members_screen.dart';

/// Every organization the account belongs to, in whatever role: owner of
/// a shop, student of an institute, customer of a pharmacy. From here a
/// person joins another organization with its code or opens their own
/// workspace online.
class OrganizationsScreen extends StatefulWidget {
  const OrganizationsScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.api});

  final AppServices services;
  final AppLocale locale;

  /// Injected in tests; defaults to the platform backend.
  final OrganizationApi? api;

  @override
  State<OrganizationsScreen> createState() => _OrganizationsScreenState();
}

class _OrganizationsScreenState extends State<OrganizationsScreen> {
  late final OrganizationApi _api = widget.api ?? OrganizationApi(widget.services.auth);
  Future<List<MembershipContext>>? _contexts;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _contexts = widget.services.auth.isSignedIn ? _api.mine() : null;
  }

  Future<void> _signIn() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => SignInScreen(services: widget.services, locale: widget.locale)),
    );
    if (mounted) setState(_reload);
  }

  void _show(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _join() async {
    final request = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _JoinSheet(locale: widget.locale),
    );
    if (request == null || !mounted) return;
    try {
      final outcome = await _api.join(request.$1, request.$2);
      if (!mounted) return;
      _show(t(outcome.status == JoinStatus.requested ? 'org_join_requested' : 'org_already_member')
          .replaceFirst('{name}', outcome.context.organization.name));
      setState(_reload);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.kind == ApiFailureKind.notFound) {
        _show(t('org_code_not_found'));
      } else if (e.code == 'error.org.join_rate_limited') {
        _show(t('org_join_rate_limited'));
      } else {
        _show(apiFailureText(e, widget.locale));
      }
    }
  }

  Future<void> _create() async {
    final profile = await widget.services.repository.getProfile();
    if (!mounted) return;
    if (profile == null) {
      _show(t('org_needs_workspace'));
      return;
    }
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(locale: widget.locale, initial: profile.name),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    try {
      final created = await _api.create(name.trim(), profile.businessType.name);
      if (!mounted) return;
      _show(t('org_created').replaceFirst('{name}', created.organization.name));
      setState(_reload);
    } on ApiException catch (e) {
      if (mounted) _show(apiFailureText(e, widget.locale));
    }
  }

  Future<void> _open(MembershipContext membership) async {
    if (!membership.canManage) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => OrganizationMembersScreen(
          services: widget.services,
          locale: widget.locale,
          membership: membership,
          api: _api,
        ),
      ),
    );
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.services.auth;
    return Scaffold(
      appBar: AppBar(title: Text(t('my_organizations'))),
      floatingActionButton: auth.isSignedIn
          ? FloatingActionButton.extended(
              onPressed: _join,
              icon: const Icon(Icons.group_add_outlined),
              label: Text(t('org_join_with_code')),
            )
          : null,
      body: SafeArea(
        child: !widget.services.api.isConfigured
            ? EmptyState(
                icon: Icons.cloud_off_outlined,
                title: t('online_not_configured_title'),
                message: t('online_not_configured_message'),
              )
            : !auth.isSignedIn
                ? EmptyState(
                    icon: Icons.account_circle_outlined,
                    title: t('org_sign_in_first'),
                    message: t('org_explainer'),
                    action: FilledButton(onPressed: _signIn, child: Text(t('sign_in'))),
                  )
                : FutureBuilder<List<MembershipContext>>(
                    future: _contexts,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return LoadFailure(
                          message: apiFailureText(snapshot.error!, widget.locale),
                          retryLabel: t('retry'),
                          onRetry: () => setState(_reload),
                        );
                      }
                      final items = snapshot.data ?? const <MembershipContext>[];
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
                        children: [
                          Text(t('org_explainer')),
                          const SizedBox(height: Space.md),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                            onPressed: _create,
                            icon: const Icon(Icons.cloud_upload_outlined),
                            label: Text(t('org_open_online')),
                          ),
                          const SizedBox(height: Space.md),
                          if (items.isEmpty)
                            EmptyState(icon: Icons.apartment_outlined, title: t('org_none_yet'))
                          else
                            for (final item in items)
                              Card(
                                child: ListTile(
                                  leading: Icon(item.canManage ? Icons.admin_panel_settings_outlined : Icons.apartment),
                                  title: Text(item.organization.name),
                                  subtitle: Text(
                                    '${t('member_role_${item.role}')} · ${t('membership_status_${item.status}')}',
                                  ),
                                  trailing: item.canManage ? const Icon(Icons.chevron_right) : null,
                                  onTap: item.canManage ? () => _open(item) : null,
                                ),
                              ),
                        ],
                      );
                    },
                  ),
      ),
    );
  }
}

class _JoinSheet extends StatefulWidget {
  const _JoinSheet({required this.locale});

  final AppLocale locale;

  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  final _code = TextEditingController();
  String _role = joinableRoles.first;

  String t(String key) => AppText.get(widget.locale, key);

  String get _normalized => toLatinDigits(_code.text).replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  bool get _valid => RegExp(r'^[A-Z2-9]{8}$').hasMatch(_normalized);

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        Space.lg,
        Space.lg,
        Space.lg + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('org_join_with_code'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: Space.sm),
          Text(t('org_join_explainer')),
          const SizedBox(height: Space.md),
          TextField(
            key: const Key('join_code'),
            controller: _code,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: t('org_join_code'),
              hintText: 'ABCD2345',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: Space.md),
          DropdownButtonFormField<String>(
            initialValue: _role,
            decoration: InputDecoration(labelText: t('org_join_as'), border: const OutlineInputBorder()),
            items: [
              for (final role in joinableRoles)
                DropdownMenuItem(value: role, child: Text(t('member_role_$role'))),
            ],
            onChanged: (value) => setState(() => _role = value ?? _role),
          ),
          const SizedBox(height: Space.lg),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
            onPressed: _valid ? () => Navigator.of(context).pop((_normalized, _role)) : null,
            child: Text(t('org_send_request')),
          ),
        ],
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.locale, required this.initial});

  final AppLocale locale;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.initial);

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t('org_open_online')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(t('org_open_online_explainer')),
          const SizedBox(height: Space.md),
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: t('org_name'), border: const OutlineInputBorder()),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
        FilledButton(onPressed: () => Navigator.of(context).pop(_name.text), child: Text(t('org_create'))),
      ],
    );
  }
}
