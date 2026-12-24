import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/models/document_style.dart';
import '../../l10n/app_text.dart';
import 'document_output.dart';

/// Colours offered for printed pages. Dark enough to read when printed on a
/// cheap printer.
const documentAccentChoices = <int>[
  0xFF0B5D57,
  0xFF1A4E8A,
  0xFF5B2A86,
  0xFF8E1B1B,
  0xFFB45309,
  0xFF2E6B30,
  0xFF37474F,
  0xFF111111,
];

/// Ink on paper, whatever the app theme.
const paperInk = Color(0xFF1B1B1B);
const paperMuted = Color(0xFF5F6368);
const paperLine = Color(0xFFBDBDBD);

/// Everything a printed page needs to know about who issues it.
class DocumentContext {
  const DocumentContext({required this.profile, required this.style, required this.locale});

  final BusinessProfile? profile;
  final DocumentStyle style;
  final AppLocale locale;

  String get name => profile?.name ?? '';
  Color get accent => Color(style.accent);
  String t(String key) => AppText.get(locale, key);

  String get contact => [
        if (profile?.address?.trim().isNotEmpty ?? false) profile!.address!.trim(),
        if (profile?.phone?.trim().isNotEmpty ?? false) profile!.phone!.trim(),
      ].join(' · ');

  static Future<DocumentContext> load(AppServices services, AppLocale locale) async {
    final profile = await services.repository.getProfile();
    final style = await services.documentStyles.load();
    return DocumentContext(profile: profile, style: style, locale: locale);
  }
}

TextStyle paperText(double size, {FontWeight weight = FontWeight.normal, Color color = paperInk, double height = 1.45}) =>
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      fontFamilyFallback: const ['Noto Sans Bengali', 'Roboto'],
    );

Widget _logo(DocumentContext doc, double size) {
  final png = doc.style.logoPng;
  if (png == null) return const SizedBox.shrink();
  return SizedBox(
    width: size,
    height: size,
    child: Image.memory(png, fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox.shrink()),
  );
}

/// The heading of a page: logo, name, tagline and contact, in the chosen
/// template. [scale] shrinks it for narrow receipt rolls.
class DocumentLetterhead extends StatelessWidget {
  const DocumentLetterhead(this.doc, {super.key, this.scale = 1});

  final DocumentContext doc;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = doc.style;
    final hasLogo = s.logoPng != null;
    final name = Text(doc.name, style: paperText(22 * scale, weight: FontWeight.bold, color: doc.accent, height: 1.25));
    final details = <Widget>[
      if (s.tagline != null) Text(s.tagline!, style: paperText(11 * scale, color: paperMuted)),
      if (doc.contact.isNotEmpty) Text(doc.contact, style: paperText(10.5 * scale)),
    ];
    switch (s.template) {
      case DocumentTemplate.classic:
        return Column(
          children: [
            if (hasLogo) ...[_logo(doc, 54 * scale), SizedBox(height: 4 * scale)],
            DefaultTextStyle.merge(textAlign: TextAlign.center, child: name),
            for (final d in details) DefaultTextStyle.merge(textAlign: TextAlign.center, child: d),
            SizedBox(height: 8 * scale),
            Container(height: 2 * scale, color: doc.accent),
            SizedBox(height: 2 * scale),
            Container(height: 0.8 * scale, color: doc.accent),
          ],
        );
      case DocumentTemplate.modern:
        return Container(
          color: doc.accent,
          padding: EdgeInsets.symmetric(horizontal: 16 * scale, vertical: 12 * scale),
          child: Row(
            children: [
              if (hasLogo) ...[
                Container(
                  padding: EdgeInsets.all(3 * scale),
                  color: Colors.white,
                  child: _logo(doc, 46 * scale),
                ),
                SizedBox(width: 12 * scale),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc.name, style: paperText(21 * scale, weight: FontWeight.bold, color: Colors.white, height: 1.25)),
                    if (s.tagline != null) Text(s.tagline!, style: paperText(10.5 * scale, color: Colors.white)),
                    if (doc.contact.isNotEmpty) Text(doc.contact, style: paperText(10 * scale, color: Colors.white)),
                  ],
                ),
              ),
            ],
          ),
        );
      case DocumentTemplate.simple:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (hasLogo) ...[_logo(doc, 42 * scale), SizedBox(width: 10 * scale)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [name, ...details],
                  ),
                ),
              ],
            ),
            SizedBox(height: 6 * scale),
            Container(height: 0.8 * scale, color: paperLine),
          ],
        );
    }
  }
}

