import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/models/loyalty.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../../l10n/term_overrides.dart';
import '../common/ui_kit.dart';

/// The label key for a business type, such as business_type_general_shop.
String businessTypeKey(BusinessType type) =>
    'business_type_${type.name.replaceAllMapped(RegExp(r'[A-Z]'), (m) => '_${m.group(0)!.toLowerCase()}')}';

/// Edit the organization's name, phone, address and kind detail. The type
/// itself is fixed, because records and modules depend on it.
class OrganizationInfoScreen extends StatefulWidget {
  const OrganizationInfoScreen({super.key, required this.services, required this.profile, this.locale = AppLocale.bangla});

  final AppServices services;
  final BusinessProfile profile;
  final AppLocale locale;

  @override
  State<OrganizationInfoScreen> createState() => _OrganizationInfoScreenState();
}

class _OrganizationInfoScreenState extends State<OrganizationInfoScreen> {
  late final _name = TextEditingController(text: widget.profile.name);
  late final _phone = TextEditingController(text: widget.profile.phone ?? '');
  late final _address = TextEditingController(text: widget.profile.address ?? '');
  late final _subtype = TextEditingController(text: widget.profile.subtype ?? '');
  bool _saving = false;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _subtype.dispose();
    super.dispose();
  }

  String? _clean(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = t('org_name_required'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final p = widget.profile;
    try {
      await widget.services.repository.saveProfile(BusinessProfile(
        id: p.id,
        name: _name.text.trim(),
        workspaceKind: p.workspaceKind,
        businessType: p.businessType,
        subtype: _clean(_subtype),
        phone: _clean(_phone),
        address: _clean(_address),
      ));
      if (!mounted) return;
      // Every screen shows the new name from here on.
      widget.services.dataReloads.value++;
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = t('save_failed');
        });
      }
    }
  }

  Widget _field(TextEditingController c, String label, {Key? key, TextInputType? type}) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: TextField(
          key: key,
          controller: c,
          keyboardType: type,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('org_info'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            _field(_name, t('workspace_name'), key: const Key('org_info_name')),
            _field(_phone, t('phone'), key: const Key('org_info_phone'), type: TextInputType.phone),
            _field(_address, t('address'), key: const Key('org_info_address')),
            _field(_subtype, t('org_subtype'), key: const Key('org_info_subtype')),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.category_outlined),
              title: Text(t('org_type')),
              subtitle: Text('${t(businessTypeKey(widget.profile.businessType))} · ${t('org_type_fixed')}'),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: Space.md),
            FilledButton(
              key: const Key('org_info_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _saving ? null : _save,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rename the main labels in the owner's own words, for the current
/// language only, keeping each language pure.
class RenameTermsScreen extends StatefulWidget {
  const RenameTermsScreen({super.key, required this.services, required this.workspace, this.locale = AppLocale.bangla});

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;

  @override
  State<RenameTermsScreen> createState() => _RenameTermsScreenState();
}

class _RenameTermsScreenState extends State<RenameTermsScreen> {
  Map<AppLocale, Map<String, String>>? _names;
  bool _changed = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    TermOverrides.read(widget.services.keyValues).then((names) {
      if (mounted) setState(() => _names = names);
    });
  }

  Future<void> _edit(String key) async {
    final names = _names!;
    final original = AppText.original(widget.locale, key);
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(
        locale: widget.locale,
        original: original,
        current: names[widget.locale]![key] ?? original,
      ),
    );
    if (result == null || !mounted) return;
    final updated = {for (final e in names.entries) e.key: Map<String, String>.of(e.value)};
    if (result.isEmpty || result == original) {
      updated[widget.locale]!.remove(key);
    } else {
      updated[widget.locale]![key] = result;
    }
    try {
      await TermOverrides.save(widget.services.keyValues, updated);
      if (mounted) {
        setState(() {
          _names = updated;
          _changed = true;
        });
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = _names;
    final keys = TermOverrides.renamableKeys(widget.workspace);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        // Screens behind show the new names once the app redraws.
        if (didPop && _changed) widget.services.dataReloads.value++;
      },
      child: Scaffold(
        appBar: AppBar(title: Text(t('rename_terms'))),
        body: names == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(Space.md),
                    child: Text(t('rename_terms_hint')),
                  ),
                  for (final key in keys)
                    ListTile(
                      key: Key('rename_$key'),
                      title: Text(names[widget.locale]![key] ?? AppText.original(widget.locale, key)),
                      subtitle: names[widget.locale]!.containsKey(key)
                          ? Text('${t('rename_original')}: ${AppText.original(widget.locale, key)}')
                          : null,
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => _edit(key),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Asks for a new name; owns its text field so it is disposed with the dialog.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.locale, required this.original, required this.current});

  final AppLocale locale;
  final String original;
  final String current;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.current);
  String? _problem;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t('rename_title')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${t('rename_original')}: ${widget.original}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: Space.sm),
          TextField(
            key: const Key('rename_field'),
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(border: const OutlineInputBorder(), errorText: _problem == null ? null : t(_problem!)),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, ''), child: Text(t('rename_reset'))),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
        FilledButton(
          key: const Key('rename_save'),
          onPressed: () {
            final issue = TermOverrides.purityProblem(widget.locale, _controller.text);
            if (issue != null) {
              setState(() => _problem = issue);
              return;
            }
            Navigator.pop(context, _controller.text.trim());
          },
          child: Text(t('save')),
        ),
      ],
    );
  }
}

