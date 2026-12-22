import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import 'people_list_screen.dart';

/// Fee-based courses and programs (for example a two-year Community
/// Paramedic course) with their fee plans and admitted students.
class ProgramListScreen extends StatefulWidget {
  const ProgramListScreen({
    super.key,
    required this.services,
    required this.workspace,
    this.locale = AppLocale.bangla,
    this.pickMode = false,
  });

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;

  /// Returns the tapped program instead of opening its students.
  final bool pickMode;

  @override
  State<ProgramListScreen> createState() => _ProgramListScreenState();
}

class _ProgramListScreenState extends State<ProgramListScreen> {
  List<Program> _programs = const [];
  Map<String, int> _counts = const {};
  bool _loading = true;
  bool _failed = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final repo = widget.services.institution;
      final programs = await repo.getPrograms();
      final people = await repo.getPeople();
      final counts = <String, int>{};
      for (final p in people) {
        if (p.programId != null) counts[p.programId!] = (counts[p.programId!] ?? 0) + 1;
      }
      if (!mounted) return;
      setState(() {
        _programs = programs;
        _counts = counts;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _add() async {
    final created = await Navigator.of(context).push<Program>(
      MaterialPageRoute<Program>(
        builder: (_) => ProgramFormScreen(services: widget.services, locale: widget.locale),
      ),
    );
    if (created != null) await _load();
  }

  String _plan(Program p) => t('program_plan')
      .replaceFirst('{months}', formatCount(p.durationMonths, widget.locale))
      .replaceFirst('{total}', formatMoney(p.totalFeeMinor, widget.locale))
      .replaceFirst('{count}', formatCount(p.installments, widget.locale));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.pickMode ? t('choose_program') : t('programs'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(t('add_program')),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _failed
                ? LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load)
                : _programs.isEmpty
                    ? EmptyState(
                        icon: Icons.menu_book_outlined,
                        title: t('no_programs'),
                        message: t('no_programs_hint'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: _programs.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final p = _programs[index];
                          return ListTile(
                            leading: const Icon(Icons.menu_book_outlined),
                            title: Text(p.name),
                            subtitle: Text(
                              '${_plan(p)}\n${t('people_count_student').replaceFirst('{count}', formatCount(_counts[p.id] ?? 0, widget.locale))}',
                            ),
                            isThreeLine: true,
                            trailing: widget.pickMode ? null : const Icon(Icons.chevron_right),
                            onTap: () async {
                              if (widget.pickMode) {
                                Navigator.of(context).pop(p);
                                return;
                              }
                              await Navigator.of(context).push(MaterialPageRoute<void>(
                                builder: (_) => PeopleListScreen(
                                  services: widget.services,
                                  workspace: widget.workspace,
                                  locale: widget.locale,
                                  programId: p.id,
                                  title: p.name,
                                ),
                              ));
                              await _load();
                            },
                          );
                        },
                      ),
      ),
    );
  }
}

/// Defines a program and its fee plan.
class ProgramFormScreen extends StatefulWidget {
  const ProgramFormScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<ProgramFormScreen> createState() => _ProgramFormScreenState();
}

class _ProgramFormScreenState extends State<ProgramFormScreen> {
  final _name = TextEditingController();
  final _months = TextEditingController(text: '12');
  final _admission = TextEditingController(text: '0');
  final _courseFee = TextEditingController();
  final _installments = TextEditingController(text: '12');
  final _note = TextEditingController();
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _months, _admission, _courseFee, _installments]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _months, _admission, _courseFee, _installments, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _money(TextEditingController c) {
    try {
      return takaToMinor(c.text.isEmpty ? '0' : c.text);
    } on FormatException {
      return null;
    }
  }

  int? _whole(TextEditingController c, {int min = 1, int max = 120}) {
    final value = int.tryParse(toLatinDigits(c.text.trim()));
    if (value == null || value < min || value > max) return null;
    return value;
  }

  Program? get _draft {
    final name = _name.text.trim();
    final months = _whole(_months);
    final installments = _whole(_installments);
    final admission = _money(_admission);
    final fee = _money(_courseFee);
    if (name.isEmpty || months == null || installments == null || admission == null || fee == null) {
      return null;
    }
    if (installments > months) return null;
    return Program(
      id: newLocalId('program'),
      name: name,
      durationMonths: months,
      courseFeeMinor: fee,
      installments: installments,
      admissionFeeMinor: admission,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    );
  }

  Future<void> _save() async {
    final program = _draft;
    if (program == null || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.services.institution.saveProgram(program);
      if (mounted) Navigator.of(context).pop(program);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final preview = draft == null ? null : feeSchedule(draft, DateTime.now());
    final installmentsInvalid = _installments.text.isNotEmpty &&
        _months.text.isNotEmpty &&
        (_whole(_installments) == null ||
            (_whole(_months) != null && (_whole(_installments) ?? 0) > _whole(_months)!));
    return Scaffold(
      appBar: AppBar(title: Text(t('add_program'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: '${t('program_name')} *', border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _months,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: t('program_duration_months'),
                errorText: _months.text.isNotEmpty && _whole(_months) == null ? t('number_invalid') : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _admission,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: t('program_admission_fee'),
                errorText: _money(_admission) == null ? t('amount_invalid') : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _courseFee,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: '${t('program_course_fee')} *',
                errorText: _courseFee.text.isNotEmpty && _money(_courseFee) == null ? t('amount_invalid') : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _installments,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: t('program_installments'),
                errorText: installmentsInvalid ? t('installments_invalid') : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _note,
              decoration: InputDecoration(labelText: t('note'), border: const OutlineInputBorder()),
            ),
            if (preview != null && preview.isNotEmpty) ...[
              const SizedBox(height: Space.lg),
              Text(t('fee_schedule_preview'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: Space.sm),
              for (final item in preview.take(4))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.number == 0
                      ? t('admission_fee')
                      : t('installment_n').replaceFirst('{n}', formatCount(item.number, widget.locale))),
                  subtitle: Text(formatDate(item.dueAt, widget.locale)),
                  trailing: Text(formatMoney(item.amountMinor, widget.locale)),
                ),
              if (preview.length > 4)
                Text(t('more_installments').replaceFirst('{count}', formatCount(preview.length - 4, widget.locale))),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: draft == null || _saving ? null : _save,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
