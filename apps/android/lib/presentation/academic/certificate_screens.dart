import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/academic_records.dart';
import '../../domain/models/document_style.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/document_kit.dart';
import '../common/document_output.dart';
import '../common/ui_kit.dart';

/// Fills a certificate template for [person]. Templates live in the
/// localized text so each language reads naturally.
String composeCertificate({
  required AppLocale locale,
  required CertificateKind kind,
  required String institution,
  required Person person,
  required String serial,
  required DateTime issuedOn,
  String? groupName,
  String? programName,
}) {
  String t(String key) => AppText.get(locale, key);
  final guardian = person.guardianName?.trim();
  final guardianPart = guardian == null || guardian.isEmpty ? '' : t('cert_guardian_part').replaceFirst('{guardian}', guardian);
  final idPart = person.identifier == null ? '' : t('cert_id_part').replaceFirst('{id}', person.identifier!);
  final studyPart = programName ?? groupName ?? '';
  final body = t('cert_body_${kind.name}')
      .replaceAll('{name}', person.name)
      .replaceAll('{guardian_part}', guardianPart)
      .replaceAll('{id_part}', idPart)
      .replaceAll('{institution}', institution)
      .replaceAll('{study}', studyPart.isEmpty ? t('cert_study_default') : studyPart)
      .replaceAll('{since}', formatDate(person.createdAt, locale));
  return [
    '${t('cert_serial')}: $serial',
    '${t('cert_date')}: ${formatDate(issuedOn, locale)}',
    '',
    t('cert_title_${kind.name}'),
    '',
    body,
    '',
    t('cert_wish'),
  ].join('\n');
}

/// Certificates issued by the institution, newest first.
class CertificateListScreen extends StatefulWidget {
  const CertificateListScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<CertificateListScreen> createState() => _CertificateListScreenState();
}

class _CertificateListScreenState extends State<CertificateListScreen> {
  List<IssuedCertificate> _certificates = const [];
  Map<String, String> _names = const {};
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
      final certificates = await widget.services.academic.getCertificates();
      final people = await widget.services.institution.getPeople(includeArchived: true);
      if (!mounted) return;
      setState(() {
        _certificates = certificates;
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

  Future<void> _issue() async {
    final issued = await Navigator.of(context).push<IssuedCertificate>(
      MaterialPageRoute<IssuedCertificate>(
        builder: (_) => IssueCertificateScreen(services: widget.services, locale: widget.locale),
      ),
    );
    if (issued == null) return;
    await _load();
    if (mounted) _open(issued);
  }

  void _open(IssuedCertificate certificate) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CertificateViewScreen(
          services: widget.services,
          locale: widget.locale,
          certificate: certificate,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_failed) {
      body = LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load);
    } else if (_certificates.isEmpty) {
      body = EmptyState(icon: Icons.workspace_premium_outlined, title: t('certificates_empty'), message: t('certificates_empty_hint'));
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
        children: [
          for (final c in _certificates)
            Card(
              child: ListTile(
                leading: const Icon(Icons.workspace_premium_outlined),
                title: Text(_names[c.personId] ?? '—'),
                subtitle: Text('${t('cert_title_${c.kind.name}')} · ${c.serial} · ${formatDate(c.issuedOn, widget.locale)}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(c),
              ),
            ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('certificates'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _issue,
        icon: const Icon(Icons.add),
        label: Text(t('certificate_issue')),
      ),
      body: SafeArea(child: body),
    );
  }
}

class IssueCertificateScreen extends StatefulWidget {
  const IssueCertificateScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.personId});

  final AppServices services;
  final AppLocale locale;

  /// Pre-selects a person when opened from their record.
  final String? personId;

  @override
  State<IssueCertificateScreen> createState() => _IssueCertificateScreenState();
}

class _IssueCertificateScreenState extends State<IssueCertificateScreen> {
  List<Person> _people = const [];
  Map<String, String> _groups = const {};
  Map<String, String> _programs = const {};
  String _institution = '';
  String? _personId;
  CertificateKind _kind = CertificateKind.testimonial;
  List<CertificateKind> _kinds = certificateKindsFor(false);
  bool _loading = true;
  bool _issuing = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final people = await widget.services.institution.getPeople(includeArchived: true);
    final groups = await widget.services.institution.getGroups();
    final programs = await widget.services.institution.getPrograms(includeInactive: true);
    final profile = await widget.services.repository.getProfile();
    if (!mounted) return;
    setState(() {
      _people = people;
      _groups = {for (final g in groups) g.id: g.name};
      _programs = {for (final p in programs) p.id: p.name};
      _institution = profile?.name ?? '';
      final members = profile != null && WorkspaceProfileRegistry.forProfile(profile).personKind == PersonKind.member;
      _kinds = certificateKindsFor(members);
      _kind = _kinds.first;
      _personId = people.any((p) => p.id == widget.personId) ? widget.personId : (people.isEmpty ? null : people.first.id);
      _loading = false;
    });
  }

