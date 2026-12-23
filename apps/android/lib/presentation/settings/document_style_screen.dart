import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/academic_records.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/models/document_style.dart';
import '../../domain/models/transaction.dart';
import '../../l10n/app_text.dart';
import '../academic/certificate_screens.dart';
import '../common/document_kit.dart';
import '../common/document_output.dart';
import '../common/ui_kit.dart';
import '../documents/receipt_documents.dart';

/// Picks a logo picture and returns its bytes. A seam for tests.
class LogoFiles {
  const LogoFiles._();

  static Future<Uint8List?> Function() pick = _pickWithSystemChooser;

  static void resetForTests() => pick = _pickWithSystemChooser;

  static Future<Uint8List?> _pickWithSystemChooser() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null) return null;
    return file.readAsBytes();
  }
}

/// Shrinks a picture to at most [maxSide] pixels and returns it as PNG, so
/// the stored logo stays small. Throws when the bytes are not a picture.
Future<Uint8List> shrinkLogo(Uint8List bytes, {int maxSide = 360}) async {
  final probe = await ui.instantiateImageCodec(bytes);
  final first = await probe.getNextFrame();
  final w = first.image.width;
  final h = first.image.height;
  first.image.dispose();
  probe.dispose();
  final scale = w >= h ? (w > maxSide ? maxSide / w : 1.0) : (h > maxSide ? maxSide / h : 1.0);
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: (w * scale).round().clamp(1, maxSide),
    targetHeight: (h * scale).round().clamp(1, maxSide),
  );
  final frame = await codec.getNextFrame();
  final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
  frame.image.dispose();
  codec.dispose();
  return data!.buffer.asUint8List();
}

/// The institution's own look for every printed page: layout, colour, logo,
/// a line under the name, a closing line, the signatory and receipt paper.
class DocumentStyleScreen extends StatefulWidget {
  const DocumentStyleScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<DocumentStyleScreen> createState() => _DocumentStyleScreenState();
}

