import 'package:flutter/material.dart';

import '../../domain/models/change_entry.dart';
import 'package:flutter/services.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../application/staff/staff_service.dart';
import '../../domain/models/staff.dart';
import '../../domain/models/transaction.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../documents/receipt_documents.dart';

String _digits(AppLocale locale, String text) => locale == AppLocale.bangla ? toBanglaDigits(text) : text;

String _monthLabel(AppLocale locale, DateTime month) =>
    '${AppText.get(locale, 'month_${month.month}')} ${_digits(locale, '${month.year}')}';

String _dayLabel(AppLocale locale, DateTime day) =>
    '${_digits(locale, '${day.day}')} ${AppText.get(locale, 'month_${day.month}')} ${_digits(locale, '${day.year}')}';

int? _parseMinor(String text) {
  final latin = toLatinDigits(text.trim());
  if (latin.isEmpty) return null;
  try {
    return takaToMinor(latin);
  } on FormatException {
    return null;
  }
}

/// Everyone who works here, with a way to add staff and mark attendance.
class StaffListScreen extends StatefulWidget {
  const StaffListScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<StaffListScreen> createState() => _StaffListScreenState();
}

class _StaffListScreenState extends State<StaffListScreen> {
  late Future<List<StaffMember>> _staff = widget.services.staff.getStaff(includeInactive: true);

  String t(String key) => AppText.get(widget.locale, key);

  void _reload() {
    setState(() {
      _staff = widget.services.staff.getStaff(includeInactive: true);
    });
  }

