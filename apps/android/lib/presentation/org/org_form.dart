import 'package:flutter/material.dart';

import '../../application/sale/sale_service.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

enum OrgFieldType { text, multiline, money, phone, date, choice, number }

/// One box on an organization form. Values come back as text: money as
/// poisha, dates as ISO days, choices as the option's key.
class OrgField {
  const OrgField(
    this.key,
    this.label, {
    this.type = OrgFieldType.text,
    this.initial,
    this.required = false,
    this.options = const {},
    this.locked = false,
  });

  final String key;
  final String label;
  final OrgFieldType type;
  final String? initial;
  final bool required;

  /// For [OrgFieldType.choice]: key to label, with '' meaning none.
  final Map<String, String> options;

  /// Shown but not changeable (a saved amount).
  final bool locked;
}

/// Shows a form; null when cancelled.
Future<Map<String, String>?> showOrgForm(
  BuildContext context, {
  required AppLocale locale,
  required String title,
  required List<OrgField> fields,
}) =>
    Navigator.of(context).push<Map<String, String>>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _OrgFormScreen(locale: locale, title: title, fields: fields),
    ));

class _OrgFormScreen extends StatefulWidget {
  const _OrgFormScreen({required this.locale, required this.title, required this.fields});

  final AppLocale locale;
  final String title;
  final List<OrgField> fields;

  @override
  State<_OrgFormScreen> createState() => _OrgFormScreenState();
}

class _OrgFormScreenState extends State<_OrgFormScreen> {
  late final Map<String, TextEditingController> _text = {
    for (final f in widget.fields)
      if (f.type != OrgFieldType.date && f.type != OrgFieldType.choice)
        f.key: TextEditingController(
          text: f.type == OrgFieldType.money && f.initial != null && f.initial!.isNotEmpty
              ? minorToTaka(int.tryParse(f.initial!) ?? 0)
              : f.initial ?? '',
        ),
  };
  late final Map<String, String> _picked = {
    for (final f in widget.fields)
      if (f.type == OrgFieldType.date || f.type == OrgFieldType.choice) f.key: f.initial ?? '',
  };
  final Map<String, String> _errors = {};

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final out = <String, String>{};
    _errors.clear();
    for (final f in widget.fields) {
      var value = (_text[f.key]?.text ?? _picked[f.key] ?? '').trim();
      if (f.type == OrgFieldType.money && value.isNotEmpty) {
        try {
          final minor = takaToMinor(value);
          if (minor < 0) throw const FormatException();
          value = '$minor';
        } on FormatException {
          _errors[f.key] = t('pos_amount_invalid');
          continue;
        }
      }
      if (f.type == OrgFieldType.number && value.isNotEmpty) {
        final n = int.tryParse(toLatinDigits(value));
        if (n == null || n < 0) {
          _errors[f.key] = t('org_number_invalid');
          continue;
        }
        value = '$n';
      }
      if (f.type == OrgFieldType.phone) value = toLatinDigits(value);
      if (f.required && (value.isEmpty || (f.type == OrgFieldType.money && value == '0'))) {
        _errors[f.key] = t('org_field_needed');
        continue;
      }
      out[f.key] = value;
    }
    if (_errors.isNotEmpty) {
      setState(() {});
      return;
    }
    Navigator.of(context).pop(out);
  }

  Future<void> _pickDate(OrgField f) async {
    final now = DateTime.now();
    final current = DateTime.tryParse(_picked[f.key] ?? '');
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 30),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => _picked[f.key] = DateTime(picked.year, picked.month, picked.day).toIso8601String());
  }

  Widget _field(OrgField f) {
    final error = _errors[f.key];
    final label = f.required ? '${f.label} *' : f.label;
    switch (f.type) {
      case OrgFieldType.date:
        final date = DateTime.tryParse(_picked[f.key] ?? '');
        return ListTile(
          key: Key('org_field_${f.key}'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: Text(label),
          subtitle: Text(date == null ? t('org_date_none') : formatDate(date, widget.locale),
              style: error == null ? null : TextStyle(color: Theme.of(context).colorScheme.error)),
          trailing: date == null || f.required
              ? null
              : IconButton(tooltip: t('remove'), icon: const Icon(Icons.close), onPressed: () => setState(() => _picked[f.key] = '')),
          onTap: f.locked ? null : () => _pickDate(f),
        );
      case OrgFieldType.choice:
        return Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: DropdownButtonFormField<String>(
            key: Key('org_field_${f.key}'),
            initialValue: f.options.containsKey(_picked[f.key]) ? _picked[f.key] : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: label, errorText: error),
            items: [
              for (final e in f.options.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: f.locked ? null : (v) => setState(() => _picked[f.key] = v ?? ''),
          ),
        );
      default:
        return Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: TextField(
            key: Key('org_field_${f.key}'),
            controller: _text[f.key],
            enabled: !f.locked,
            minLines: f.type == OrgFieldType.multiline ? 3 : 1,
            maxLines: f.type == OrgFieldType.multiline ? 8 : 1,
            keyboardType: switch (f.type) {
              OrgFieldType.money => const TextInputType.numberWithOptions(decimal: true),
              OrgFieldType.number => TextInputType.number,
              OrgFieldType.phone => TextInputType.phone,
              OrgFieldType.multiline => TextInputType.multiline,
              _ => TextInputType.text,
            },
            decoration: InputDecoration(
              labelText: label,
              errorText: error,
              helperText: f.locked ? t('org_amount_locked') : null,
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(Space.md),
            children: [
              for (final f in widget.fields) _field(f),
              const SizedBox(height: Space.lg),
              FilledButton(key: const Key('org_form_save'), onPressed: _save, child: Text(t('save'))),
            ],
          ),
        ),
      );
}

/// Text or null for an empty value.
String? orNull(String? value) => value == null || value.trim().isEmpty ? null : value.trim();