class _DocumentStyleScreenState extends State<DocumentStyleScreen> {
  DocumentStyle? _style;
  BusinessProfile? _profile;
  final _tagline = TextEditingController();
  final _footer = TextEditingController();
  final _signatoryName = TextEditingController();
  final _signatoryTitle = TextEditingController();
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final style = await widget.services.documentStyles.load();
    final profile = await widget.services.repository.getProfile();
    if (!mounted) return;
    _tagline.text = style.tagline ?? '';
    _footer.text = style.footer ?? '';
    _signatoryName.text = style.signatoryName ?? '';
    _signatoryTitle.text = style.signatoryTitle ?? '';
    setState(() {
      _style = style;
      _profile = profile;
    });
  }

  @override
  void dispose() {
    _tagline.dispose();
    _footer.dispose();
    _signatoryName.dispose();
    _signatoryTitle.dispose();
    super.dispose();
  }

  String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  DocumentStyle get _current => _style!.copyWith(
        tagline: () => _text(_tagline),
        footer: () => _text(_footer),
        signatoryName: () => _text(_signatoryName),
        signatoryTitle: () => _text(_signatoryTitle),
      );

  Future<void> _pickSignature() async {
    final messenger = ScaffoldMessenger.of(context);
    final bytes = await LogoFiles.pick();
    if (bytes == null) return;
    try {
      final signature = await shrinkLogo(bytes, maxSide: 480);
      if (mounted) setState(() => _style = _style!.copyWith(signaturePng: () => signature));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('document_logo_failed'))));
    }
  }

  Future<void> _editSigner(Signer? existing) async {
    final result = await showDialog<Signer>(context: context, builder: (_) => _SignerDialog(locale: widget.locale, existing: existing));
    if (result == null || !mounted) return;
    setState(() => _style = _style!.copyWith(signers: [
          for (final s in _style!.signers) if (s.id != result.id) s,
          result,
        ]));
  }

  Future<void> _pickLogo() async {
    final messenger = ScaffoldMessenger.of(context);
    final bytes = await LogoFiles.pick();
    if (bytes == null) return;
    try {
      final logo = await shrinkLogo(bytes);
      if (mounted) setState(() => _style = _style!.copyWith(logoPng: () => logo));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('document_logo_failed'))));
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.services.documentStyles.save(_current);
      messenger.showSnackBar(SnackBar(content: Text(t('document_style_saved'))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('save_failed'))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  DocumentContext get _doc => DocumentContext(profile: _profile, style: _current, locale: widget.locale);

  void _preview({required bool certificate}) {
    final doc = _doc;
    final now = DateTime.now();
    final page = certificate
        ? CertificatePage(
            doc: doc,
            certificate: IssuedCertificate(
              id: 'sample',
              personId: 'sample',
              kind: CertificateKind.testimonial,
              serial: '${now.year}/0001',
              issuedOn: now,
              text: ['', '', '', '', '', t('document_sample_certificate_text')].join('\n'),
            ),
          )
        : SaleReceiptPage(
            doc: doc,
            record: TransactionRecord(
              id: 'sample-0001',
              type: TransactionType.sale,
              createdAt: now,
              paymentStatus: PaymentStatus.paid,
              paidMinor: 37000,
              paymentMethod: PaymentMethod.cash,
              lines: [
                TransactionLine(id: 'a', description: t('document_sample_item_1'), quantity: 2, sellingPriceMinor: 12000),
                TransactionLine(id: 'b', description: t('document_sample_item_2'), quantity: 1, sellingPriceMinor: 13000),
              ],
            ),
          );
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => DocumentPreviewScreen(
        services: widget.services,
        locale: widget.locale,
        title: t(certificate ? 'document_sample_certificate' : 'document_sample_receipt'),
        filename: certificate ? 'sample_certificate' : 'sample_receipt',
        pageSize: certificate ? a4Portrait : receiptPageSize(doc.style),
        page: page,
      ),
    ));
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: Space.md, bottom: Space.xs),
        child: Text(title, style: Theme.of(context).textTheme.labelLarge),
      );

  Widget _field(TextEditingController c, String label, {String? hint, Key? key}) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: TextField(
          key: key,
          controller: c,
          maxLength: 120,
          decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), counterText: ''),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final style = _style;
    return Scaffold(
      appBar: AppBar(title: Text(t('document_style'))),
      body: style == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  Text(t('document_style_hint'), style: Theme.of(context).textTheme.bodyMedium),
                  _section(t('document_template')),
                  SegmentedButton<DocumentTemplate>(
                    segments: [
                      for (final v in DocumentTemplate.values)
                        ButtonSegment(value: v, label: Text(t('template_${v.name}'))),
                    ],
                    selected: {style.template},
                    onSelectionChanged: (s) => setState(() => _style = _style!.copyWith(template: s.first)),
                  ),
                  _section(t('document_colour')),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final c in documentAccentChoices)
                        InkWell(
                          key: Key('document_colour_${c.toRadixString(16)}'),
                          customBorder: const CircleBorder(),
                          onTap: () => setState(() => _style = _style!.copyWith(accent: c)),
                          child: CircleAvatar(
                            radius: 20,
                            backgroundColor: Color(c),
                            child: style.accent == c ? const Icon(Icons.check, color: Colors.white) : null,
                          ),
                        ),
                    ],
                  ),
                  _section(t('document_logo')),
                  Row(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Theme.of(context).dividerColor),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: style.logoPng == null
                            ? const Icon(Icons.image_outlined, color: Colors.grey)
                            : Image.memory(style.logoPng!, fit: BoxFit.contain),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Wrap(
                          spacing: Space.sm,
                          children: [
                            OutlinedButton(
                              key: const Key('document_logo_pick'),
                              onPressed: _pickLogo,
                              child: Text(t('document_logo_pick')),
                            ),
                            if (style.logoPng != null)
                              TextButton(
                                onPressed: () => setState(() => _style = _style!.copyWith(logoPng: () => null)),
                                child: Text(t('document_logo_remove')),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _section(t('document_lines')),
                  _field(_tagline, t('document_tagline'), hint: t('document_tagline_hint'), key: const Key('document_tagline')),
                  _field(_footer, t('document_footer'), hint: t('document_footer_hint'), key: const Key('document_footer')),
                  _field(_signatoryName, t('document_signatory_name'), key: const Key('document_signatory_name')),
                  _field(_signatoryTitle, t('document_signatory_title'), key: const Key('document_signatory_title')),
                  _section(t('document_signature')),
                  Text(t('document_signature_hint'), style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: Space.sm),
                  Row(
                    children: [
                      Container(
                        width: 140,
                        height: 56,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Theme.of(context).dividerColor),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: style.signaturePng == null
                            ? const Icon(Icons.draw_outlined, color: Colors.grey)
                            : Padding(padding: const EdgeInsets.all(4), child: Image.memory(style.signaturePng!, fit: BoxFit.contain)),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Wrap(
                          spacing: Space.sm,
                          children: [
                            OutlinedButton(
                              key: const Key('document_signature_pick'),
                              onPressed: _pickSignature,
                              child: Text(t('document_signature_pick')),
                            ),
                            if (style.signaturePng != null)
                              TextButton(
                                onPressed: () => setState(() => _style = _style!.copyWith(signaturePng: () => null)),
                                child: Text(t('document_logo_remove')),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _section(t('signers_title')),
                  Text(t('signers_hint'), style: Theme.of(context).textTheme.bodySmall),
                  for (final signer in style.signers)
                    Card(
                      child: ListTile(
                        key: Key('signer_${signer.id}'),
                        leading: Container(
                          width: 72,
                          height: 36,
                          color: Colors.white,
                          alignment: Alignment.center,
                          child: signer.png == null
                              ? Text(t('signer_blank_short'), style: const TextStyle(color: Colors.black54, fontSize: 11))
                              : Image.memory(signer.png!, fit: BoxFit.contain),
                        ),
                        title: Text(signer.name),
                        subtitle: signer.title == null ? null : Text(signer.title!),
                        onTap: () => _editSigner(signer),
                        trailing: IconButton(
                          tooltip: t('document_logo_remove'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => setState(() => _style = _style!.copyWith(
                                signers: _style!.signers.where((x) => x.id != signer.id).toList(),
                                slots: {for (final e in _style!.slots.entries) if (e.value != signer.id) e.key: e.value},
                              )),
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('signer_add'),
                      onPressed: () => _editSigner(null),
                      icon: const Icon(Icons.person_add_alt_outlined),
                      label: Text(t('signer_add')),
                    ),
                  ),
                  _section(t('signature_slots_title')),
                  Text(t('signature_slots_hint'), style: Theme.of(context).textTheme.bodySmall),
                  for (final role in signatureRoles)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.sm),
                      child: Row(children: [
                        Expanded(child: Text(t(role))),
                        const SizedBox(width: Space.sm),
                        SizedBox(
                          width: 170,
                          child: DropdownButton<String>(
                            key: Key('slot_$role'),
                            isExpanded: true,
                            value: style.slots[role] == signatureBlank || style.signerById(style.slots[role] ?? '') != null
                                ? style.slots[role]!
                                : '',
                            items: [
                              DropdownMenuItem(value: '', child: Text(t('signature_slot_default'), overflow: TextOverflow.ellipsis)),
                              DropdownMenuItem(value: signatureBlank, child: Text(t('signature_slot_blank'), overflow: TextOverflow.ellipsis)),
                              for (final signer in style.signers)
                                DropdownMenuItem(value: signer.id, child: Text(signer.name, overflow: TextOverflow.ellipsis)),
                            ],
                            onChanged: (v) => setState(() {
                              final slots = {..._style!.slots}..remove(role);
                              if (v != null && v.isNotEmpty) slots[role] = v;
                              _style = _style!.copyWith(slots: slots);
                            }),
                          ),
                        ),
                      ]),
                    ),
                  _section(t('receipt_paper')),
                  SegmentedButton<ReceiptPaper>(
                    segments: [
                      for (final v in ReceiptPaper.values) ButtonSegment(value: v, label: Text(t('paper_${v.name}'))),
                    ],
                    selected: {style.receiptPaper},
                    onSelectionChanged: (s) => setState(() => _style = _style!.copyWith(receiptPaper: s.first)),
                  ),
                  _section(t('document_preview')),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('document_preview_receipt'),
                          onPressed: () => _preview(certificate: false),
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: Text(t('document_sample_receipt')),
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('document_preview_certificate'),
                          onPressed: () => _preview(certificate: true),
                          icon: const Icon(Icons.workspace_premium_outlined),
                          label: Text(t('document_sample_certificate')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.lg),
                  FilledButton(
                    key: const Key('document_style_save'),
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

class _SignerDialog extends StatefulWidget {
  const _SignerDialog({required this.locale, this.existing});

  final AppLocale locale;
  final Signer? existing;

  @override
  State<_SignerDialog> createState() => _SignerDialogState();
}

class _SignerDialogState extends State<_SignerDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late Uint8List? _png = widget.existing?.png;
  bool _failed = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _name.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final bytes = await LogoFiles.pick();
    if (bytes == null) return;
    try {
      final png = await shrinkLogo(bytes, maxSide: 480);
      if (mounted) setState(() => _png = png);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing == null ? t('signer_add') : t('edit_details')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(key: const Key('signer_name'), controller: _name, decoration: InputDecoration(labelText: t('signer_name'))),
            TextField(
              key: const Key('signer_title'),
              controller: _title,
              decoration: InputDecoration(labelText: t('signer_title'), hintText: t('signer_title_hint')),
            ),
            const SizedBox(height: Space.md),
            Container(
              height: 64,
              decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Theme.of(context).dividerColor)),
              alignment: Alignment.center,
              child: _png == null
                  ? Text(t('signer_blank_hint'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontSize: 12))
                  : Image.memory(_png!, fit: BoxFit.contain),
            ),
            if (_failed) Text(t('document_logo_failed'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            Wrap(spacing: Space.sm, children: [
              TextButton.icon(
                key: const Key('signer_pick'),
                onPressed: _pick,
                icon: const Icon(Icons.draw_outlined),
                label: Text(t('document_signature_pick')),
              ),
              if (_png != null) TextButton(onPressed: () => setState(() => _png = null), child: Text(t('signer_use_blank'))),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(
            key: const Key('signer_save'),
            onPressed: () {
              if (_name.text.trim().isEmpty) return;
              Navigator.pop(
                context,
                Signer(
                  id: widget.existing?.id ?? 'sig-${DateTime.now().microsecondsSinceEpoch}',
                  name: _name.text.trim(),
                  title: _title.text.trim().isEmpty ? null : _title.text.trim(),
                  png: _png,
                ),
              );
            },
            child: Text(t('save')),
          ),
        ],
      );
}
