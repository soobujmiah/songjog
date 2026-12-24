import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/change_entry.dart';
import '../../domain/models/staff.dart';
import '../../domain/models/staff_access.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Owner only: which staff may use this phone, with what PIN and what
/// they may open. Staff never edit saved records or money entries.
class StaffAccessScreen extends StatefulWidget {
  const StaffAccessScreen({super.key, required this.services, required this.workspace, this.locale = AppLocale.bangla});

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;

  @override
  State<StaffAccessScreen> createState() => _StaffAccessScreenState();
}

class _StaffAccessScreenState extends State<StaffAccessScreen> {
  List<StaffMember>? _staff;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    widget.services.staff.getStaff().then((s) {
      if (mounted) setState(() => _staff = s);
    });
  }

  StaffAccessBook get _book => widget.services.session.book;

  Future<void> _setOwnerPin() async {
    final pin = await showDialog<String>(
      context: context,
      builder: (_) => PinDialog(locale: widget.locale, title: t('staff_owner_pin_set'), confirm: true),
    );
    if (pin == null) return;
    await widget.services.session.saveBook(_book.withOwnerPin(pin));
    await widget.services.changes.action('staff_access', 'owner', ChangeAction.edited, label: t('staff_owner_pin'));
    if (mounted) setState(() {});
  }

  Future<void> _edit(StaffMember member) async {
    final saved = await Navigator.of(context).push<StaffAccess>(MaterialPageRoute(
      builder: (_) => _AccessEditor(
        locale: widget.locale,
        member: member,
        workspace: widget.workspace,
        existing: _book.of(member.id),
      ),
    ));
    if (saved == null) return;
    final before = _book.of(member.id);
    await widget.services.session.saveBook(_book.put(saved));
    Map<String, String> fields(StaffAccess? a) => a == null
        ? const {}
        : {
            'staff_access_role': t('staff_role_${a.role.name}'),
            'staff_access_modules': a.modules
                .where(widget.workspace.has)
                .map((m) => t('module_${m.name}'))
                .join(', '),
            'staff_access_totals': t(a.seeTotals ? 'on' : 'off'),
            'staff_access_refunds': t(a.refunds ? 'on' : 'off'),
            'staff_access_active': t(a.active ? 'on' : 'off'),
          };
    if (before == null) {
      await widget.services.changes.added('staff_access', member.id, label: member.name, fields: fields(saved));
    } else {
      await widget.services.changes.edited('staff_access', member.id,
          label: member.name, before: fields(before), after: fields(saved));
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final staff = _staff;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('staff_access_title'))),
      body: staff == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  Text(t('staff_access_hint')),
                  const SizedBox(height: Space.md),
                  Card(
                    child: ListTile(
                      key: const Key('staff_owner_pin'),
                      leading: const Icon(Icons.admin_panel_settings_outlined),
                      title: Text(t('staff_owner_pin')),
                      subtitle: Text(t(_book.hasOwnerPin ? 'staff_owner_pin_on' : 'staff_owner_pin_needed')),
                      trailing: Text(t(_book.hasOwnerPin ? 'change' : 'staff_owner_pin_set')),
                      onTap: _setOwnerPin,
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Text(t('staff'), style: text.titleMedium),
                  if (staff.isEmpty)
                    Padding(padding: const EdgeInsets.all(Space.md), child: Text(t('staff_access_no_staff'))),
                  for (final m in staff)
                    ListTile(
                      key: Key('staff_access_${m.id}'),
                      enabled: _book.hasOwnerPin,
                      leading: const Icon(Icons.badge_outlined),
                      title: Text(m.name),
                      subtitle: Text(switch (_book.of(m.id)) {
                        null => t('staff_access_none'),
                        final a when !a.active => t('staff_access_paused'),
                        final a => t('staff_role_${a.role.name}'),
                      }),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _edit(m),
                    ),
                  if (!_book.hasOwnerPin && staff.isNotEmpty)
                    Text(t('staff_access_owner_first'), style: text.bodySmall),
                ],
              ),
            ),
    );
  }
}

class _AccessEditor extends StatefulWidget {
  const _AccessEditor({required this.locale, required this.member, required this.workspace, this.existing});

  final AppLocale locale;
  final StaffMember member;
  final WorkspaceProfile workspace;
  final StaffAccess? existing;

  @override
  State<_AccessEditor> createState() => _AccessEditorState();
}

