import 'package:flutter/material.dart';

import '../../domain/models/change_entry.dart';

import '../../app/app_services.dart';
import '../../data/institution/institution_repository.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../../application/google/google_calendar.dart';
import '../../domain/models/doctors.dart';
import '../clinic/doctors_screen.dart';
import '../common/document_kit.dart';
import '../common/ui_kit.dart';
import '../documents/clinical_documents.dart';
import '../lms/lesson_media.dart';
import 'people_list_screen.dart';

/// Opens the new-appointment form for [person]. Returns true when saved.
Future<bool> showAppointmentForm({
  required BuildContext context,
  required AppServices services,
  required AppLocale locale,
  required Person person,
  DateTime? day,
  Appointment? existing,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AppointmentForm(services: services, locale: locale, person: person, day: day, existing: existing),
  );
  return saved ?? false;
}

/// One day's appointments (healthcare workspaces).
class AppointmentListScreen extends StatefulWidget {
  const AppointmentListScreen({
    super.key,
    required this.services,
    required this.workspace,
    this.locale = AppLocale.bangla,
    this.initialDay,
  });

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;
  final DateTime? initialDay;

  @override
  State<AppointmentListScreen> createState() => _AppointmentListScreenState();
}

class _AppointmentListScreenState extends State<AppointmentListScreen> {
  late DateTime _day = dayOf(widget.initialDay ?? DateTime.now());
  List<Appointment> _appointments = const [];
  Map<String, String> _names = const {};
  DoctorBook _doctors = const DoctorBook();
  String? _doctorFilter;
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
      final list = await repo.getAppointments(from: _day, to: _day.add(const Duration(days: 1)));
      final people = await repo.getPeople(includeArchived: true);
      final doctors = await widget.services.doctors();
      if (!mounted) return;
      setState(() {
        _doctors = doctors;
        _appointments = [...list]..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
        _names = {for (final p in people) p.id: p.name};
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

  void _shift(int days) {
    _day = dayOf(_day.add(Duration(days: days)));
    _load();
  }

  Future<void> _add() async {
    final person = await Navigator.of(context).push<Person>(
      MaterialPageRoute<Person>(
        builder: (_) => PeopleListScreen(
          services: widget.services,
          workspace: widget.workspace,
          locale: widget.locale,
          pickMode: true,
        ),
      ),
    );
    if (person == null || !mounted) return;
    final saved = await showAppointmentForm(
      context: context,
      services: widget.services,
      locale: widget.locale,
      person: person,
      day: _day,
    );
    if (saved) await _load();
  }

  Future<void> _setStatus(Appointment appointment, AppointmentStatus status) async {
    await widget.services.institution.saveAppointment(appointment.withStatus(status));
    await widget.services.changes.edited(
      'appointment',
      appointment.id,
      label: _names[appointment.personId],
      before: {'appointment_status': t('appointment_${appointment.status.name}')},
      after: {'appointment_status': t('appointment_${status.name}')},
    );
    await _load();
  }

  Future<void> _reschedule(Appointment appointment) async {
    final person = await widget.services.institution.getPerson(appointment.personId);
    if (person == null || !mounted) return;
    final saved = await showAppointmentForm(
      context: context,
      services: widget.services,
      locale: widget.locale,
      person: person,
      existing: appointment,
    );
    if (saved) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('appointments')),
        actions: [
          IconButton(
            key: const Key('open_doctors'),
            tooltip: t('doctors_title'),
            icon: const Icon(Icons.medical_services_outlined),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => DoctorsScreen(services: widget.services, locale: widget.locale),
              ));
              await _load();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(t('new_appointment')),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
              child: Row(
                children: [
                  IconButton(
                    tooltip: t('previous_day'),
                    onPressed: () => _shift(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      formatDate(_day, widget.locale),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: t('next_day'),
                    onPressed: () => _shift(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            if (_doctors.doctors.any((d) => d.sitsOn(_day)))
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Space.md),
                  children: [
                    ChoiceChip(
                      label: Text(t('doctor_all')),
                      selected: _doctorFilter == null,
                      onSelected: (_) => setState(() => _doctorFilter = null),
                    ),
                    for (final d in _doctors.doctors.where((d) => d.sitsOn(_day)))
                      Padding(
                        padding: const EdgeInsets.only(left: Space.xs),
                        child: ChoiceChip(
                          key: Key('doctor_filter_${d.id}'),
                          label: Text(d.name),
                          selected: _doctorFilter == d.id,
                          onSelected: (_) => setState(() => _doctorFilter = d.id),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Future<void> _token(Appointment a, int serial) async {
    final doctor = _doctors.forAppointment(a.id);
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t('token_print'),
        filename: 'token_${safeFilename(a.id)}',
        pageSize: (_) => TokenSlipPage.size,
        build: (doc) => TokenSlipPage(
          doc: doc,
          serial: serial,
          patient: _names[a.personId] ?? t('unknown_person'),
          at: a.scheduledAt,
          doctor: doctor == null ? null : [doctor.name, if (doctor.specialty != null) doctor.specialty!].join(', '),
          feeMinor: doctor?.feeMinor,
        ),
      ),
    ));
  }

  Future<void> _toCalendar(Appointment a) async {
    final messenger = ScaffoldMessenger.of(context);
    final profile = await widget.services.repository.getProfile();
    final name = _names[a.personId] ?? t('unknown_person');
    final opened = await LessonMedia.openLink(googleCalendarLink(
      title: '${t('appointment_calendar_title')}: $name',
      start: a.scheduledAt,
      details: [if (profile != null) profile.name, if (a.note != null) a.note!].join('\n'),
      location: profile?.address,
    ));
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(t('page_link_failed'))));
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) return LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load);
    if (_appointments.isEmpty) {
      return EmptyState(icon: Icons.event_busy_outlined, title: t('no_appointments'));
    }
    final serials = dailySerials([for (final a in _appointments) (a.id, a.scheduledAt)], _doctors);
    final shown = _doctorFilter == null ? _appointments : [for (final a in _appointments) if (_doctors.assigned[a.id] == _doctorFilter) a];
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: shown.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final a = shown[index];
        final doctor = _doctors.forAppointment(a.id);
        return ListTile(
          key: Key('appointment_${a.id}'),
          leading: CircleAvatar(child: Text(formatCount(serials[a.id] ?? 0, widget.locale))),
          title: Text(_names[a.personId] ?? t('unknown_person')),
          subtitle: Text([
            formatTime(a.scheduledAt, widget.locale),
            t('appointment_${a.status.name}'),
            if (doctor != null) doctor.name,
            if (a.note != null && a.note!.isNotEmpty) a.note!,
          ].join(' · ')),
          trailing: a.status == AppointmentStatus.scheduled
              ? PopupMenuButton<String>(
                  tooltip: t('update_status'),
                  onSelected: (value) => switch (value) {
                    'token' => _token(a, serials[a.id] ?? 0),
                    'reschedule' => _reschedule(a),
                    'calendar' => _toCalendar(a),
                    _ => _setStatus(a, AppointmentStatus.values.byName(value)),
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'token', child: Text(t('token_print'))),
                    PopupMenuItem(value: 'reschedule', child: Text(t('appointment_reschedule'))),
                    PopupMenuItem(value: 'calendar', child: Text(t('google_calendar_add'))),
                    for (final s in [
                      AppointmentStatus.completed,
                      AppointmentStatus.missed,
                      AppointmentStatus.cancelled,
                    ])
                      PopupMenuItem(value: s.name, child: Text(t('mark_${s.name}'))),
                  ],
                )
              : null,
        );
      },
    );
  }
}