  Person? get _person => _people.where((p) => p.id == _personId).firstOrNull;

  String _compose(String serial) {
    final person = _person!;
    return composeCertificate(
      locale: widget.locale,
      kind: _kind,
      institution: _institution,
      person: person,
      serial: serial,
      issuedOn: DateTime.now(),
      groupName: person.groupId == null ? null : _groups[person.groupId],
      programName: person.programId == null ? null : _programs[person.programId],
    );
  }

  Future<void> _issueNow() async {
    if (_person == null || _issuing) return;
    setState(() => _issuing = true);
    try {
      final issued = await widget.services.academic.issueCertificate(
        id: newLocalId('cert'),
        personId: _person!.id,
        kind: _kind,
        issuedOn: DateTime.now(),
        compose: _compose,
      );
      if (mounted) Navigator.of(context).pop(issued);
    } catch (_) {
      if (mounted) {
        setState(() => _issuing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('certificate_issue'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _people.isEmpty
                ? EmptyState(icon: Icons.person_off_outlined, title: t('certificate_needs_people'))
                : ListView(
                    padding: const EdgeInsets.all(Space.md),
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _personId,
                        decoration: InputDecoration(labelText: t('student_name'), border: const OutlineInputBorder()),
                        items: [for (final p in _people) DropdownMenuItem(value: p.id, child: Text(p.name))],
                        onChanged: (value) => setState(() => _personId = value),
                      ),
                      const SizedBox(height: Space.md),
                      DropdownButtonFormField<CertificateKind>(
                        key: ValueKey('cert_kinds_${_kinds.length}'),
                        initialValue: _kind,
                        decoration: InputDecoration(labelText: t('certificate_kind'), border: const OutlineInputBorder()),
                        items: [
                          for (final kind in _kinds)
                            DropdownMenuItem(value: kind, child: Text(t('cert_title_${kind.name}'))),
                        ],
                        onChanged: (value) => setState(() => _kind = value ?? _kind),
                      ),
                      const SizedBox(height: Space.md),
                      Text(t('certificate_preview'), style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: Space.sm),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(Space.md),
                          child: Text(_compose(t('cert_serial_pending'))),
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      Text(t('certificate_final_note'), style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: Space.md),
                      FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                        onPressed: _issuing ? null : _issueNow,
                        child: Text(t('certificate_issue')),
                      ),
                    ],
                  ),
      ),
    );
  }
}

/// The certificate as printed. Letters (testimonial, character, study) are
/// an A4 letter with serial, date, the student's photo and a faint seal of
/// the institution behind the text; a completion certificate is a landscape
/// award with the name set large. All follow the institution's own style.
class CertificatePage extends StatelessWidget {
  const CertificatePage({super.key, required this.certificate, required this.doc, this.photo, this.personName});

  final IssuedCertificate certificate;
  final DocumentContext doc;

  /// The student's photo, printed at the top right of a letter.
  final Uint8List? photo;

  /// The name set large on a completion certificate.
  final String? personName;

