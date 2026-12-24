import 'package:flutter/material.dart';

import '../reports/accounts_report_screen.dart';
import '../staff/staff_screens.dart';
import '../academic/certificate_screens.dart';
import '../academic/exam_screens.dart';
import '../academic/notice_board_screen.dart';
import '../academic/routine_screen.dart';
import '../clinic/medicine_store_screen.dart';
import '../clinic/prescription_screens.dart';
import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/models/transaction.dart';
import '../../domain/models/org_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../../app/app_theme.dart';
import '../common/ui_kit.dart';
import '../staff/staff_access_screen.dart';
import '../auth/account_screen.dart';
import '../expense/expense_entry_screen.dart';
import '../lms/local_courses_screen.dart';
import '../clinic/ward_screens.dart';
import 'dues_list_screen.dart';
import 'bulk_charge_screen.dart';
import '../academic/calendar_screen.dart';
import '../../domain/models/ward.dart';
import '../pos/inventory_screen.dart';
import '../pos/pos_screen.dart';
import '../product/product_list_screen.dart';
import '../workspace/module_picker_screen.dart';
import '../settings/settings_screen.dart';
import 'appointment_list_screen.dart';
import '../org/org_governance_screens.dart';
import '../org/org_money_screens.dart';
import '../org/org_project_screens.dart';
import 'attendance_screen.dart';
import 'group_list_screen.dart';
import 'people_list_screen.dart';
import 'person_detail_screen.dart';
import 'program_list_screen.dart';

/// Dashboard for schools, coaching and training centres, healthcare
/// institutions, associations and nonprofits. What it shows comes from the
/// workspace's [WorkspaceProfile], so each type sees its own work.
class InstitutionDashboardPage extends StatefulWidget {
  const InstitutionDashboardPage({
    super.key,
    required this.services,
    required this.profile,
    required this.workspace,
    this.locale = AppLocale.bangla,
    this.onLocaleChanged,
    this.clock,
    this.onModulesChanged,
  });

  final AppServices services;
  final BusinessProfile profile;
  final WorkspaceProfile workspace;
  final AppLocale locale;
  final ValueChanged<AppLocale>? onLocaleChanged;

  /// Injectable "now" for tests.
  final DateTime Function()? clock;

  /// Set for a dashboard the owner built from modules; offers a way to
  /// change them and is called after they change.
  final VoidCallback? onModulesChanged;

  @override
  State<InstitutionDashboardPage> createState() => _InstitutionDashboardPageState();
}

class _InstitutionDashboardPageState extends State<InstitutionDashboardPage> {
  late AppLocale _locale = widget.locale;
  bool _loading = true;
  bool _failed = false;
  InstitutionSummary? _summary;
  int _expensesMonth = 0;
  int _donationsMonth = 0;
  int _orgSpendMonth = 0;
  int _committeeNow = 0;
  WardBook _ward = const WardBook();
  List<Collection> _recent = const [];
  Map<String, String> _names = const {};