class _AppointmentForm extends StatefulWidget {
  const _AppointmentForm({required this.services, required this.locale, required this.person, this.day, this.existing});

  final AppServices services;
  final AppLocale locale;
  final Person person;
  final DateTime? day;
  final Appointment? existing;

  @override
  State<_AppointmentForm> createState() => _AppointmentFormState();
}

class _AppointmentFormState extends State<_AppointmentForm> {
  late DateTime _day = dayOf(widget.existing?.scheduledAt ?? widget.day ?? DateTime.now());
  late TimeOfDay _time = widget.existing == null
      ? const TimeOfDay(hour: 10, minute: 0)
      : TimeOfDay.fromDateTime(widget.existing!.scheduledAt);
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  bool _saving = false;
  DoctorBook _doctors = const DoctorBook();
  String? _doctorId;

  @override
  void initState() {
    super.initState();
    widget.services.doctors().then((book) {
      if (!mounted) return;
      setState(() {
        _doctors = book;
        _doctorId = widget.existing == null ? null : book.assigned[widget.existing!.id];
      });
    });
  }

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  DateTime get _at => DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final appointment = Appointment(
        id: widget.existing?.id ?? newLocalId('appointment'),
        personId: widget.person.id,
        scheduledAt: _at,
        status: AppointmentStatus.scheduled,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      );
      await widget.services.institution.saveAppointment(appointment);
      final book = await widget.services.doctors();
      if (book.assigned[appointment.id] != _doctorId) await widget.services.saveDoctors(book.assign(appointment.id, _doctorId));
      Map<String, String> fields(Appointment a) => snapshot({
            'appointment_time': '${formatDate(a.scheduledAt, widget.locale)} ${formatTime(a.scheduledAt, widget.locale)}',
            'note': a.note,
          });
      final old = widget.existing;
      if (old == null) {
        await widget.services.changes.added('appointment', appointment.id, label: widget.person.name, fields: fields(appointment));
      } else {
        await widget.services.changes.edited('appointment', appointment.id,
            label: widget.person.name, before: fields(old), after: fields(appointment));
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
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
            Text(t(widget.existing == null ? 'new_appointment' : 'appointment_reschedule'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Space.xs),
            Text(widget.person.name),
            const SizedBox(height: Space.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final today = dayOf(DateTime.now());
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _day.isBefore(today) ? today : _day,
                        firstDate: today,
                        lastDate: DateTime(today.year + 1, today.month, today.day),
                      );
                      if (picked != null) setState(() => _day = dayOf(picked));
                    },
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(formatDate(_day, widget.locale)),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showTimePicker(context: context, initialTime: _time);
                      if (picked != null) setState(() => _time = picked);
                    },
                    icon: const Icon(Icons.schedule_outlined),
                    label: Text(formatTime(_at, widget.locale)),
                  ),
                ),
              ],
            ),
            if (_doctors.doctors.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              DropdownButtonFormField<String?>(
                key: const Key('appointment_doctor'),
                initialValue: _doctorId,
                isExpanded: true,
                decoration: InputDecoration(labelText: t('appointment_doctor'), border: const OutlineInputBorder()),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(t('appointment_no_doctor'))),
                  for (final d in _doctors.doctors)
                    DropdownMenuItem<String?>(
                      value: d.id,
                      child: Text(
                        [d.name, if (d.specialty != null) d.specialty!, if (!d.sitsOn(_day)) t('doctor_not_today')].join(' · '),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _doctorId = v),
              ),
            ],
            const SizedBox(height: Space.md),
            TextField(
              controller: _note,
              decoration: InputDecoration(labelText: t('note'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            FilledButton(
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
