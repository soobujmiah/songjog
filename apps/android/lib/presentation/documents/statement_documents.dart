import 'package:flutter/material.dart';

import '../../domain/models/document_style.dart';
import '../common/document_kit.dart';

/// A one-page statement on letterhead: a title, the facts about who it is
/// for, an optional table with a total, a closing paragraph and signatures.
/// Used for a donor's yearly statement and a patient's discharge summary.
class StatementPage extends StatelessWidget {
  const StatementPage({
    super.key,
    required this.doc,
    required this.title,
    required this.facts,
    this.headers = const [],
    this.rows = const [],
    this.numeric = const {},
    this.flex,
    this.total,
    this.sections = const [],
    this.closing,
    this.signatures = const [],
  });

  final DocumentContext doc;
  final String title;

  /// Label and value pairs printed two to a line.
  final List<(String, String)> facts;
  final List<String> headers;
  final List<List<String>> rows;
  final Set<int> numeric;
  final List<int>? flex;

  /// Label and amount printed under the table.
  final (String, String)? total;

  /// Headed paragraphs, such as diagnosis and advice.
  final List<(String, String)> sections;
  final String? closing;

  /// Label keys of the signature spots.
  final List<String> signatures;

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
              padding: const EdgeInsets.fromLTRB(40, 16, 40, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DocumentTitle(doc, title, scale: 1.1),
                const SizedBox(height: 16),
                Wrap(runSpacing: 4, children: [
                  for (final (label, value) in facts)
                    FractionallySizedBox(
                      widthFactor: 0.5,
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '$label: ', style: paperText(11.5, color: paperMuted)),
                          TextSpan(text: value, style: paperText(11.5, weight: FontWeight.w600)),
                        ]),
                      ),
                    ),
                ]),
                const SizedBox(height: 14),
                if (headers.isNotEmpty) DocumentTable(doc: doc, headers: headers, rows: rows, numeric: numeric, flex: flex),
                if (total != null)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(color: doc.accent.withValues(alpha: 0.08), border: Border(top: BorderSide(color: doc.accent, width: 1.2))),
                    child: Row(children: [
                      Expanded(child: Text(total!.$1, style: paperText(12.5, weight: FontWeight.w700))),
                      Text(total!.$2, style: paperText(12.5, weight: FontWeight.w700, color: doc.accent)),
                    ]),
                  ),
                for (final (heading, body) in sections) ...[
                  const SizedBox(height: 12),
                  Text(heading, style: paperText(12, weight: FontWeight.w700, color: doc.accent)),
                  const SizedBox(height: 2),
                  Text(body, style: paperText(12, height: 1.6)),
                ],
                if (closing != null) ...[
                  const SizedBox(height: 14),
                  Text(closing!, textAlign: TextAlign.justify, style: paperText(12, height: 1.7)),
                ],
                const Spacer(),
                if (signatures.isNotEmpty) DocumentSignatures(doc, [for (final s in signatures) doc.t(s)]),
                const SizedBox(height: 6),
                Row(children: [DocumentSeal(doc: doc), const SizedBox(width: 10), Expanded(child: DocumentFooter(doc))]),
              ]),
            ),
          ),
        ]),
      ]),
    );
  }
}