  String t(String key) => AppText.get(_locale, key);
  PersonKind get _kind => widget.workspace.personKind!;
  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    widget.services.localeChanges.addListener(_onLocale);
    _load();
  }

  @override
  void dispose() {
    widget.services.localeChanges.removeListener(_onLocale);
    super.dispose();
  }

  void _onLocale() {
    if (mounted) setState(() => _locale = widget.services.currentLocale);
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final now = _now();
      final monthStart = DateTime(now.year, now.month);
      final repo = widget.services.institution;
      final summary = await repo.getSummary(day: now, from: monthStart);
      final finance = await widget.services.repository.getFinancialSummary(from: monthStart);
      final collections = await repo.getCollections(from: monthStart);
      final people = await repo.getPeople(includeArchived: true);
      final orgRecords = await widget.services.org.all();
      final thisMonth = orgRecords.where((r) => !r.at.isBefore(monthStart));
      final ward = widget.workspace.has(WorkspaceModule.beds) ? await widget.services.ward() : const WardBook();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _donationsMonth = thisMonth.fold<int>(0, (s, r) => s + r.incomeMinor);
        _orgSpendMonth = thisMonth.fold<int>(0, (s, r) => s + r.spendingMinor);
        _committeeNow = currentCommittee(orgRecords, now).length;
        _ward = ward;
        _expensesMonth = (finance['expenses'] as int?) ?? 0;
        _recent = collections.take(5).toList();
        _names = {for (final p in people) p.id: p.name};
        _loading = false;
      });
    } catch (_) {
      widget.services.diagnostics.record(
        level: 'error',
        category: 'database',
        operation: 'institution_dashboard_load',
        message: 'Institution dashboard data unavailable',
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _customize() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ModulePickerScreen(
          services: widget.services,
          locale: _locale,
          initial: widget.workspace.modules,
        ),
      ),
    );
    if (changed == true) widget.onModulesChanged?.call();
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    await _load();
  }

  Future<void> _collect() async {
    final person = await Navigator.of(context).push<Person>(
      MaterialPageRoute<Person>(
        builder: (_) => PeopleListScreen(
          services: widget.services,
          workspace: widget.workspace,
          locale: _locale,
          pickMode: true,
        ),
      ),
    );
    if (person == null || !mounted) return;
    await _open(PersonDetailScreen(
      services: widget.services,
      workspace: widget.workspace,
      personId: person.id,
      locale: _locale,
      startWithCollection: true,
    ));
  }

  Future<void> _expense() async {
    final record = await Navigator.of(context).push<TransactionRecord>(
      MaterialPageRoute<TransactionRecord>(
        builder: (_) => ExpenseEntryScreen(
          service: SaleEntryService(widget.services.repository, widget.services.diagnostics),
          locale: _locale,
        ),
      ),
    );
    if (record != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('expense_saved'))));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.profile.name),
        actions: [
          if (widget.services.session.isOwner) IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: t('account'),
            onPressed: () => _open(AccountScreen(services: widget.services, locale: _locale)),
          ),
          ...sessionActions(
            context: context,
            services: widget.services,
            locale: _locale,
            openSettings: () => _open(SettingsScreen(
              services: widget.services,
              locale: _locale,
              onLocaleChanged: widget.onLocaleChanged,
            )),
          ),
        ],
      ),
      floatingActionButton: _loading || _failed || !widget.workspace.has(WorkspaceModule.collections)
          ? null
          : FloatingActionButton.extended(
              onPressed: _collect,
              icon: const Icon(Icons.payments_outlined),
              label: Text(t('collect_${_kind.name}')),
            ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _failed
                ? LoadFailure(message: t('dashboard_load_failed'), retryLabel: t('retry'), onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
                      children: [
                        _header(),
                        const SizedBox(height: Space.md),
                        if (widget.services.session.canSeeTotals) _stats(),
                        SectionHeading(t('dashboard_actions')),
                        _actions(),
                        const SizedBox(height: Space.lg),
                        _recentCollections(),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _header() {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('family_${widget.workspace.family.name}'), style: text.labelLarge),
        const SizedBox(height: Space.xs),
        Text(formatDate(_now(), _locale), style: text.bodySmall),
      ],
    );
  }

  Widget _stats() {
    final s = _summary!;
    final w = widget.workspace;
    final tiles = <Widget>[
      if (w.has(WorkspaceModule.people))
        StatTile(
          icon: Icons.people_alt_outlined,
          label: t('people_${_kind.name}'),
          value: formatCount(s.activePeople, _locale),
          onTap: () => _open(PeopleListScreen(services: widget.services, workspace: widget.workspace, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.attendance))
        StatTile(
          icon: Icons.fact_check_outlined,
          label: t('attendance_today'),
          value: s.attendanceMarked == 0
              ? '—'
              : '${formatCount(s.attendancePresent, _locale)}/${formatCount(s.attendanceMarked, _locale)}',
          caption: s.attendanceMarked == 0 ? t('attendance_not_taken') : t('attendance_present_of_marked'),
        ),
      if (w.has(WorkspaceModule.appointments))
        StatTile(
          icon: Icons.event_available_outlined,
          label: t('appointments_today'),
          value: formatCount(s.appointmentsToday, _locale),
          caption: t('appointments_pending_count')
              .replaceFirst('{count}', formatCount(s.appointmentsPending, _locale)),
        ),
      if (w.has(WorkspaceModule.beds))
        StatTile(
          key: const Key('dashboard_beds'),
          icon: Icons.bed_outlined,
          label: t('ward_occupied'),
          value: _ward.activeBeds == 0
              ? '—'
              : '${formatCount(_ward.occupied, _locale)}/${formatCount(_ward.activeBeds, _locale)}',
          caption: _ward.activeBeds == 0
              ? t('ward_not_set')
              : t('ward_free_count').replaceFirst('{count}', formatCount(_ward.activeBeds - _ward.occupied, _locale)),
          onTap: () => _open(BedBoardScreen(services: widget.services, workspace: widget.workspace, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.groups))
        StatTile(
          icon: Icons.groups_outlined,
          label: t('groups_${_kind.name}'),
          value: formatCount(s.groups, _locale),
        ),
      if (w.has(WorkspaceModule.collections))
        StatTile(
          icon: Icons.savings_outlined,
          label: t('collected_this_month'),
          value: formatMoney(s.collectedMinor, _locale),
          emphasis: true,
        ),
      if (w.has(WorkspaceModule.collections))
        StatTile(
          icon: Icons.pending_actions_outlined,
          label: t('outstanding_${_kind.name}'),
          value: formatMoney(s.outstandingMinor, _locale),
          caption: s.outstandingMinor > 0 ? null : t('nothing_outstanding'),
          valueColor: s.outstandingMinor > 0 ? StatusColors.of(context).attention : null,
          onTap: () => _open(DuesListScreen(services: widget.services, workspace: widget.workspace, locale: _locale, clock: widget.clock)),
        ),
      if (w.has(WorkspaceModule.donations) || w.has(WorkspaceModule.events))
        StatTile(
          icon: Icons.volunteer_activism_outlined,
          label: t(w.has(WorkspaceModule.donations) ? 'org_raised_this_month' : 'org_event_fees_this_month'),
          value: formatMoney(_donationsMonth, _locale),
          emphasis: !w.has(WorkspaceModule.collections),
        ),
      if (w.has(WorkspaceModule.committee))
        StatTile(
          icon: Icons.how_to_reg_outlined,
          label: t('committee_current'),
          value: t('committee_posts_count').replaceFirst('{count}', formatCount(_committeeNow, _locale)),
        ),
      if (w.has(WorkspaceModule.expenses))
        StatTile(
          icon: Icons.receipt_long_outlined,
          label: t('expenses_this_month'),
          value: formatMoney(_expensesMonth + _orgSpendMonth, _locale),
        ),
    ];
    return ResponsiveGrid(children: tiles);
  }

  Widget _actions() {
    final w = widget.workspace;
    final actions = <Widget>[
      if (w.has(WorkspaceModule.sales))
        ActionTile(
          icon: Icons.point_of_sale,
          label: t('pos'),
          onTap: () => _open(PosScreen(services: widget.services, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.products))
        ActionTile(
          icon: Icons.inventory_2_outlined,
          label: t('products'),
          onTap: () => _open(ProductListScreen(services: widget.services, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.products))
        ActionTile(
          icon: Icons.warehouse_outlined,
          label: t('inventory'),
          onTap: () => _open(InventoryScreen(services: widget.services, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.people))
        ActionTile(
          icon: Icons.badge_outlined,
          label: t('people_${_kind.name}'),
          onTap: () => _open(PeopleListScreen(services: widget.services, workspace: w, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.onlineCourses))
        ActionTile(
          icon: Icons.cast_for_education_outlined,
          key: const Key('open_lms'),
          label: t('lms_title'),
          onTap: () => _open(LocalCoursesScreen(services: widget.services, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.programs))
        ActionTile(
          icon: Icons.menu_book_outlined,
          label: t('programs'),
          onTap: () => _open(ProgramListScreen(services: widget.services, workspace: w, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.attendance))
        ActionTile(
          icon: Icons.fact_check_outlined,
          label: t('take_attendance'),
          onTap: () => _open(AttendanceScreen(services: widget.services, workspace: w, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.appointments))
        ActionTile(
          icon: Icons.event_note_outlined,
          label: t('appointments'),
          onTap: () => _open(AppointmentListScreen(services: widget.services, workspace: w, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.groups))
        ActionTile(
          icon: Icons.groups_outlined,
          label: t('groups_${_kind.name}'),
          onTap: () => _open(GroupListScreen(services: widget.services, workspace: w, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.collections))
        ActionTile(icon: Icons.payments_outlined, label: t('collect_${_kind.name}'), onTap: _collect),
      if (w.has(WorkspaceModule.prescriptions))
        ActionTile(
          icon: Icons.receipt_long_outlined,
          label: t('prescriptions'),
          onTap: () => _open(PrescriptionListScreen(services: widget.services, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.medicineStore))
        ActionTile(
          icon: Icons.medication_outlined,
          label: t('medicine_store'),
          onTap: () => _open(MedicineStoreScreen(services: widget.services, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.notices))
        ActionTile(
          icon: Icons.campaign_outlined,
          label: t('notices'),
          onTap: () => _open(NoticeBoardScreen(services: widget.services, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.routine))
        ActionTile(
          icon: Icons.schedule_outlined,
          label: t('class_routine'),
          onTap: () => _open(RoutineScreen(services: widget.services, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.exams))
        ActionTile(
          icon: Icons.assignment_outlined,
          label: t('exams_results'),
          onTap: () => _open(ExamListScreen(services: widget.services, locale: _locale)),
        ),
      if (w.has(WorkspaceModule.certificates))
        ActionTile(
          icon: Icons.workspace_premium_outlined,
          label: t('certificates'),
          onTap: () => _open(CertificateListScreen(services: widget.services, locale: _locale)),
        ),
      for (final (module, screen) in <(WorkspaceModule, Widget Function())>[
        (WorkspaceModule.donations, () => DonationsScreen(services: widget.services, locale: _locale)),
        (WorkspaceModule.projects, () => ProjectsScreen(services: widget.services, locale: _locale)),
        (WorkspaceModule.beneficiaries, () => BeneficiariesScreen(services: widget.services, locale: _locale)),
        (WorkspaceModule.committee, () => CommitteeScreen(services: widget.services, locale: _locale)),
        (WorkspaceModule.meetings, () => MeetingsScreen(services: widget.services, locale: _locale)),
        (WorkspaceModule.elections, () => ElectionsScreen(services: widget.services, locale: _locale)),
        (WorkspaceModule.events, () => EventsScreen(services: widget.services, locale: _locale)),
        (WorkspaceModule.beds, () => BedBoardScreen(services: widget.services, workspace: widget.workspace, locale: _locale)),
        (WorkspaceModule.ambulance, () => AmbulanceScreen(services: widget.services, workspace: widget.workspace, locale: _locale)),
      ])
        if (w.has(module))
          ActionTile(
            key: Key('open_module_${module.name}'),
            icon: moduleIcon(module),
            label: t('module_${module.name}'),
            onTap: () => _open(screen()),
          ),
      if (w.has(WorkspaceModule.routine) ||
          w.has(WorkspaceModule.notices) ||
          w.has(WorkspaceModule.appointments) ||
          w.has(WorkspaceModule.meetings) ||
          w.has(WorkspaceModule.events))
        ActionTile(
          key: const Key('open_calendar'),
          icon: Icons.calendar_month_outlined,
          label: t('calendar_title'),
          onTap: () => _open(InstitutionCalendarScreen(services: widget.services, workspace: widget.workspace, locale: _locale, clock: widget.clock)),
        ),
      if (w.has(WorkspaceModule.collections) && widget.services.session.canEdit)
        ActionTile(
          key: const Key('open_bulk_charge'),
          icon: Icons.playlist_add_check_outlined,
          label: t('bulk_charge_tile'),
          onTap: () => _open(BulkChargeScreen(services: widget.services, workspace: widget.workspace, locale: _locale, clock: widget.clock)),
        ),
      if (w.has(WorkspaceModule.expenses))
        ActionTile(icon: Icons.receipt_long_outlined, label: t('new_expense'), onTap: _expense),
      if (w.has(WorkspaceModule.staff))
        ActionTile(
          icon: Icons.engineering_outlined,
          label: t('staff'),
          onTap: () => _open(StaffListScreen(services: widget.services, locale: _locale)),
        ),
      if (widget.services.session.canSeeReports &&
          (w.has(WorkspaceModule.expenses) || w.has(WorkspaceModule.collections) || w.has(WorkspaceModule.sales)))
        ActionTile(
          icon: Icons.insights_outlined,
          label: t('accounts_report'),
          onTap: () => _open(AccountsReportScreen(services: widget.services, locale: _locale)),
        ),
      if (widget.onModulesChanged != null && widget.services.session.isOwner)
        ActionTile(icon: Icons.dashboard_customize_outlined, label: t('modules_customize'), onTap: _customize),
    ];
    return ResponsiveGrid(minTileWidth: 104, children: actions);
  }

  Widget _recentCollections() {
    if (!widget.workspace.has(WorkspaceModule.collections)) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('recent_collections'), style: text.titleMedium),
        const SizedBox(height: Space.sm),
        if (_recent.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Text(t('no_collections_yet'), style: text.bodyMedium),
          )
        else
          for (final c in _recent)
            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text(_names[c.personId] ?? t('unknown_person')),
                subtitle: Text('${c.purpose} · ${formatDate(c.createdAt, _locale)}'),
                trailing: Text(formatMoney(c.amountMinor, _locale), style: text.titleSmall),
              ),
            ),
      ],
    );
  }
}
