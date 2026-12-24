import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/member/member_pass_builder.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/class_setup.dart';
import '../../domain/models/fee_heads.dart';
import '../../domain/models/person_extra.dart';
import '../../domain/models/standing_discount.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../../domain/models/change_entry.dart';
import '../common/change_history_screen.dart';
import '../common/document_kit.dart';
import '../common/document_output.dart';
import '../documents/member_card.dart';
import '../documents/receipt_documents.dart';
import '../settings/document_style_screen.dart';
import '../documents/person_documents.dart';
import '../documents/statement_documents.dart';
import '../lms/lesson_media.dart';
import 'people_list_screen.dart';
import '../common/ui_kit.dart';
import 'appointment_list_screen.dart';
import 'program_list_screen.dart';

/// One person's profile and account: what was charged, what was collected,
/// and the balance. Entries are append-only; a mistake is fixed with a
/// correcting entry, so history is never lost.
class PersonDetailScreen extends StatefulWidget {
  const PersonDetailScreen({
    super.key,
    required this.services,
    required this.workspace,
    required this.personId,
    this.locale = AppLocale.bangla,
    this.startWithCollection = false,
  });

  final AppServices services;
  final WorkspaceProfile workspace;
  final String personId;
  final AppLocale locale;

  /// Opens the "collect payment" sheet as soon as the person loads.
  final bool startWithCollection;

  @override
  State<PersonDetailScreen> createState() => _PersonDetailScreenState();
}

class _LedgerRow {
  const _LedgerRow({
    required this.at,
    required this.title,
    required this.amountMinor,
    required this.isCollection,
    this.collection,
  });

  final DateTime at;
  final Collection? collection;
  final String title;
  final int amountMinor;
  final bool isCollection;
}

class _PersonDetailScreenState extends State<PersonDetailScreen> {
  Person? _person;
  PersonLedger? _ledger;
  String? _groupName;
  Program? _program;
  bool _loading = true;
  bool _failed = false;
  bool _autoOpened = false;