  Future<void> _add() async {
    final saved = await showModalBottomSheet<StaffMember>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StaffForm(locale: widget.locale),
    );
    if (saved == null) return;
    await widget.services.staff.saveStaff(saved);
    await widget.services.changes.added('staff', saved.id, label: saved.name, fields: staffSnapshot(saved));
    _reload();
  }

  Future<void> _open(StaffMember member) async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => StaffDetailScreen(services: widget.services, staffId: member.id, locale: widget.locale),
    ));
    _reload();
  }

  Future<void> _attendance() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => StaffAttendanceScreen(services: widget.services, locale: widget.locale),
    ));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('staff')),
        actions: [
          IconButton(tooltip: t('staff_attendance'), onPressed: _attendance, icon: const Icon(Icons.fact_check_outlined)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1),
        label: Text(t('staff_add')),
      ),
      body: SafeArea(
        child: FutureBuilder<List<StaffMember>>(
          future: _staff,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final staff = snapshot.data ?? const <StaffMember>[];
            if (staff.isEmpty) {
              return EmptyState(icon: Icons.engineering_outlined, title: t('staff_empty'), message: t('staff_empty_hint'));
            }
            return ListView.separated(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: staff.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final member = staff[index];
                final details = [
                  if (member.position != null && member.position!.isNotEmpty) member.position!,
                  if (member.monthlySalaryMinor > 0) formatMoney(member.monthlySalaryMinor, widget.locale),
                  if (!member.active) t('staff_inactive'),
                ].join(' · ');
                return ListTile(
                  leading: CircleAvatar(child: Text(member.name.characters.first)),
                  title: Text(member.name),
                  subtitle: details.isEmpty ? null : Text(details),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(member),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// A staff member's fields for the change log.
Map<String, String> staffSnapshot(StaffMember m) => snapshot({
      'staff_name': m.name,
      'staff_position': m.position,
      'phone': m.phone,
      'staff_monthly_salary': minorToTaka(m.monthlySalaryMinor),
    });

/// Add or edit a staff member.
class StaffForm extends StatefulWidget {
  const StaffForm({super.key, required this.locale, this.existing});

  final AppLocale locale;
  final StaffMember? existing;

  @override
  State<StaffForm> createState() => _StaffFormState();
}

class _StaffFormState extends State<StaffForm> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');
  late final _position = TextEditingController(text: widget.existing?.position ?? '');
  late final _salary = TextEditingController(
    text: widget.existing == null || widget.existing!.monthlySalaryMinor == 0
        ? ''
        : minorToTaka(widget.existing!.monthlySalaryMinor),
  );
  late bool _active = widget.existing?.active ?? true;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _salary]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _position.dispose();
    _salary.dispose();
    super.dispose();
  }

  bool get _salaryValid => _salary.text.trim().isEmpty || (_parseMinor(_salary.text) ?? -1) >= 0;

  bool get _valid => _name.text.trim().isNotEmpty && _salaryValid;

  void _save() {
    final existing = widget.existing;
    final salary = _salary.text.trim().isEmpty ? 0 : _parseMinor(_salary.text)!;
    final phone = _phone.text.trim();
    final position = _position.text.trim();
    final member = existing == null
        ? StaffMember(
            id: 'staff-${DateTime.now().microsecondsSinceEpoch}',
            name: _name.text.trim(),
            phone: phone.isEmpty ? null : phone,
            position: position.isEmpty ? null : position,
            joinedOn: DateTime.now(),
            monthlySalaryMinor: salary,
          )
        : StaffMember(
            id: existing.id,
            name: _name.text.trim(),
            phone: phone.isEmpty ? null : phone,
            position: position.isEmpty ? null : position,
            joinedOn: existing.joinedOn,
            monthlySalaryMinor: salary,
            active: _active,
          );
    Navigator.of(context).pop(member);
  }

  @override
  Widget build(BuildContext context) {
    final numberFormatters = [FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯.]'))];
    return Padding(
      padding: EdgeInsets.only(
        left: Space.md,
        right: Space.md,
        bottom: MediaQuery.viewInsetsOf(context).bottom + Space.md,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.existing == null ? t('staff_add') : t('staff_edit'),
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Space.md),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: t('staff_name'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _position,
              decoration: InputDecoration(
                labelText: t('staff_position'),
                helperText: t('staff_position_hint'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: t('phone'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _salary,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: numberFormatters,
              decoration: InputDecoration(
                labelText: t('staff_monthly_salary'),
                errorText: _salaryValid ? null : t('amount_invalid'),
                border: const OutlineInputBorder(),
              ),
            ),
            if (widget.existing != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (value) => setState(() {
                  _active = value;
                }),
                title: Text(t('staff_active')),
              ),
            const SizedBox(height: Space.md),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _valid ? _save : null,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// One staff member: this month's attendance and pay, and their payments.
class StaffDetailScreen extends StatefulWidget {
  const StaffDetailScreen({
    super.key,
    required this.services,
    required this.staffId,
    this.locale = AppLocale.bangla,
    this.now,
  });

  final AppServices services;
  final String staffId;
  final AppLocale locale;
  final DateTime? now;

  @override
  State<StaffDetailScreen> createState() => _StaffDetailScreenState();
}

class _StaffDetailScreenState extends State<StaffDetailScreen> {
  late DateTime _month = DateTime((widget.now ?? DateTime.now()).year, (widget.now ?? DateTime.now()).month);
  late Future<_DetailData?> _data = _load();

  String t(String key) => AppText.get(widget.locale, key);

  Future<_DetailData?> _load() async {
    final member = await widget.services.staff.getStaffMember(widget.staffId);
    if (member == null) return null;
    final service = widget.services.staffService;
    return _DetailData(member, await service.month(member, _month), await service.payments(member.id));
  }

  void _reload() {
    setState(() {
      _data = _load();
    });
  }

  void _shiftMonth(int months) {
    setState(() {
      _month = DateTime(_month.year, _month.month + months);
      _data = _load();
    });
  }

  Future<void> _edit(StaffMember member) async {
    final saved = await showModalBottomSheet<StaffMember>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StaffForm(locale: widget.locale, existing: member),
    );
    if (saved == null) return;
    await widget.services.staff.saveStaff(saved);
    await widget.services.changes.edited('staff', saved.id,
        label: saved.name, before: staffSnapshot(member), after: staffSnapshot(saved));
    _reload();
  }

  Future<void> _pay(StaffMember member, StaffMonth month, StaffPaymentKind kind) async {
    final suggested = kind == StaffPaymentKind.salary ? month.remainingMinor : 0;
    final result = await showModalBottomSheet<({int amount, PaymentMethod? method})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PaymentForm(
        locale: widget.locale,
        title: '${t('staff_pay_${kind.name}')} · ${_monthLabel(widget.locale, _month)}',
        suggestedMinor: suggested,
      ),
    );
    if (result == null) return;
    final record = await widget.services.staffService.pay(
      member: member,
      month: _month,
      kind: kind,
      amountMinor: result.amount,
      method: result.method,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t('staff_payment_saved')),
      action: SnackBarAction(
        label: t('pay_slip'),
        onPressed: () => openGeneralReceipt(
          context,
          services: widget.services,
          locale: widget.locale,
          id: record.id,
          at: record.createdAt,
          title: t('pay_slip'),
          party: member.name,
          purpose: '${t('staff_pay_${kind.name}')} · ${_monthLabel(widget.locale, _month)}',
          method: record.paymentMethod == null ? t('cash') : t(record.paymentMethod!.name),
          amountMinor: result.amount,
          outgoing: true,
          details: [if (member.position != null) (t('staff_position'), member.position!)],
        ),
      ),
    ));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DetailData?>(
      future: _data,
      builder: (context, snapshot) {
        final data = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: Text(data?.member.name ?? t('staff')),
            actions: [
              if (data != null)
                IconButton(tooltip: t('staff_edit'), onPressed: () => _edit(data.member), icon: const Icon(Icons.edit_outlined)),
            ],
          ),
          body: SafeArea(
            child: snapshot.connectionState != ConnectionState.done
                ? const Center(child: CircularProgressIndicator())
                : data == null
                    ? EmptyState(icon: Icons.person_off_outlined, title: t('staff_not_found'))
                    : _body(data),
          ),
        );
      },
    );
  }

  Widget _body(_DetailData data) {
    final month = data.month;
    final text = Theme.of(context).textTheme;
    final present = (month.attendance[StaffAttendanceStatus.present] ?? 0) +
        (month.attendance[StaffAttendanceStatus.halfDay] ?? 0);
    return ListView(
      padding: const EdgeInsets.all(Space.md),
      children: [
        Row(
          children: [
            IconButton(tooltip: t('report_previous'), onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_left)),
            Expanded(
              child: Text(_monthLabel(widget.locale, _month), textAlign: TextAlign.center, style: text.titleLarge),
            ),
            IconButton(tooltip: t('report_next'), onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_right)),
          ],
        ),
        const SizedBox(height: Space.sm),
        ResponsiveGrid(
          children: [
            StatTile(
              icon: Icons.payments_outlined,
              label: t('staff_monthly_salary'),
              value: month.salaryMinor > 0 ? formatMoney(month.salaryMinor, widget.locale) : t('staff_salary_unset'),
            ),
            StatTile(
              icon: Icons.pending_actions_outlined,
              label: t('staff_remaining'),
              value: formatMoney(month.remainingMinor, widget.locale),
              emphasis: month.remainingMinor > 0,
            ),
            StatTile(
              icon: Icons.check_circle_outline,
              label: t('staff_paid_this_month'),
              value: formatMoney(month.paidSalaryMinor + month.advanceMinor + month.bonusMinor, widget.locale),
            ),
            StatTile(
              icon: Icons.fact_check_outlined,
              label: t('staff_days_present'),
              value: _digits(widget.locale, '$present'),
              caption: [
                if ((month.attendance[StaffAttendanceStatus.absent] ?? 0) > 0)
                  '${t('staff_status_absent')} ${_digits(widget.locale, '${month.attendance[StaffAttendanceStatus.absent]}')}',
                if ((month.attendance[StaffAttendanceStatus.leave] ?? 0) > 0)
                  '${t('staff_status_leave')} ${_digits(widget.locale, '${month.attendance[StaffAttendanceStatus.leave]}')}',
              ].join(' · '),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            FilledButton.icon(
              onPressed: () => _pay(data.member, month, StaffPaymentKind.salary),
              icon: const Icon(Icons.payments_outlined),
              label: Text(t('staff_pay_salary')),
            ),
            OutlinedButton.icon(
              onPressed: () => _pay(data.member, month, StaffPaymentKind.advance),
              icon: const Icon(Icons.fast_forward_outlined),
              label: Text(t('staff_pay_advance')),
            ),
            OutlinedButton.icon(
              onPressed: () => _pay(data.member, month, StaffPaymentKind.bonus),
              icon: const Icon(Icons.card_giftcard_outlined),
              label: Text(t('staff_pay_bonus')),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        Text(t('staff_payments'), style: text.titleMedium),
        const SizedBox(height: Space.sm),
        if (data.payments.isEmpty)
          Text(t('staff_no_payments'), style: text.bodyMedium)
        else
          for (final payment in data.payments)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.receipt_outlined),
              title: Text('${t('staff_pay_${payment.kind.name}')} · ${_monthLabel(widget.locale, payment.month)}'),
              subtitle: Text(_dayLabel(widget.locale, payment.paidAt)),
              trailing: Text(formatMoney(payment.amountMinor, widget.locale), style: text.labelLarge),
            ),
      ],
    );
  }
}

class _DetailData {
  const _DetailData(this.member, this.month, this.payments);

  final StaffMember member;
  final StaffMonth month;
  final List<StaffPayment> payments;
}

class _PaymentForm extends StatefulWidget {
  const _PaymentForm({required this.locale, required this.title, required this.suggestedMinor});

  final AppLocale locale;
  final String title;
  final int suggestedMinor;

  @override
  State<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends State<_PaymentForm> {
  late final _amount = TextEditingController(
    text: widget.suggestedMinor > 0 ? minorToTaka(widget.suggestedMinor) : '',
  );
  PaymentMethod? _method = PaymentMethod.cash;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _minor {
    final value = _parseMinor(_amount.text);
    return value == null || value <= 0 ? null : value;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: Space.md,
        right: Space.md,
        bottom: MediaQuery.viewInsetsOf(context).bottom + Space.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: Space.md),
          TextField(
            key: const Key('staff_payment_amount'),
            controller: _amount,
            autofocus: widget.suggestedMinor == 0,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯.]'))],
            decoration: InputDecoration(labelText: t('amount'), border: const OutlineInputBorder()),
          ),
          const SizedBox(height: Space.md),
          DropdownButtonFormField<PaymentMethod?>(
            initialValue: _method,
            decoration: InputDecoration(labelText: t('payment_method'), border: const OutlineInputBorder()),
            items: [
              for (final method in PaymentMethod.values)
                DropdownMenuItem<PaymentMethod?>(value: method, child: Text(t(method.name))),
            ],
            onChanged: (value) => setState(() {
              _method = value;
            }),
          ),
          const SizedBox(height: Space.md),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
            onPressed: _minor == null ? null : () => Navigator.of(context).pop((amount: _minor!, method: _method)),
            child: Text(t('save')),
          ),
        ],
      ),
    );
  }
}