/// A title in the middle of the page, such as "Testimonial" or "Receipt".
class DocumentTitle extends StatelessWidget {
  const DocumentTitle(this.doc, this.title, {super.key, this.scale = 1});

  final DocumentContext doc;
  final String title;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final style = paperText(17 * scale, weight: FontWeight.bold, color: doc.accent, height: 1.3);
    return Center(
      child: switch (doc.style.template) {
        DocumentTemplate.classic => Container(
            padding: EdgeInsets.symmetric(horizontal: 22 * scale, vertical: 5 * scale),
            decoration: BoxDecoration(
              border: Border.all(color: doc.accent, width: 1.2 * scale),
              borderRadius: BorderRadius.circular(20 * scale),
            ),
            child: Text(title, style: style),
          ),
        DocumentTemplate.modern => Column(
            children: [
              Text(title, style: style),
              Container(width: 60 * scale, height: 3 * scale, color: doc.accent),
            ],
          ),
        DocumentTemplate.simple => Text(title, style: style.copyWith(color: paperInk)),
      },
    );
  }
}

/// The border around a certificate.
class DocumentFrame extends StatelessWidget {
  const DocumentFrame({super.key, required this.doc, required this.child});

  final DocumentContext doc;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: switch (doc.style.template) {
        DocumentTemplate.classic => DecoratedBox(
            decoration: BoxDecoration(border: Border.all(color: doc.accent, width: 3)),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: DecoratedBox(
                decoration: BoxDecoration(border: Border.all(color: doc.accent, width: 0.8)),
                child: child,
              ),
            ),
          ),
        DocumentTemplate.modern => DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: doc.accent, width: 10),
                top: BorderSide(color: doc.accent, width: 1),
                right: BorderSide(color: doc.accent, width: 1),
                bottom: BorderSide(color: doc.accent, width: 1),
              ),
            ),
            child: child,
          ),
        DocumentTemplate.simple => DecoratedBox(
            decoration: BoxDecoration(border: Border.all(color: paperLine, width: 1)),
            child: child,
          ),
      },
    );
  }
}

/// Signature lines at the foot of a page. Each spot shows the signer the
/// institution chose for it in settings, or a blank line to sign by hand.
/// A spot with no choice keeps the old default: the last one carries the
/// main signatory from the style.
class DocumentSignatures extends StatelessWidget {
  const DocumentSignatures(this.doc, this.labels, {super.key});

  final DocumentContext doc;
  final List<String> labels;

  String? _roleOf(String label) => signatureRoles.where((r) => doc.t(r) == label).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final s = doc.style;
    Widget line(String label, {bool last = false}) {
      final role = _roleOf(label);
      final choice = role == null ? null : s.slots[role];
      Uint8List? png;
      String? name;
      String caption = label;
      if (choice == signatureBlank) {
        // A clean line to sign by hand.
      } else if (choice != null && s.signerById(choice) != null) {
        final signer = s.signerById(choice)!;
        png = signer.png;
        name = signer.name;
        caption = signer.title ?? label;
      } else if (last) {
        png = s.signaturePng;
        name = s.signatoryName;
        caption = s.signatoryTitle ?? label;
      }
      return Expanded(
        child: Column(
          children: [
            SizedBox(
              height: 34,
              child: png != null ? Image.memory(png, fit: BoxFit.contain, alignment: Alignment.bottomCenter) : null,
            ),
            Container(height: 0.8, color: paperInk),
            const SizedBox(height: 3),
            if (name != null) Text(name, textAlign: TextAlign.center, style: paperText(11, weight: FontWeight.w600)),
            Text(caption, textAlign: TextAlign.center, style: paperText(10.5)),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 48),
          line(labels[i], last: i == labels.length - 1),
        ],
      ],
    );
  }
}

/// The closing line from the style, if any.
class DocumentFooter extends StatelessWidget {
  const DocumentFooter(this.doc, {super.key, this.scale = 1});

  final DocumentContext doc;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final footer = doc.style.footer;
    if (footer == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: 8 * scale),
      child: Text(footer, textAlign: TextAlign.center, style: paperText(10.5 * scale, color: paperMuted)),
    );
  }
}

/// A label and value pair laid out in a row, for details like name and date.
class DocumentFacts extends StatelessWidget {
  const DocumentFacts(this.facts, {super.key, this.columns = 2, this.scale = 1});