  String t(String key) => AppText.get(widget.locale, key);
  PersonKind get _kind => widget.workspace.personKind!;
  bool get _money => widget.workspace.has(WorkspaceModule.collections);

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
      final person = await repo.getPerson(widget.personId);
      final ledger = await repo.getLedger(widget.personId);
      String? groupName;
      if (person?.groupId != null) {
        final groups = await repo.getGroups();
        for (final g in groups) {
          if (g.id == person!.groupId) groupName = g.name;
        }
      }
      Program? program;
      if (person?.programId != null) {
        for (final p in await repo.getPrograms(includeInactive: true)) {
          if (p.id == person!.programId) program = p;
        }
      }
      final photo = await widget.services.personPhoto(widget.personId);
      final extra = await widget.services.personExtra(widget.personId);
      final discount = (await widget.services.discounts()).of(widget.personId);
      if (!mounted) return;
      setState(() {
        _extra = extra;
        _discount = discount;
        _person = person;
        _ledger = ledger;
        _groupName = groupName;
        _program = program;
        _photo = photo;
        _loading = false;
      });
      if (widget.startWithCollection && !_autoOpened && person != null && person.active) {
        _autoOpened = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _entry(collection: true));
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _entry({required bool collection}) async {
    final heads = await widget.services.feeHeads(_kind, widget.locale);
    final prices = await widget.services.feePrices();
    final ledger = _ledger;
    final now = DateTime.now();
    final dues = ledger == null
        ? const <String, int>{}
        : duesByHead(
            [for (final c in ledger.charges) if (c.dueAt == null || !c.dueAt!.isAfter(now)) (c.purpose, c.amountMinor)],
            [for (final c in ledger.collections) (c.purpose, c.amountMinor)],
          );
    if (!mounted) return;
    final result = await showModalBottomSheet<_EntryResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EntrySheet(
        locale: widget.locale,
        kind: _kind,
        collection: collection,
        heads: heads,
        prices: prices,
        dues: collection ? dues : const {},
      ),
    );
    if (result == null || !mounted) return;
    final repo = widget.services.institution;
    Collection? saved;
    try {
      if (collection) {
        saved = Collection(
          id: newLocalId('collection'),
          personId: widget.personId,
          amountMinor: result.amountMinor,
          purpose: result.purpose,
          method: result.method,
          createdAt: DateTime.now(),
        );
        await repo.addCollection(saved);
      } else {
        await repo.addCharge(Charge(
          id: newLocalId('charge'),
          personId: widget.personId,
          amountMinor: result.amountMinor,
          purpose: result.purpose,
          createdAt: DateTime.now(),
        ));
      }
      if (!mounted) return;
      final receiptFor = saved;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t(collection ? 'collection_saved' : 'charge_saved')),
          action: receiptFor == null
              ? null
              : SnackBarAction(label: t('receipt'), onPressed: () => _receipt(receiptFor)),
        ),
      );
      await _load();
    } catch (_) {
      widget.services.diagnostics.record(
        level: 'error',
        category: 'database',
        operation: collection ? 'collection_save' : 'charge_save',
        message: 'Ledger entry could not be saved',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  Future<void> _receipt(Collection collection) async {
    final person = _person;
    if (person == null) return;
    final collections = _ledger?.collections ?? const <Collection>[];
    final newest = collections.every((c) => !c.createdAt.isAfter(collection.createdAt));
    await openMoneyReceipt(
      context,
      services: widget.services,
      locale: widget.locale,
      collection: collection,
      person: person,
      details: [
        if (person.identifier != null) (t('identifier_${_kind.name}'), person.identifier!),
        if (_groupName != null) (t('group_${_kind.name}'), _groupName!),
        if (_program != null) (t('program'), _program!.name),
        if (person.guardianName != null) (t('guardian_${_kind.name}'), person.guardianName!),
      ],
      // The balance is only true "after this payment" for the newest one.
      balanceAfterMinor: newest ? _ledger?.dueNowMinor(DateTime.now()) : null,
    );
  }

  Uint8List? _photo;
  Map<String, String> _extra = const {};
  StandingDiscount? _discount;

  String _discountText(StandingDiscount d) => d.percent != null
      ? t('discount_percent_value').replaceFirst('{label}', d.label).replaceFirst('{percent}', formatCount(d.percent!, widget.locale))
      : t('discount_amount_value').replaceFirst('{label}', d.label).replaceFirst('{amount}', formatMoney(d.amountMinor!, widget.locale));

  Future<void> _editDiscount() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final result = await showDialog<(StandingDiscount?,)>(
      context: context,
      builder: (_) => _DiscountDialog(locale: widget.locale, existing: _discount),
    );
    if (result == null) return;
    final next = result.$1;
    await widget.services.saveDiscounts((await widget.services.discounts()).set(widget.personId, next));
    await widget.services.changes.edited('person', widget.personId,
        label: _person?.name,
        before: {'discount_title': _discount == null ? '' : _discountText(_discount!)},
        after: {'discount_title': next == null ? '' : _discountText(next)});
    await _load();
  }

  /// Every fee and payment of this person on one printable page, with the
  /// running balance.
  Future<void> _feeBook() async {
    final person = _person!;
    final ledger = _ledger!;
    final lines = [
      for (final c in ledger.charges) (c.createdAt, c.purpose, c.amountMinor, 0),
      for (final c in ledger.collections) (c.createdAt, c.purpose, 0, c.amountMinor),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    var running = 0;
    final rows = <List<String>>[];
    for (final (at, purpose, charged, paid) in lines) {
      running += charged - paid;
      rows.add([
        formatDate(at, widget.locale),
        purpose,
        charged == 0 ? '' : formatMoney(charged, widget.locale),
        paid == 0 ? '' : formatMoney(paid, widget.locale),
        formatMoney(running, widget.locale),
      ]);
    }
    final kind = _kind.name;
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t('fee_book_$kind'),
        filename: 'fee_book_${safeFilename(person.id)}',
        build: (doc) => StatementPage(
          doc: doc,
          title: t('fee_book_$kind'),
          facts: [
            (t('person_name'), person.name),
            if (person.identifier != null) (t('identifier_$kind'), person.identifier!),
            if (_groupName != null) (t('group_$kind'), _groupName!),
            if (person.guardianName != null) (t('guardian_$kind'), person.guardianName!),
            if (person.phone != null) (t('phone'), person.phone!),
            if (_discount != null) (t('discount_title'), _discountText(_discount!)),
            (t('donor_statement_issued'), formatDate(DateTime.now(), widget.locale)),
          ],
          headers: [t('cert_date'), t('discharge_item'), t('fee_book_charged'), t('fee_book_paid'), t('fee_book_balance')],
          flex: const [3, 6, 3, 3, 3],
          numeric: const {2, 3, 4},
          rows: rows,
          total: (t('fee_book_total_due'), formatMoney(ledger.balanceMinor, widget.locale)),
          signatures: const ['receipt_received_by'],
        ),
      ),
    ));
  }

  List<String> get _extraFields => personExtraFields[_kind]!;

  Future<void> _editExtra() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final saved = await Navigator.of(context).push<Map<String, String>>(MaterialPageRoute<Map<String, String>>(
      builder: (_) => _ExtraForm(locale: widget.locale, fields: _extraFields, initial: _extra, title: _person?.name ?? ''),
    ));
    if (saved == null) return;
    await widget.services.savePersonExtra(widget.personId, saved);
    await widget.services.changes.edited('person', widget.personId,
        label: _person?.name, before: {for (final f in _extraFields) f: _extra[f] ?? ''}, after: {for (final f in _extraFields) f: saved[f] ?? ''});
    await _load();
  }

  Future<void> _profilePage() async {
    final person = _person!;
    final kind = _kind.name;
    final rows = <(String, String)>[
      (t('person_name'), person.name),
      if (person.identifier != null) (t('identifier_$kind'), person.identifier!),
      if (_groupName != null) (t('group_$kind'), _groupName!),
      if (_program != null) (t('program'), _program!.name),
      if (person.guardianName != null) (t('guardian_$kind'), person.guardianName!),
      if (person.phone != null) (t('phone'), person.phone!),
      if (_discount != null) (t('discount_title'), _discountText(_discount!)),
      for (final f in _extraFields)
        if (_extra[f] != null) (t(f), _extra[f]!),
      (t('id_card_since_$kind'), formatDate(person.createdAt, widget.locale)),
    ];
    final photo = _photo;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t('profile_page_$kind'),
        filename: 'profile',
        build: (doc) => PersonProfilePage(
          doc: doc,
          title: doc.t('profile_page_$kind'),
          rows: rows,
          photo: photo,
          signatures: [doc.t('profile_sign_$kind'), doc.t('head_signature')],
        ),
      ),
    ));
  }

  Future<void> _pickPhoto() async {
    final messenger = ScaffoldMessenger.of(context);
    final bytes = await LogoFiles.pick();
    if (bytes == null) return;
    try {
      final photo = await shrinkLogo(bytes, maxSide: 320);
      await widget.services.savePersonPhoto(widget.personId, photo);
      await widget.services.changes.edited('person', widget.personId,
          label: _person?.name, before: {'person_photo': _photo == null ? '—' : t('person_photo_old')}, after: {'person_photo': t('person_photo_new')});
      if (mounted) setState(() => _photo = photo);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('document_logo_failed'))));
    }
  }

  Future<void> _idCard() async {
    final person = _person!;
    String? group;
    if (person.groupId != null) {
      for (final g in await widget.services.institution.getGroups()) {
        if (g.id == person.groupId) group = g.name;
      }
    }
    final photo = await widget.services.personPhoto(person.id);
    if (!mounted) return;
    final kind = _kind.name;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t('id_card_$kind'),
        filename: 'id_card',
        pageSize: (_) => memberCardSize,
        build: (doc) => MemberCardPage(
          doc: doc,
          person: person,
          title: doc.t('id_card_$kind'),
          numberLabel: doc.t('identifier_$kind'),
          sinceLabel: doc.t('id_card_since_$kind'),
          photo: photo,
          extra: [
            if (group != null) (doc.t('group_$kind'), group),
            if (person.guardianName != null && _kind != PersonKind.member) (doc.t('guardian_$kind'), person.guardianName!),
            if (_extra['extra_blood_group'] != null) (doc.t('extra_blood_group'), _extra['extra_blood_group']!),
          ],
        ),
      ),
    ));
  }

  Future<void> _admit() async {
    final program = await Navigator.of(context).push<Program>(
      MaterialPageRoute<Program>(
        builder: (_) => ProgramListScreen(
          services: widget.services,
          workspace: widget.workspace,
          locale: widget.locale,
          pickMode: true,
        ),
      ),
    );
    if (program == null || !mounted) return;
    final seats = (await widget.services.classSetup()).programSeats[program.id];
    if (seats != null) {
      final taken = (await widget.services.institution.getPeople())
          .where((p) => p.programId == program.id && p.id != widget.personId)
          .length;
      if (seatsFull(seats, taken)) {
        if (!mounted) return;
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t('seats_full')),
            content: Text(t('seats_full_confirm')
                .replaceFirst('{taken}', formatCount(taken, widget.locale))
                .replaceFirst('{seats}', formatCount(seats, widget.locale))),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('seats_add_anyway'))),
            ],
          ),
        );
        if (go != true) return;
      }
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('admit_confirm_title').replaceFirst('{program}', program.name)),
        content: Text(t('admit_confirm_message')
            .replaceFirst('{total}', formatMoney(program.totalFeeMinor, widget.locale))
            .replaceFirst('{count}', formatCount(program.installments, widget.locale))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('admit'))),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.services.institution.admitToProgram(
        widget.personId,
        program,
        DateTime.now(),
        describe: (item, count) => item.number == 0
            ? '${program.name} · ${t('admission_fee')}'
            : '${program.name} · ${t('installment_of').replaceFirst('{n}', formatCount(item.number, widget.locale)).replaceFirst('{count}', formatCount(count, widget.locale))}',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('admitted'))));
      await _load();
    } catch (_) {
      widget.services.diagnostics.record(
        level: 'error',
        category: 'database',
        operation: 'program_admit',
        message: 'Program admission could not be saved',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  Future<void> _edit() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    final person = _person;
    if (person == null) return;
    final saved = await Navigator.of(context).push<Person>(MaterialPageRoute<Person>(
      builder: (_) => PersonFormScreen(
        services: widget.services,
        workspace: widget.workspace,
        locale: widget.locale,
        existing: person,
      ),
    ));
    if (saved != null) await _load();
  }

  Future<void> _toggleArchive() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    final person = _person;
    if (person == null) return;
    if (person.active) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('archive_confirm_title')),
          content: Text(t('archive_confirm_message')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('archive'))),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await widget.services.institution.setPersonActive(person.id, !person.active);
    await widget.services.changes.action(
      'person',
      person.id,
      person.active ? ChangeAction.archived : ChangeAction.restored,
      label: person.name,
    );
    await _load();
  }

  /// Opens the phone's messages app with a polite reminder; the owner sends it.
  Future<void> _remind(Person person, int balance) async {
    final messenger = ScaffoldMessenger.of(context);
    final org = (await widget.services.repository.getProfile())?.name ?? '';
    final body = t('dues_remind_text')
        .replaceFirst('{org}', org)
        .replaceFirst('{name}', person.name)
        .replaceFirst('{amount}', formatMoney(balance, widget.locale));
    final phone = toLatinDigits(person.phone!).replaceAll(RegExp(r'[^0-9+]'), '');
    final opened = await LessonMedia.openLink(Uri.parse('sms:$phone?body=${Uri.encodeComponent(body)}'));
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(t('page_link_failed'))));
  }

  /// Sends this person their own copy of what the organization shares with
  /// them, as a file they open in their own Songjog app.
  Future<void> _sharePass() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('member_pass_send')),
        content: Text(t('member_pass_send_body_${_kind.name}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(key: const Key('member_pass_send_yes'), onPressed: () => Navigator.pop(ctx, true), child: Text(t('member_pass_send_go'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final pass = await buildMemberPass(widget.services, _person!.id);
      if (pass == null) return;
      final path = await DocumentOutput.save(
        'songjog-pass-${toLatinDigits(_person!.identifier ?? _person!.id).replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}.songjog',
        Uint8List.fromList(utf8.encode(pass.encode())),
      );
      final shared = await widget.services.shareService.shareFile(path: path, mimeType: 'application/json', title: t('member_pass_send'));
      if (!shared) messenger.showSnackBar(SnackBar(content: Text(t('share_failed'))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('document_failed'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_person?.name ?? t('people_${_kind.name}')),
        actions: [
          if (_person != null) ...[
            if (widget.services.session.canEdit) IconButton(
              key: const Key('person_edit'),
              tooltip: t('edit_details'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: _edit,
            ),
            IconButton(
              key: const Key('person_card'),
              tooltip: t('id_card_${_kind.name}'),
              icon: const Icon(Icons.badge_outlined),
              onPressed: _idCard,
            ),
            IconButton(
              key: const Key('person_share_pass'),
              tooltip: t('member_pass_send'),
              icon: const Icon(Icons.send_to_mobile_outlined),
              onPressed: _sharePass,
            ),
            IconButton(
              key: const Key('person_history'),
              tooltip: t('change_history'),
              icon: const Icon(Icons.history),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ChangeHistoryScreen(
                  services: widget.services,
                  locale: widget.locale,
                  entity: 'person',
                  entityId: _person!.id,
                  title: _person!.name,
                ),
              )),
            ),
          ],
          if (_person != null)
            IconButton(
              tooltip: _person!.active ? t('archive') : t('restore'),
              icon: Icon(_person!.active ? Icons.archive_outlined : Icons.unarchive_outlined),
              onPressed: _toggleArchive,
            ),
        ],
      ),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) {
      return LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load);
    }
    final person = _person;
    if (person == null) {
      return EmptyState(icon: Icons.person_off_outlined, title: t('person_not_found'));
    }
    final ledger = _ledger!;
    final text = Theme.of(context).textTheme;
    final info = <(String, String)>[
      if (person.identifier != null) (t('identifier_${_kind.name}'), person.identifier!),
      if (_program != null) (t('program'), _program!.name),
      if (_groupName != null) (t('group_${_kind.name}'), _groupName!),
      if (person.phone != null) (t('phone'), person.phone!),
      if (person.guardianName != null) (t('guardian_${_kind.name}'), person.guardianName!),
      for (final f in _extraFields)
        if (_extra[f] != null) (t(f), _extra[f]!),
      if (person.note != null) (t('note'), person.note!),
      (t('added_on'), formatDate(person.createdAt, widget.locale)),
    ];
    final rows = <_LedgerRow>[
      for (final c in ledger.charges)
        _LedgerRow(at: c.dueAt ?? c.createdAt, title: c.purpose, amountMinor: c.amountMinor, isCollection: false),
      for (final c in ledger.collections)
        _LedgerRow(at: c.createdAt, title: c.purpose, amountMinor: c.amountMinor, isCollection: true, collection: c),
    ]..sort((a, b) => b.at.compareTo(a.at));
    final now = DateTime.now();
    final balance = ledger.dueNowMinor(now);
    final upcoming = ledger.upcomingMinor(now);

    return ListView(
      padding: const EdgeInsets.all(Space.md),
      children: [
        if (!person.active)
          Card(
            child: ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: Text(t('archived_notice')),
            ),
          ),
        Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              children: [
                Row(children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundImage: _photo == null ? null : MemoryImage(_photo!),
                    child: _photo == null ? Text(person.name.isEmpty ? '?' : person.name.characters.first, style: text.titleLarge) : null,
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(child: Text(person.name, style: text.titleMedium)),
                  if (widget.services.session.canEdit)
                    TextButton.icon(
                      key: const Key('person_photo'),
                      onPressed: _pickPhoto,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: Text(_photo == null ? t('person_photo_add') : t('person_photo_change')),
                    ),
                ]),
                const Divider(height: Space.lg),
                for (final (label, value) in info)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: Text(label, style: text.labelLarge)),
                        Expanded(flex: 3, child: Text(value)),
                      ],
                    ),
                  ),
                const SizedBox(height: Space.sm),
                Wrap(spacing: Space.sm, runSpacing: Space.xs, children: [
                  if (widget.services.session.canEdit)
                    OutlinedButton.icon(
                      key: const Key('person_more_info'),
                      onPressed: _editExtra,
                      icon: const Icon(Icons.edit_note_outlined),
                      label: Text(t('person_more_info')),
                    ),
                  if (widget.services.session.canEdit && _money)
                    OutlinedButton.icon(
                      key: const Key('person_discount'),
                      onPressed: _editDiscount,
                      icon: const Icon(Icons.percent),
                      label: Text(t('discount_title')),
                    ),
                  if (_money)
                    OutlinedButton.icon(
                      key: const Key('person_fee_book'),
                      onPressed: _feeBook,
                      icon: const Icon(Icons.menu_book_outlined),
                      label: Text(t('fee_book_${_kind.name}')),
                    ),
                  OutlinedButton.icon(
                    key: const Key('person_profile_page'),
                    onPressed: _profilePage,
                    icon: const Icon(Icons.description_outlined),
                    label: Text(t('profile_page_${_kind.name}')),
                  ),
                ]),
              ],
            ),
          ),
        ),
        if (_money) ...[
          const SizedBox(height: Space.md),
          ResponsiveGrid(children: [
            StatTile(
              icon: Icons.pending_actions_outlined,
              label: balance >= 0 ? t('balance_due') : t('balance_advance'),
              value: formatMoney(balance.abs(), widget.locale),
              emphasis: balance > 0,
            ),
            StatTile(
              icon: Icons.savings_outlined,
              label: t('total_collected'),
              value: formatMoney(ledger.collectedMinor, widget.locale),
            ),
            if (upcoming > 0)
              StatTile(
                icon: Icons.event_repeat_outlined,
                label: t('upcoming_installments'),
                value: formatMoney(upcoming, widget.locale),
              ),
          ]),
          if (person.active && balance > 0 && (person.phone ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            OutlinedButton.icon(
              key: const Key('person_remind'),
              onPressed: () => _remind(person, balance),
              icon: const Icon(Icons.sms_outlined),
              label: Text(t('dues_remind')),
            ),
          ],
          if (person.active) ...[
            const SizedBox(height: Space.md),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                    onPressed: () => _entry(collection: true),
                    icon: const Icon(Icons.payments_outlined),
                    label: Text(t('collect_${_kind.name}')),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                    onPressed: () => _entry(collection: false),
                    icon: const Icon(Icons.add_card_outlined),
                    label: Text(t('add_charge_${_kind.name}')),
                  ),
                ),
              ],
            ),
          ],
        ],
        if (widget.workspace.has(WorkspaceModule.programs) && person.active && _program == null) ...[
          const SizedBox(height: Space.sm),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
            onPressed: _admit,
            icon: const Icon(Icons.how_to_reg_outlined),
            label: Text(t('admit_to_program')),
          ),
        ],
        if (widget.workspace.has(WorkspaceModule.appointments) && person.active) ...[
          const SizedBox(height: Space.sm),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
            onPressed: () async {
              await showAppointmentForm(
                context: context,
                services: widget.services,
                locale: widget.locale,
                person: person,
              );
            },
            icon: const Icon(Icons.event_outlined),
            label: Text(t('new_appointment')),
          ),
        ],
        if (_money) ...[
          const SizedBox(height: Space.lg),
          Text(t('account_history'), style: text.titleMedium),
          const SizedBox(height: Space.sm),
          if (rows.isEmpty)
            Text(t('no_ledger_entries'))
          else
            for (final row in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(row.isCollection ? Icons.south_west : Icons.north_east),
                title: Text(row.title),
                subtitle: Text(
                  '${t(row.isCollection ? 'entry_collection' : 'entry_charge')} · ${formatDate(row.at, widget.locale)}',
                ),
                trailing: row.collection == null
                    ? Text(formatMoney(row.amountMinor, widget.locale), style: text.titleSmall)
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(formatMoney(row.amountMinor, widget.locale), style: text.titleSmall),
                          const SizedBox(width: Space.sm),
                          Icon(Icons.receipt_long_outlined, size: 20, semanticLabel: t('receipt')),
                        ],
                      ),
                onTap: row.collection == null ? null : () => _receipt(row.collection!),
              ),
          const SizedBox(height: Space.sm),
          Text(t('ledger_correction_hint'), style: text.bodySmall),
        ],
      ],
    );
  }
}