/// Mark everyone's attendance for one day.
class StaffAttendanceScreen extends StatefulWidget {
  const StaffAttendanceScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.now});

  final AppServices services;
  final AppLocale locale;
  final DateTime? now;

  @override
  State<StaffAttendanceScreen> createState() => _StaffAttendanceScreenState();
}

class _StaffAttendanceScreenState extends State<StaffAttendanceScreen> {
  late DateTime _day = () {
    final now = widget.now ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }();
  late Future<(List<StaffMember>, Map<String, StaffAttendanceStatus>)> _data = _load();

  String t(String key) => AppText.get(widget.locale, key);

  Future<(List<StaffMember>, Map<String, StaffAttendanceStatus>)> _load() async {
    final staff = await widget.services.staff.getStaff();
    final marks = await widget.services.staff.getAttendance(from: _day, to: _day.add(const Duration(days: 1)));
    return (staff, {for (final mark in marks) mark.staffId: mark.status});
  }

  void _shiftDay(int days) {
    setState(() {
      _day = DateTime(_day.year, _day.month, _day.day + days);
      _data = _load();
    });
  }

  Future<void> _mark(StaffMember member, StaffAttendanceStatus status) async {
    await widget.services.staff.markAttendance(StaffAttendance(staffId: member.id, day: _day, status: status));
    setState(() {
      _data = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.now ?? DateTime.now();
    final isToday = _day.year == today.year && _day.month == today.month && _day.day == today.day;
    return Scaffold(
      appBar: AppBar(title: Text(t('staff_attendance'))),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(Space.sm),
              child: Row(
                children: [
                  IconButton(tooltip: t('day_previous'), onPressed: () => _shiftDay(-1), icon: const Icon(Icons.chevron_left)),
                  Expanded(
                    child: Text(
                      _dayLabel(widget.locale, _day),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: t('day_next'),
                    onPressed: isToday ? null : () => _shiftDay(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<(List<StaffMember>, Map<String, StaffAttendanceStatus>)>(
                future: _data,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final (staff, marks) = snapshot.data!;
                  if (staff.isEmpty) {
                    return EmptyState(icon: Icons.engineering_outlined, title: t('staff_empty'));
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                    itemCount: staff.length,
                    separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
                    itemBuilder: (context, index) {
                      final member = staff[index];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(Space.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(member.name, style: Theme.of(context).textTheme.titleSmall),
                              const SizedBox(height: Space.xs),
                              Wrap(
                                spacing: Space.xs,
                                runSpacing: Space.xs,
                                children: [
                                  for (final status in StaffAttendanceStatus.values)
                                    ChoiceChip(
                                      key: ValueKey('${member.id}-${status.name}'),
                                      label: Text(t('staff_status_${status.name}')),
                                      selected: marks[member.id] == status,
                                      onSelected: (_) => _mark(member, status),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
