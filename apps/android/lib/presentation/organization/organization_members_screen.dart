import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_services.dart';
import '../../data/remote/api_client.dart';
import '../../data/remote/organization_api.dart';
import '../../l10n/app_text.dart';
import '../auth/sign_in_screen.dart';
import '../common/ui_kit.dart';
import 'organization_page_screens.dart';

/// For owners and admins: the join code to share, requests waiting for a
/// decision, and current members. The server checks the manager role on
/// every call; this screen only offers the actions.
class OrganizationMembersScreen extends StatefulWidget {
  const OrganizationMembersScreen({
    super.key,
    required this.services,
    required this.membership,
    required this.api,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final MembershipContext membership;
  final OrganizationApi api;
  final AppLocale locale;

  @override
  State<OrganizationMembersScreen> createState() => _OrganizationMembersScreenState();
}

class _OrganizationMembersScreenState extends State<OrganizationMembersScreen> {
  late Future<List<MemberInfo>> _members;
  late String? _joinCode = widget.membership.organization.joinCode;
  bool _busy = false;

  String t(String key) => AppText.get(widget.locale, key);
  String get _orgId => widget.membership.organization.id;

  @override
  void initState() {
    super.initState();
    _members = widget.api.members(_orgId);
  }

  void _show(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _decide(MemberInfo member, String decision) async {
    if (_busy) return;
    if (decision == 'remove') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('org_remove_title')),
          content: Text(t('org_remove_message').replaceFirst('{name}', member.label)),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(t('org_remove'))),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final updated = widget.api.decide(_orgId, member.membershipId, decision);
      setState(() { _members = updated; });
      await updated;
    } on ApiException catch (e) {
      if (mounted) {
        _show(apiFailureText(e, widget.locale));
        setState(() { _members = widget.api.members(_orgId); });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotate() async {
    try {
      final org = await widget.api.rotateJoinCode(_orgId);
      if (!mounted) return;
      setState(() => _joinCode = org.joinCode);
      _show(t('org_code_rotated'));
    } on ApiException catch (e) {
      if (mounted) _show(apiFailureText(e, widget.locale));
    }
  }

  Future<void> _copy() async {
    final code = _joinCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) _show(t('org_code_copied'));
  }

  Widget _memberTile(MemberInfo member) {
    final pending = member.status == 'pending';
    final actions = <Widget>[
      if (pending) ...[
        IconButton(
          tooltip: t('org_approve'),
          icon: const Icon(Icons.check_circle_outline),
          onPressed: _busy ? null : () => _decide(member, 'approve'),
        ),
        IconButton(
          tooltip: t('org_reject'),
          icon: const Icon(Icons.cancel_outlined),
          onPressed: _busy ? null : () => _decide(member, 'reject'),
        ),
      ] else if (member.status == 'active' && member.role != 'owner')
        IconButton(
          tooltip: t('org_remove'),
          icon: const Icon(Icons.person_remove_outlined),
          onPressed: _busy ? null : () => _decide(member, 'remove'),
        ),
    ];
    return ListTile(
      title: Text(member.label.isEmpty ? t('org_unnamed_member') : member.label),
      subtitle: Text('${t('member_role_${member.role}')} · ${t('membership_status_${member.status}')}'),
      trailing: actions.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: actions),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.membership.organization.name),
        actions: [
          IconButton(
            key: const Key('open_page_editor'),
            tooltip: t('page_edit_entry'),
            icon: const Icon(Icons.storefront_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrganizationPageEditorScreen(
                  services: widget.services,
                  membership: widget.membership,
                  locale: widget.locale,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<MemberInfo>>(
          future: _members,
          builder: (context, snapshot) {
            final loading = snapshot.connectionState != ConnectionState.done;
            final members = snapshot.data ?? const <MemberInfo>[];
            final pending = members.where((m) => m.status == 'pending').toList();
            final active = members.where((m) => m.status == 'active').toList();
            return ListView(
              padding: const EdgeInsets.all(Space.md),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('org_join_code'), style: text.labelLarge),
                        const SizedBox(height: Space.xs),
                        SelectableText(_joinCode ?? '—', style: text.headlineMedium),
                        const SizedBox(height: Space.xs),
                        Text(t('org_code_share_hint'), style: text.bodySmall),
                        const SizedBox(height: Space.sm),
                        Wrap(
                          spacing: Space.sm,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _copy,
                              icon: const Icon(Icons.copy),
                              label: Text(t('org_copy_code')),
                            ),
                            TextButton.icon(
                              onPressed: _rotate,
                              icon: const Icon(Icons.refresh),
                              label: Text(t('org_new_code')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Space.md),
                if (loading)
                  const Center(child: CircularProgressIndicator())
                else if (snapshot.hasError)
                  LoadFailure(
                    message: apiFailureText(snapshot.error!, widget.locale),
                    retryLabel: t('retry'),
                    onRetry: () => setState(() { _members = widget.api.members(_orgId); }),
                  )
                else ...[
                  Text('${t('org_requests')} (${formatCount(pending.length, widget.locale)})',
                      style: text.titleMedium),
                  if (pending.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.sm),
                      child: Text(t('org_no_requests')),
                    )
                  else
                    for (final member in pending) _memberTile(member),
                  const Divider(height: Space.xl),
                  Text('${t('org_members')} (${formatCount(active.length, widget.locale)})',
                      style: text.titleMedium),
                  for (final member in active) _memberTile(member),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
