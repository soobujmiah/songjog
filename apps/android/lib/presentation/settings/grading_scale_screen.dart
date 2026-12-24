import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/grading_scale.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// The institution's own marks-to-grade table: from what percent each
/// letter starts, and its grade point. Results and marksheets use it.
class GradingScaleScreen extends StatefulWidget {
  const GradingScaleScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<GradingScaleScreen> createState() => _GradingScaleScreenState();
}

class _Row {
  _Row(GradeBand b)
      : min = TextEditingController(text: _num(b.minPercent)),
        letter = TextEditingController(text: b.letter),
        point = TextEditingController(text: _num(b.point));

  final TextEditingController min;
  final TextEditingController letter;
  final TextEditingController point;

  static String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
}

class _GradingScaleScreenState extends State<GradingScaleScreen> {
  List<_Row>? _rows;
  GradingScale _before = GradingScale.standard;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final scale = await widget.services.gradingScale();
    if (!mounted) return;
    setState(() {
      _before = scale;
      _rows = [for (final b in scale.bands) _Row(b)];
    });
  }

  String _describe(GradingScale s) => [for (final b in s.bands) '${b.letter} ${_Row._num(b.minPercent)}%'].join(', ');

  double? _read(TextEditingController c) => double.tryParse(toLatinDigits(c.text.trim()));

  Future<void> _save() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final bands = <GradeBand>[];
    for (final r in _rows!) {
      final min = _read(r.min);
      final point = _read(r.point);
      final letter = r.letter.text.trim();
      if (min == null || min < 0 || min > 100 || point == null || point < 0 || letter.isEmpty) {
        setState(() => _error = t('grading_row_invalid'));
        return;
      }
      bands.add(GradeBand(min, letter, point));
    }
    bands.sort((a, b) => b.minPercent.compareTo(a.minPercent));
    for (var i = 1; i < bands.length; i++) {
      if (bands[i].minPercent == bands[i - 1].minPercent) {
        setState(() => _error = t('grading_same_start'));
        return;
      }
    }
    if (bands.isEmpty) {
      setState(() => _error = t('grading_need_one'));
      return;
    }
    final scale = GradingScale(bands);
    await widget.services.saveGradingScale(scale);
    await widget.services.changes.edited('grading_scale', 'grading_scale',
        label: t('grading_title'), before: {'grading_title': _describe(_before)}, after: {'grading_title': _describe(scale)});
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('grading_saved'))));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('grading_title')),
        actions: [
          TextButton(
            key: const Key('grading_standard'),
            onPressed: () => setState(() => _rows = [for (final b in GradingScale.standard.bands) _Row(b)]),
            child: Text(t('grading_standard')),
          ),
        ],
      ),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  Text(t('grading_hint'), style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: Space.md),
                  Row(children: [
                    Expanded(flex: 3, child: Text(t('grading_from'), style: Theme.of(context).textTheme.labelLarge)),
                    const SizedBox(width: Space.sm),
                    Expanded(flex: 3, child: Text(t('grading_letter'), style: Theme.of(context).textTheme.labelLarge)),
                    const SizedBox(width: Space.sm),
                    Expanded(flex: 3, child: Text(t('grading_point'), style: Theme.of(context).textTheme.labelLarge)),
                    const SizedBox(width: 48),
                  ]),
                  for (var i = 0; i < rows.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.sm),
                      child: Row(children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            key: Key('grading_min_$i'),
                            controller: rows[i].min,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(suffixText: '%', isDense: true),
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          flex: 3,
                          child: TextField(key: Key('grading_letter_$i'), controller: rows[i].letter, decoration: const InputDecoration(isDense: true)),
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            key: Key('grading_point_$i'),
                            controller: rows[i].point,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(isDense: true),
                          ),
                        ),
                        IconButton(
                          tooltip: t('lms_remove'),
                          icon: const Icon(Icons.close),
                          onPressed: rows.length < 2 ? null : () => setState(() => rows.removeAt(i)),
                        ),
                      ]),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('grading_add'),
                      onPressed: () => setState(() => rows.add(_Row(const GradeBand(0, '', 0)))),
                      icon: const Icon(Icons.add),
                      label: Text(t('grading_add')),
                    ),
                  ),
                  Text(t('grading_fail_note'), style: Theme.of(context).textTheme.bodySmall),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.sm),
                      child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ),
                  const SizedBox(height: Space.lg),
                  FilledButton(
                    key: const Key('grading_save'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                    onPressed: _save,
                    child: Text(t('save')),
                  ),
                ],
              ),
            ),
    );
  }
}
