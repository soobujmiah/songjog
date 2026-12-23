import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../domain/models/institution_records.dart';
import '../common/document_kit.dart';
import '../common/ui_kit.dart';

/// A wallet-size membership card (85.6 × 54 mm).
const memberCardSize = Size(243, 153);

class MemberCardPage extends StatelessWidget {
  const MemberCardPage({
    super.key,
    required this.doc,
    required this.person,
    this.validUntil,
    this.title,
    this.numberLabel,
    this.extra = const [],
    this.sinceLabel,
    this.photo,
  });

  /// The person's photo; their initial is shown without one.
  final Uint8List? photo;

  /// What the join date is called, such as admitted on.
  final String? sinceLabel;

  final DocumentContext doc;
  final Person person;
  final DateTime? validUntil;

  /// The card's name, such as a student ID card; a member card by default.
  final String? title;

  /// What the person's number is called, such as roll or patient ID.
  final String? numberLabel;

  /// More lines, such as class and guardian.
  final List<(String, String)> extra;

  @override
  Widget build(BuildContext context) {
    final accent = doc.accent;
    final logo = doc.style.logoPng;
    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: accent,
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            child: Row(children: [
              if (logo != null)
                Container(
                  width: 24,
                  height: 24,
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                  child: Image.memory(logo, fit: BoxFit.contain),
                ),
              Expanded(
                child: Text(doc.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: paperText(9, weight: FontWeight.w700, color: Colors.white)),
              ),
              Text(title ?? doc.t('member_card'), style: paperText(6.5, color: Colors.white)),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 44,
                  height: 54,
                  decoration: BoxDecoration(border: Border.all(color: paperLine), borderRadius: BorderRadius.circular(4)),
                  alignment: Alignment.center,
                  clipBehavior: Clip.antiAlias,
                  child: photo != null
                      ? Image.memory(photo!, fit: BoxFit.cover, width: 44, height: 54)
                      : Text(person.name.isEmpty ? '?' : person.name.characters.first,
                          style: paperText(20, weight: FontWeight.w700, color: accent)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(person.name, maxLines: 2, style: paperText(10.5, weight: FontWeight.w700, height: 1.2)),
                    const SizedBox(height: 3),
                    if (person.identifier != null) _line(numberLabel ?? doc.t('member_card_number'), person.identifier!),
                    for (final (label, value) in extra) _line(label, value),
                    if (person.phone != null) _line(doc.t('donation_phone'), person.phone!),
                    _line(sinceLabel ?? doc.t('member_card_since'), formatDate(person.createdAt, doc.locale)),
                    if (validUntil != null) _line(doc.t('member_card_valid'), formatDate(validUntil!, doc.locale)),
                  ]),
                ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
            child: Row(children: [
              Expanded(child: Text(doc.contact, maxLines: 1, overflow: TextOverflow.ellipsis, style: paperText(6, color: paperMuted))),
              Column(mainAxisSize: MainAxisSize.min, children: [
                if (doc.style.signaturePng != null)
                  SizedBox(height: 14, width: 56, child: Image.memory(doc.style.signaturePng!, fit: BoxFit.contain)),
                Container(width: 56, height: 0.6, color: paperInk),
                Text(doc.style.signatoryTitle ?? doc.t('head_signature'), style: paperText(5.5)),
              ]),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _line(String label, String value) => Text('$label: $value', maxLines: 1, overflow: TextOverflow.ellipsis, style: paperText(7.5, height: 1.35));
}
