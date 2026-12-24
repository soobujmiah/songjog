import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;

import '../../app/app_services.dart';
import '../../l10n/app_text.dart';
import 'ui_kit.dart';

/// Writes generated files and hands them to the share sheet. A seam so
/// widget tests never touch the disk or the platform.
class DocumentOutput {
  const DocumentOutput._();

  static Future<String> Function(String filename, Uint8List bytes) save = _saveToCache;

  static void resetForTests() => save = _saveToCache;

  static Future<String> _saveToCache(String filename, Uint8List bytes) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/documents');
    await dir.create(recursive: true);
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}

/// A one-page PDF holding [png] edge to edge at [pageWidthPt] by
/// [pageHeightPt] points. The page is drawn by Flutter first, so Bangla
/// conjuncts come out exactly as on screen.
Future<Uint8List> pdfFromImage(Uint8List png, {required double pageWidthPt, required double pageHeightPt}) async {
  final doc = pw.Document();
  final image = pw.MemoryImage(png);
  doc.addPage(pw.Page(
    pageFormat: pdf.PdfPageFormat(pageWidthPt, pageHeightPt),
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.Image(image, fit: pw.BoxFit.fill),
  ));
  return doc.save();
}

/// A4 in points.
const a4Portrait = Size(595, 842);
const a4Landscape = Size(842, 595);

/// Receipt rolls in points. The height follows the content.
const roll58 = Size(164, double.infinity);
const roll80 = Size(227, double.infinity);

/// Shows a printable page as it will come out, and shares it as a PDF (to
/// print or send) or as a picture (for WhatsApp and the like).
class DocumentPreviewScreen extends StatefulWidget {
  const DocumentPreviewScreen({
    super.key,
    required this.services,
    required this.title,
    required this.filename,
    required this.page,
    this.pageSize = a4Portrait,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final String title;

  /// Without extension; `.pdf` or `.png` is added.
  final String filename;
  final Widget page;

  /// In points. An infinite height (receipt rolls) follows the content.
  final Size pageSize;
  final AppLocale locale;

  @override
  State<DocumentPreviewScreen> createState() => _DocumentPreviewScreenState();
}

class _DocumentPreviewScreenState extends State<DocumentPreviewScreen> {
  final _boundary = GlobalKey();
  bool _busy = false;

  String t(String key) => AppText.get(widget.locale, key);

  Future<Uint8List> _png() async {
    final boundary = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    // About 200 dots per inch on A4: sharp in print, still a modest file.
    final image = await boundary.toImage(pixelRatio: 2.8);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  Future<void> _share({required bool asPdf}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final png = await _png();
      final drawn = (_boundary.currentContext!.findRenderObject()! as RenderBox).size;
      final height = widget.pageSize.height.isFinite ? widget.pageSize.height : drawn.height;
      final bytes = asPdf ? await pdfFromImage(png, pageWidthPt: widget.pageSize.width, pageHeightPt: height) : png;
      final path = await DocumentOutput.save('${widget.filename}.${asPdf ? 'pdf' : 'png'}', bytes);
      final shared = await widget.services.shareService.shareFile(
        path: path,
        mimeType: asPdf ? 'application/pdf' : 'image/png',
        title: widget.title,
      );
      if (!shared) messenger.showSnackBar(SnackBar(content: Text(t('share_failed'))));
    } catch (_) {
      widget.services.diagnostics.record(
        level: 'error',
        category: 'document',
        operation: asPdf ? 'pdf' : 'image',
        message: 'Document could not be made',
      );
      messenger.showSnackBar(SnackBar(content: Text(t('document_failed'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Paper is white and ink is dark whatever the app theme.
  Widget _paper(Widget child) => RepaintBoundary(
        key: _boundary,
        child: Theme(
          data: ThemeData(useMaterial3: true, brightness: Brightness.light),
          child: Material(color: Colors.white, child: child),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                padding: const EdgeInsets.all(Space.md),
                alignment: Alignment.center,
                child: widget.pageSize.height.isFinite
                    ? FittedBox(child: _paper(SizedBox.fromSize(size: widget.pageSize, child: widget.page)))
                    : SingleChildScrollView(
                        child: Center(child: _paper(SizedBox(width: widget.pageSize.width, child: widget.page))),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Space.md),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('document_share_pdf'),
                      onPressed: _busy ? null : () => _share(asPdf: true),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: Text(t('document_pdf')),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('document_share_image'),
                      onPressed: _busy ? null : () => _share(asPdf: false),
                      icon: const Icon(Icons.image_outlined),
                      label: Text(t('document_image')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
