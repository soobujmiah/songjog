import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../domain/models/document_style.dart';
import '../common/document_kit.dart';

/// A person's record on one page, such as an admission form: photo, every
/// detail in a table, and signature lines.
class PersonProfilePage extends StatelessWidget {
  const PersonProfilePage({
    super.key,
    required this.doc,
    required this.title,
    required this.rows,
    required this.signatures,
    this.photo,
  });

  final DocumentContext doc;
  final String title;
  final List<(String, String)> rows;
  final List<String> signatures;
  final Uint8List? photo;

  @override
  Widget build(BuildContext context) {
    final modern = doc.style.template == DocumentTemplate.modern;
    return DocumentFrame(
      doc: doc,
      child: Stack(children: [
        Positioned.fill(child: DocumentWatermark(doc: doc)),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(32, 26, 32, 0),
            child: DocumentLetterhead(doc),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(40, 14, 40, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Padding(padding: const EdgeInsets.only(top: 18), child: DocumentTitle(doc, title, scale: 1.1))),
                  Container(
                    width: 84,
                    height: 104,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(border: Border.all(color: doc.accent)),
                    padding: const EdgeInsets.all(2),
                    child: photo != null
                        ? Image.memory(photo!, fit: BoxFit.cover, width: 80, height: 100)
                        : Text(doc.t('person_photo'), style: paperText(9, color: paperMuted)),
                  ),
                ]),
                const SizedBox(height: 16),
                DocumentTable(doc: doc, headers: [doc.t('profile_field'), doc.t('profile_value')], rows: [for (final (l, v) in rows) [l, v]], flex: const [2, 5]),
                const Spacer(),
                DocumentSignatures(doc, signatures),
                DocumentFooter(doc),
              ]),
            ),
          ),
        ]),
      ]),
    );
  }
}