class _AccessEditorState extends State<_AccessEditor> {
  late StaffRole _role = widget.existing?.role ?? StaffRole.cashier;
  late Set<WorkspaceModule> _modules = widget.existing?.modules ?? _preset(_role);
  late bool _totals = widget.existing?.seeTotals ?? false;
  late bool _refunds = widget.existing?.refunds ?? false;
  late bool _active = widget.existing?.active ?? true;
  String? _salt;
  String? _hash;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  Set<WorkspaceModule> _preset(StaffRole role) =>
      {for (final m in roleModules(role)) if (widget.workspace.has(m)) m};

  List<WorkspaceModule> get _choices => [for (final m in widget.workspace.modules) if (m != WorkspaceModule.staff) m];

  Future<void> _pin() async {
    final pin = await showDialog<String>(
      context: context,
      builder: (_) => PinDialog(locale: widget.locale, title: t('staff_pin_set'), confirm: true),
    );
    if (pin == null) return;
    final salt = newSalt();
    setState(() {
      _salt = salt;
      _hash = hashPin(salt, pin);
      _error = null;
    });
  }

  void _save() {
    final salt = _salt ?? widget.existing?.salt;
    final hash = _hash ?? widget.existing?.pinHash;
    if (salt == null || hash == null) {
      setState(() => _error = t('staff_pin_needed'));
      return;
    }
    Navigator.of(context).pop(StaffAccess(
      staffId: widget.member.id,
      name: widget.member.name,
      role: _role,
      modules: _modules,
      salt: salt,
      pinHash: hash,
      seeTotals: _totals,
      refunds: _refunds,
      active: _active,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hasPin = _hash != null || widget.existing != null;
    return Scaffold(
      appBar: AppBar(title: Text(widget.member.name)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            SwitchListTile(
              key: const Key('staff_access_active'),
              contentPadding: EdgeInsets.zero,
              title: Text(t('staff_access_active')),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            ListTile(
              key: const Key('staff_access_pin'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.pin_outlined),
              title: Text(t('staff_pin')),
              subtitle: Text(t(hasPin ? 'staff_pin_on' : 'staff_pin_needed')),
              trailing: Text(t(hasPin ? 'change' : 'staff_pin_set')),
              onTap: _pin,
            ),
            const SizedBox(height: Space.sm),
            Text(t('staff_access_role'), style: text.titleMedium),
            const SizedBox(height: Space.xs),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (final r in StaffRole.values)
                  ChoiceChip(
                    key: Key('staff_role_${r.name}'),
                    label: Text(t('staff_role_${r.name}')),
                    selected: _role == r,
                    onSelected: (_) => setState(() {
                      _role = r;
                      _modules = _preset(r);
                      _totals = r == StaffRole.manager;
                      _refunds = r == StaffRole.manager;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: Space.md),
            Text(t('staff_access_modules'), style: text.titleMedium),
            for (final m in _choices)
              CheckboxListTile(
                key: Key('staff_module_${m.name}'),
                contentPadding: EdgeInsets.zero,
                title: Text(t('module_${m.name}')),
                value: _modules.contains(m),
                onChanged: (v) => setState(() {
                  _modules = {..._modules};
                  if (v == true) {
                    _modules.add(m);
                  } else {
                    _modules.remove(m);
                  }
                }),
              ),
            SwitchListTile(
              key: const Key('staff_access_totals'),
              contentPadding: EdgeInsets.zero,
              title: Text(t('staff_access_totals')),
              value: _totals,
              onChanged: (v) => setState(() => _totals = v),
            ),
            SwitchListTile(
              key: const Key('staff_access_refunds'),
              contentPadding: EdgeInsets.zero,
              title: Text(t('staff_access_refunds')),
              value: _refunds,
              onChanged: (v) => setState(() => _refunds = v),
            ),
            const SizedBox(height: Space.sm),
            Text(t('staff_access_never'), style: text.bodySmall),
            if (_error != null) ...[
              const SizedBox(height: Space.sm),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(key: const Key('staff_access_save'), onPressed: _save, child: Text(t('save'))),
          ],
        ),
      ),
    );
  }
}

/// Asks for a 4 to 6 digit PIN, twice when [confirm] is on.
class PinDialog extends StatefulWidget {
  const PinDialog({super.key, required this.locale, required this.title, this.confirm = false, this.message});

  final AppLocale locale;
  final String title;
  final bool confirm;
  final String? message;

  @override
  State<PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<PinDialog> {
  final _pin = TextEditingController();
  final _again = TextEditingController();
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _pin.dispose();
    _again.dispose();
    super.dispose();
  }

  void _done() {
    final pin = _pin.text.trim();
    if (!validPin(pin)) {
      setState(() => _error = t('staff_pin_invalid'));
      return;
    }
    if (widget.confirm && pin != _again.text.trim()) {
      setState(() => _error = t('staff_pin_mismatch'));
      return;
    }
    Navigator.of(context).pop(pin);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.message != null) Text(widget.message!),
            TextField(
              key: const Key('pin_field'),
              controller: _pin,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(labelText: t('staff_pin')),
              onSubmitted: widget.confirm ? null : (_) => _done(),
            ),
            if (widget.confirm)
              TextField(
                key: const Key('pin_again'),
                controller: _again,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(labelText: t('staff_pin_again')),
              ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
          FilledButton(key: const Key('pin_done'), onPressed: _done, child: Text(t('ok'))),
        ],
      );
}

/// Choose who uses the phone now. Staff sign in with their own PIN; going
/// back to the owner needs the owner's PIN.
Future<void> showSwitchUser(BuildContext context, AppServices services, AppLocale locale) async {
  String t(String key) => AppText.get(locale, key);
  final session = services.session;
  final messenger = ScaffoldMessenger.of(context);
  final people = [for (final p in session.book.people) if (p.active) p];
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(t('staff_switch_title'), style: Theme.of(ctx).textTheme.titleLarge)),
          if (!session.isOwner)
            ListTile(
              key: const Key('switch_to_owner'),
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(t('staff_switch_owner')),
              onTap: () => Navigator.of(ctx).pop(''),
            ),
          for (final p in people)
            if (p.staffId != session.current.value?.staffId)
              ListTile(
                key: Key('switch_to_${p.staffId}'),
                leading: const Icon(Icons.badge_outlined),
                title: Text(p.name),
                subtitle: Text(t('staff_role_${p.role.name}')),
                onTap: () => Navigator.of(ctx).pop(p.staffId),
              ),
          if (people.isEmpty) ListTile(title: Text(t('staff_switch_none'))),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  final name = choice.isEmpty ? t('staff_switch_owner') : session.book.of(choice)!.name;
  final pin = await showDialog<String>(
    context: context,
    builder: (_) => PinDialog(locale: locale, title: name, message: t(choice.isEmpty ? 'staff_owner_pin_ask' : 'staff_pin_ask')),
  );
  if (pin == null) return;
  final ok = choice.isEmpty ? await session.backToOwner(pin) : await session.signIn(choice, pin);
  if (!ok) {
    final wait = session.waitSeconds;
    messenger.showSnackBar(SnackBar(
      content: Text(wait > 0
          ? t('staff_pin_wait').replaceFirst('{seconds}', formatCount(wait, locale))
          : t('staff_pin_wrong')),
    ));
    return;
  }
  await services.changes.action('staff_session', choice.isEmpty ? 'owner' : choice, ChangeAction.edited,
      label: t('staff_switched').replaceFirst('{name}', name));
}

/// App bar buttons that depend on who uses the phone: settings for the
/// owner, the staff member's name for staff, and a switch button once any
/// staff member has access.
List<Widget> sessionActions({
  required BuildContext context,
  required AppServices services,
  required AppLocale locale,
  required VoidCallback openSettings,
}) {
  String t(String key) => AppText.get(locale, key);
  final session = services.session;
  final staff = session.current.value;
  final canSwitch = session.book.people.any((p) => p.active) && session.book.hasOwnerPin;
  return [
    if (staff != null)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Chip(
          key: const Key('staff_badge'),
          avatar: const Icon(Icons.badge_outlined, size: 18),
          label: Text(staff.name),
        ),
      ),
    if (canSwitch)
      IconButton(
        key: const Key('switch_user'),
        icon: const Icon(Icons.switch_account_outlined),
        tooltip: t('staff_switch_title'),
        onPressed: () => showSwitchUser(context, services, locale),
      ),
    if (staff == null)
      IconButton(
        icon: const Icon(Icons.settings_outlined),
        tooltip: t('settings'),
        onPressed: openSettings,
      ),
  ];
}