class _EntryResult {
  const _EntryResult(this.amountMinor, this.purpose, this.method);

  final int amountMinor;
  final String purpose;
  final CollectionMethod method;
}

class _EntrySheet extends StatefulWidget {
  const _EntrySheet({
    required this.locale,
    required this.kind,
    required this.collection,
    this.heads = const [],
    this.dues = const {},
    this.prices = const {},
  });

  /// Fixed amounts for some heads; picking one fills in the amount.
  final Map<String, int> prices;

  final AppLocale locale;
  final PersonKind kind;
  final bool collection;

  /// The organization's heads, such as admission or exam fee.
  final List<String> heads;

  /// What is still owed under each head, offered first when taking money.
  final Map<String, int> dues;

  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  final _amount = TextEditingController();
  late final TextEditingController _purpose;
  CollectionMethod _method = CollectionMethod.cash;
  bool _correction = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _purpose = TextEditingController(
      text: widget.dues.isNotEmpty
          ? widget.dues.keys.first
          : (widget.heads.isNotEmpty ? widget.heads.first : t('default_purpose_${widget.kind.name}')),
    );
    if (widget.dues.isNotEmpty) _amount.text = minorToTaka(widget.dues.values.first);
    _amount.addListener(() => setState(() {}));
    _purpose.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _purpose.dispose();
    super.dispose();
  }

  int? get _parsed {
    try {
      final value = takaToMinor(_amount.text);
      return value > 0 ? value : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = _parsed;
    final valid = amount != null && _purpose.text.trim().isNotEmpty;
    final title = widget.collection ? t('collect_${widget.kind.name}') : t('add_charge_${widget.kind.name}');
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
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Space.md),
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: t('amount'),
                prefixText: widget.locale == AppLocale.bangla ? '৳ ' : 'BDT ',
                errorText: _amount.text.isNotEmpty && amount == null ? t('amount_invalid') : null,
                border: const OutlineInputBorder(),
              ),
            ),
            if (widget.dues.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              Text(t('entry_from_dues'), style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: Space.xs),
              Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
                for (final e in widget.dues.entries.take(6))
                  ActionChip(
                    key: Key('entry_due_${e.key}'),
                    avatar: const Icon(Icons.pending_actions_outlined, size: 18),
                    label: Text('${e.key} · ${formatMoney(e.value, widget.locale)}'),
                    onPressed: () => setState(() {
                      _purpose.text = e.key;
                      _amount.text = minorToTaka(e.value);
                    }),
                  ),
              ]),
            ],
            const SizedBox(height: Space.md),
            Text(t('entry_head'), style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: Space.xs),
            Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
              for (final h in widget.heads)
                ChoiceChip(
                  key: Key('entry_head_$h'),
                  label: Text(widget.prices[h] == null ? h : '$h · ${formatMoney(widget.prices[h]!, widget.locale)}'),
                  selected: _purpose.text.trim() == h,
                  onSelected: (_) => setState(() {
                    _purpose.text = h;
                    if (widget.prices[h] != null) _amount.text = minorToTaka(widget.prices[h]!);
                  }),
                ),
            ]),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('entry_purpose'),
              controller: _purpose,
              decoration: InputDecoration(labelText: t('purpose'), helperText: t('entry_purpose_hint'), border: const OutlineInputBorder()),
            ),
            if (widget.collection) ...[
              const SizedBox(height: Space.md),
              DropdownButtonFormField<CollectionMethod>(
                initialValue: _method,
                decoration: InputDecoration(labelText: t('payment_method'), border: const OutlineInputBorder()),
                items: [
                  for (final m in CollectionMethod.values)
                    DropdownMenuItem(value: m, child: Text(t('collection_method_${m.name}'))),
                ],
                onChanged: (value) => setState(() => _method = value ?? CollectionMethod.cash),
              ),
            ],
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _correction,
              onChanged: (value) => setState(() => _correction = value ?? false),
              title: Text(t(widget.collection ? 'entry_is_refund' : 'entry_is_waiver')),
            ),
            const SizedBox(height: Space.sm),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: valid
                  ? () => Navigator.of(context).pop(
                        _EntryResult(_correction ? -amount : amount, _purpose.text.trim(), _method),
                      )
                  : null,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// More details for a person, one box each.
