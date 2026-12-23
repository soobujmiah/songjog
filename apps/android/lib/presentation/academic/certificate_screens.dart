import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/academic_records.dart';
import '../../domain/models/document_style.dart';
import '../../domain/models/institution_records.dart';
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
      .replaceAll('{study}', studyPart.isEmpty ? t('cert_study_default') : studyPart);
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
                        initialValue: _kind,
                        decoration: InputDecoration(labelText: t('certificate_kind'), border: const OutlineInputBorder()),
                        items: [
                          for (final kind in CertificateKind.values)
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

/// The certificate as printed: the letterhead, the title, serial and date,
/// the stored text and signature lines, inside a border, in the
/// institution's own style.
class CertificatePage extends StatelessWidget {
  const CertificatePage({super.key, required this.certificate, required this.doc});

  final IssuedCertificate certificate;
  final DocumentContext doc;

  @override
  Widget build(BuildContext context) {
    // The stored text is: serial, date, blank, title, blank, body..., blank, wish.
    final lines = certificate.text.split('\n');
    final body = lines.length > 5 ? lines.sublist(5).join('\n').trim() : certificate.text;
    final modern = doc.style.template == DocumentTemplate.modern;
    return DocumentFrame(
      doc: doc,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(32, 26, 32, 0),
            child: DocumentLetterhead(doc),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(36, 12, 36, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('${doc.t('cert_serial')}: ${certificate.serial}', style: paperText(11))),
                      Text('${doc.t('cert_date')}: ${formatDate(certificate.issuedOn, doc.locale)}', style: paperText(11)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  DocumentTitle(doc, doc.t('cert_title_${certificate.kind.name}')),
                  const SizedBox(height: 22),
                  Expanded(child: Text(body, textAlign: TextAlign.justify, style: paperText(13.5, height: 1.8))),
                  DocumentSignatures(doc, [doc.t('cert_prepared_by'), doc.t('head_signature')]),
                  DocumentFooter(doc),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CertificateViewScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return PrintableScreen(
      services: services,
      locale: locale,
      title: AppText.get(locale, 'cert_title_${certificate.kind.name}'),
      filename: 'certificate_${safeFilename(certificate.serial)}',
      pageSize: (_) => certificate.kind == CertificateKind.completion ? a4Landscape : a4Portrait,
      build: (doc) => CertificatePage(certificate: certificate, doc: doc),
    );
  }
}