/// The shop's points rule: on or off, taka per point and what a point is worth.
class LoyaltySettingsScreen extends StatefulWidget {
  const LoyaltySettingsScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<LoyaltySettingsScreen> createState() => _LoyaltySettingsScreenState();
}

class _LoyaltySettingsScreenState extends State<LoyaltySettingsScreen> {
  LoyaltyRule? _rule;
  final _taka = TextEditingController();
  final _value = TextEditingController();
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    widget.services.loyaltyRule().then((rule) {
      if (!mounted) return;
      _taka.text = '${rule.takaPerPoint}';
      _value.text = minorToTaka(rule.pointValueMinor);
      setState(() => _rule = rule);
    });
  }

  @override
  void dispose() {
    _taka.dispose();
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final taka = int.tryParse(toLatinDigits(_taka.text.trim()));
    int? value;
    try {
      value = takaToMinor(_value.text.trim());
    } on FormatException {
      value = null;
    }
    if (taka == null || taka <= 0 || value == null || value <= 0) {
      setState(() => _error = t('loyalty_invalid'));
      return;
    }
    final old = _rule!;
    final rule = LoyaltyRule(enabled: old.enabled, takaPerPoint: taka, pointValueMinor: value);
    await widget.services.saveLoyaltyRule(rule);
    Map<String, String> fields(LoyaltyRule r) => {
          'loyalty_enabled': t(r.enabled ? 'on' : 'off'),
          'loyalty_taka_per_point': '${r.takaPerPoint}',
          'loyalty_point_value': minorToTaka(r.pointValueMinor),
        };
    await widget.services.changes.edited('loyalty', 'rule', label: t('loyalty_title'), before: fields(old), after: fields(rule));
    if (!mounted) return;
    setState(() {
      _rule = rule;
      _error = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('loyalty_saved'))));
  }

  @override
  Widget build(BuildContext context) {
    final rule = _rule;
    return Scaffold(
      appBar: AppBar(title: Text(t('loyalty_title'))),
      body: rule == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  Text(t('loyalty_hint')),
                  const SizedBox(height: Space.md),
                  SwitchListTile(
                    key: const Key('loyalty_enabled'),
                    title: Text(t('loyalty_enabled')),
                    value: rule.enabled,
                    onChanged: (v) => setState(() => _rule = LoyaltyRule(
                          enabled: v,
                          takaPerPoint: rule.takaPerPoint,
                          pointValueMinor: rule.pointValueMinor,
                        )),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    key: const Key('loyalty_taka'),
                    controller: _taka,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: t('loyalty_taka_per_point')),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    key: const Key('loyalty_value'),
                    controller: _value,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: t('loyalty_point_value')),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: Space.sm),
                    Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: Space.lg),
                  FilledButton(key: const Key('loyalty_save'), onPressed: _save, child: Text(t('save'))),
                ],
              ),
            ),
    );
  }
}