  @override
  Widget build(BuildContext context) {
    // The stored text is: serial, date, blank, title, blank, body..., blank, wish.
    final lines = certificate.text.split('\n');
    final body = lines.length > 5 ? lines.sublist(5).join('\n').trim() : certificate.text;
    if (certificate.kind == CertificateKind.completion) return _award(body);
    final modern = doc.style.template == DocumentTemplate.modern;
    return DocumentFrame(
      doc: doc,
      child: Stack(children: [
        Positioned.fill(child: DocumentWatermark(doc: doc)),
        if (doc.style.template == DocumentTemplate.classic) ..._corners(doc.accent, 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(32, 26, 32, 0),
              child: DocumentLetterhead(doc),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(40, 12, 40, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${doc.t('cert_serial')}: ${certificate.serial}', style: paperText(11)),
                            Text('${doc.t('cert_date')}: ${formatDate(certificate.issuedOn, doc.locale)}', style: paperText(11)),
                          ]),
                        ),
                        if (photo != null)
                          Container(
                            width: 70,
                            height: 86,
                            decoration: BoxDecoration(border: Border.all(color: doc.accent, width: 1)),
                            padding: const EdgeInsets.all(2),
                            child: Image.memory(photo!, fit: BoxFit.cover),
                          ),
                      ],
                    ),
                    SizedBox(height: photo == null ? 22 : 8),
                    DocumentTitle(doc, doc.t('cert_title_${certificate.kind.name}'), scale: 1.15),
                    const SizedBox(height: 26),
                    Expanded(
                      child: Text(body, textAlign: TextAlign.justify, style: paperText(14, height: 1.95)),
                    ),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(child: DocumentSignatures(doc, [doc.t('cert_prepared_by'), doc.t('head_signature')])),
                    ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      DocumentSeal(doc: doc),
                      const SizedBox(width: 10),
                      Expanded(child: DocumentFooter(doc)),
                    ]),
                  ],
                ),
              ),
            ),
          ],
        ),
      ]),
    );
  }

  /// A landscape award: ornamental border, the name large, the course or
  /// reason under it, serial and date, and two signatures.
  Widget _award(String body) {
    final accent = doc.accent;
    final logo = doc.style.logoPng;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(18),
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: accent, width: 6)),
        padding: const EdgeInsets.all(5),
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: accent.withValues(alpha: 0.6), width: 1.2)),
          child: Stack(children: [
            Positioned.fill(child: DocumentWatermark(doc: doc)),
            ..._corners(accent, 22),
            Padding(
              padding: const EdgeInsets.fromLTRB(56, 26, 56, 22),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (logo != null) ...[SizedBox(height: 46, width: 46, child: Image.memory(logo, fit: BoxFit.contain)), const SizedBox(width: 12)],
                  Flexible(
                    child: Column(children: [
                      Text(doc.name, textAlign: TextAlign.center, style: paperText(22, weight: FontWeight.w700, color: accent, height: 1.2)),
                      if (doc.style.tagline != null) Text(doc.style.tagline!, style: paperText(10.5, color: paperMuted)),
                      Text(doc.contact, style: paperText(9.5, color: paperMuted)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                Text(doc.t('cert_award_heading'), style: paperText(30, weight: FontWeight.w800, color: accent, height: 1.2)),
                Container(margin: const EdgeInsets.only(top: 4, bottom: 10), width: 120, height: 2, color: accent),
                Text(doc.t('cert_award_lead'), style: paperText(13, color: paperMuted)),
                const SizedBox(height: 6),
                if (personName != null)
                  Container(
                    padding: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: accent.withValues(alpha: 0.5)))),
                    child: Text(personName!, style: paperText(28, weight: FontWeight.w700, color: paperInk, height: 1.25)),
                  ),
                const SizedBox(height: 12),
                Expanded(
                  child: Text(body, textAlign: TextAlign.center, style: paperText(13.5, height: 1.8)),
                ),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  SizedBox(
                    width: 170,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${doc.t('cert_serial')}: ${certificate.serial}', style: paperText(10.5)),
                      Text('${doc.t('cert_date')}: ${formatDate(certificate.issuedOn, doc.locale)}', style: paperText(10.5)),
                    ]),
                  ),
                  Expanded(child: Center(child: DocumentSeal(doc: doc, size: 64))),
                  SizedBox(width: 330, child: DocumentSignatures(doc, [doc.t('cert_prepared_by'), doc.t('head_signature')])),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Small corner marks for the classic border.
List<Widget> _corners(Color color, double size) {
  Widget mark(Alignment a) => Align(
        alignment: a,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Transform.rotate(
            angle: 0.785398,
            child: Container(width: size * 0.55, height: size * 0.55, decoration: BoxDecoration(border: Border.all(color: color, width: 1.2))),
          ),
        ),
      );
  return [
    Positioned.fill(child: mark(Alignment.topLeft)),
    Positioned.fill(child: mark(Alignment.topRight)),
    Positioned.fill(child: mark(Alignment.bottomLeft)),
    Positioned.fill(child: mark(Alignment.bottomRight)),
  ];
}

class CertificateViewScreen extends StatefulWidget {
  const CertificateViewScreen({
    super.key,
    required this.services,
    required this.certificate,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final IssuedCertificate certificate;
  final AppLocale locale;

  @override
  State<CertificateViewScreen> createState() => _CertificateViewScreenState();
}

class _CertificateViewScreenState extends State<CertificateViewScreen> {
  Uint8List? _photo;
  String? _name;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    () async {
      final person = await widget.services.institution.getPerson(widget.certificate.personId);
      final photo = await widget.services.personPhoto(widget.certificate.personId);
      if (!mounted) return;
      setState(() {
        _name = person?.name;
        _photo = photo;
        _ready = true;
      });
    }();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final certificate = widget.certificate;
    return PrintableScreen(
      services: widget.services,
      locale: widget.locale,
      title: AppText.get(widget.locale, 'cert_title_${certificate.kind.name}'),
      filename: 'certificate_${safeFilename(certificate.serial)}',
      pageSize: (_) => certificate.kind == CertificateKind.completion ? a4Landscape : a4Portrait,
      build: (doc) => CertificatePage(certificate: certificate, doc: doc, photo: _photo, personName: _name),
    );
  }
}