class _ExtraForm extends StatefulWidget {
  const _ExtraForm({required this.locale, required this.fields, required this.initial, required this.title});

  final AppLocale locale;
  final List<String> fields;
  final Map<String, String> initial;
  final String title;

  @override
  State<_ExtraForm> createState() => _ExtraFormState();
}

class _ExtraFormState extends State<_ExtraForm> {
  late final Map<String, TextEditingController> _boxes = {
    for (final f in widget.fields) f: TextEditingController(text: widget.initial[f] ?? ''),
  };

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    for (final c in _boxes.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            for (final f in widget.fields) ...[
              TextField(
                key: Key('extra_$f'),
                controller: _boxes[f],
                maxLines: f == 'extra_address' ? 3 : 1,
                keyboardType: f == 'extra_guardian_phone' || f == 'extra_emergency_contact' ? TextInputType.phone : TextInputType.text,
                decoration: InputDecoration(labelText: t(f), hintText: AppText.values[widget.locale]!.containsKey('${f}_hint') ? t('${f}_hint') : null, border: const OutlineInputBorder()),
              ),
              const SizedBox(height: Space.sm),
            ],
            const SizedBox(height: Space.sm),
            FilledButton(
              key: const Key('extra_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: () => Navigator.of(context).pop({for (final e in _boxes.entries) e.key: e.value.text.trim()}),
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}


class _DiscountDialog extends StatefulWidget {
  const _DiscountDialog({required this.locale, this.existing});

  final AppLocale locale;
  final StandingDiscount? existing;

  @override
  State<_DiscountDialog> createState() => _DiscountDialogState();
}

class _DiscountDialogState extends State<_DiscountDialog> {
  late final _label = TextEditingController(text: widget.existing?.label ?? '');
  late final _value = TextEditingController(
    text: widget.existing == null
        ? ''
        : widget.existing!.percent != null
            ? '${widget.existing!.percent}'
            : minorToTaka(widget.existing!.amountMinor!),
  );
  late bool _percent = widget.existing?.amountMinor == null;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  void _save() {
    final label = _label.text.trim();
    if (label.isEmpty) {
      setState(() => _error = t('discount_need_label'));
      return;
    }
    if (_percent) {
      final p = int.tryParse(toLatinDigits(_value.text.trim()));
      if (p == null || p < 1 || p > 100) {
        setState(() => _error = t('discount_percent_invalid'));
        return;
      }
      Navigator.pop(context, (StandingDiscount(label: label, percent: p),));
    } else {
      int? a;
      try {
        a = takaToMinor(_value.text.trim());
      } on FormatException {
        a = null;
      }
      if (a == null || a <= 0) {
        setState(() => _error = t('amount_invalid'));
        return;
      }
      Navigator.pop(context, (StandingDiscount(label: label, amountMinor: a),));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t('discount_title')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t('discount_hint'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: Space.sm),
            TextField(
              key: const Key('discount_label'),
              controller: _label,
              decoration: InputDecoration(labelText: t('discount_label'), hintText: t('discount_label_hint')),
            ),
            const SizedBox(height: Space.sm),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, label: Text(t('discount_by_percent'))),
                ButtonSegment(value: false, label: Text(t('discount_by_amount'))),
              ],
              selected: {_percent},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _percent = s.first),
            ),
            TextField(
              key: const Key('discount_value'),
              controller: _value,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: _percent ? t('discount_percent') : t('amount'), suffixText: _percent ? '%' : null),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
        ),
        actions: [
          if (widget.existing != null)
            TextButton(key: const Key('discount_remove'), onPressed: () => Navigator.pop(context, (null,)), child: Text(t('discount_remove'))),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(key: const Key('discount_save'), onPressed: _save, child: Text(t('save'))),
        ],
      );
}