  final List<(String, String)> facts;
  final int columns;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < facts.length; i += columns) {
      rows.add(Padding(
        padding: EdgeInsets.symmetric(vertical: 1.5 * scale),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = i; j < i + columns; j++)
              Expanded(
                child: j < facts.length
                    ? Text.rich(TextSpan(children: [
                        TextSpan(text: '${facts[j].$1}: ', style: paperText(11 * scale, color: paperMuted)),
                        TextSpan(text: facts[j].$2, style: paperText(11 * scale, weight: FontWeight.w600)),
                      ]))
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

/// A ruled table for printed pages. [numeric] marks right-aligned columns.
class DocumentTable extends StatelessWidget {
  const DocumentTable({
    super.key,
    required this.doc,
    required this.headers,
    required this.rows,
    this.flex,
    this.numeric = const {},
    this.scale = 1,
  });

  final DocumentContext doc;
  final List<String> headers;
  final List<List<String>> rows;
  final List<int>? flex;
  final Set<int> numeric;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final widths = <int, TableColumnWidth>{
      for (var i = 0; i < headers.length; i++) i: FlexColumnWidth((flex?[i] ?? 1).toDouble()),
    };
    final simple = doc.style.template == DocumentTemplate.simple;
    Widget cell(String text, int col, {bool head = false}) => Padding(
          padding: EdgeInsets.symmetric(horizontal: 6 * scale, vertical: 4 * scale),
          child: Text(
            text,
            textAlign: numeric.contains(col) ? TextAlign.right : TextAlign.left,
            style: paperText(
              10.5 * scale,
              weight: head ? FontWeight.bold : FontWeight.normal,
              color: head && !simple ? Colors.white : paperInk,
            ),
          ),
        );
    return Table(
      columnWidths: widths,
      border: TableBorder.all(color: paperLine, width: 0.7),
      children: [
        TableRow(
          decoration: BoxDecoration(color: simple ? const Color(0xFFF1F1F1) : doc.accent),
          children: [for (var i = 0; i < headers.length; i++) cell(headers[i], i, head: true)],
        ),
        for (var r = 0; r < rows.length; r++)
          TableRow(
            decoration: BoxDecoration(color: r.isOdd ? const Color(0xFFF7F7F7) : Colors.white),
            children: [for (var i = 0; i < rows[r].length; i++) cell(rows[r][i], i)],
          ),
      ],
    );
  }
}

/// Loads who issues the page and its style, then shows the preview with
/// PDF and picture sharing.
class PrintableScreen extends StatefulWidget {
  const PrintableScreen({
    super.key,
    required this.services,
    required this.title,
    required this.filename,
    required this.build,
    this.pageSize,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final String title;
  final String filename;
  final Widget Function(DocumentContext doc) build;

  /// Page size for the loaded style; A4 portrait when null.
  final Size Function(DocumentContext doc)? pageSize;
  final AppLocale locale;

  @override
  State<PrintableScreen> createState() => _PrintableScreenState();
}

class _PrintableScreenState extends State<PrintableScreen> {
  DocumentContext? _doc;

  @override
  void initState() {
    super.initState();
    DocumentContext.load(widget.services, widget.locale).then((doc) {
      if (mounted) setState(() => _doc = doc);
    });
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    if (doc == null) {
      return Scaffold(appBar: AppBar(title: Text(widget.title)), body: const Center(child: CircularProgressIndicator()));
    }
    return DocumentPreviewScreen(
      services: widget.services,
      locale: widget.locale,
      title: widget.title,
      filename: widget.filename,
      pageSize: widget.pageSize?.call(doc) ?? a4Portrait,
      page: widget.build(doc),
    );
  }
}

/// A file name made safe from any text.
String safeFilename(String value) => value.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '-');

/// The institution's logo or initial, very faint, behind the text.
class DocumentWatermark extends StatelessWidget {
  const DocumentWatermark({super.key, required this.doc});

  final DocumentContext doc;

  @override
  Widget build(BuildContext context) {
    final logo = doc.style.logoPng;
    return IgnorePointer(
      child: Center(
        child: Opacity(
          opacity: 0.06,
          child: logo != null
              ? SizedBox(width: 260, height: 260, child: Image.memory(logo, fit: BoxFit.contain))
              : Text(doc.name.isEmpty ? '' : doc.name.characters.first, style: paperText(220, weight: FontWeight.w800, color: doc.accent, height: 1)),
        ),
      ),
    );
  }
}

/// A round mark showing where the institution's seal goes.
class DocumentSeal extends StatelessWidget {
  const DocumentSeal({super.key, required this.doc, this.size = 54});

  final DocumentContext doc;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: doc.accent.withValues(alpha: 0.45), width: 1)),
        child: Text(doc.t('cert_seal'), style: paperText(8, color: doc.accent.withValues(alpha: 0.7))),
      );
}
