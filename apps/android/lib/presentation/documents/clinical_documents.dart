import 'package:flutter/material.dart';

import '../../domain/models/clinical_records.dart';
import '../../domain/models/document_style.dart';
import '../../domain/models/institution_records.dart';
import '../common/document_kit.dart';
import '../common/ui_kit.dart';

/// A prescription as printed: letterhead, patient line, complaints and
/// diagnosis on the left, medicines under the Rx mark on the right, advice
/// and follow-up below, and the doctor's signature.
class PrescriptionPage extends StatelessWidget {
  const PrescriptionPage({
    super.key,
    required this.doc,
    required this.prescription,
    required this.patient,
    required this.itemLine,
    this.details = const [],
  });

  final DocumentContext doc;
  final Prescription prescription;
  final Person? patient;

  /// How one medicine's dose, days and instruction read.
  final String Function(PrescriptionItem item) itemLine;
  final List<(String, String)> details;

  @override
  Widget build(BuildContext context) {
    final p = prescription;
    final l = doc.locale;
    final modern = doc.style.template == DocumentTemplate.modern;
    Widget section(String label, String? value) => value == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: paperText(11, weight: FontWeight.bold, color: doc.accent)),
                Text(value, style: paperText(11.5)),
              ],
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(36, 30, 36, 0),
          child: DocumentLetterhead(doc),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(36, 12, 36, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (p.doctor != null)
                  Text(p.doctor!, style: paperText(13, weight: FontWeight.bold)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(border: Border.all(color: paperLine)),
                  child: DocumentFacts([
                    (doc.t('rx_patient'), patient?.name ?? '—'),
                    (doc.t('date'), formatDate(p.issuedAt, l)),
                    ...details,
                  ]),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 170,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            section(doc.t('rx_complaints'), p.complaints),
                            section(doc.t('rx_diagnosis'), p.diagnosis),
                          ],
                        ),
                      ),
                      Container(width: 0.8, color: paperLine, margin: const EdgeInsets.symmetric(horizontal: 14)),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Rx', style: paperText(26, weight: FontWeight.bold, color: doc.accent, height: 1)),
                            const SizedBox(height: 8),
                            for (var i = 0; i < p.items.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 9),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${formatCount(i + 1, l)}. ${p.items[i].medicineName}',
                                        style: paperText(12.5, weight: FontWeight.w600)),
                                    Padding(
                                      padding: const EdgeInsets.only(left: 16),
                                      child: Text(itemLine(p.items[i]), style: paperText(11.5)),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 8),
                            section(doc.t('rx_advice'), p.advice),
                            section(doc.t('rx_follow_up'), p.followUpOn == null ? null : formatDate(p.followUpOn!, l)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                DocumentSignatures(doc, [doc.t('rx_doctor_signature')]),
                DocumentFooter(doc),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The paper slip a patient gets at the counter: the serial number for the
/// day in large type, the doctor, the time and the fee.
class TokenSlipPage extends StatelessWidget {
  const TokenSlipPage({
    super.key,
    required this.doc,
    required this.serial,
    required this.patient,
    required this.at,
    this.doctor,
    this.feeMinor,
  });

  static const size = Size(227, 300);

  final DocumentContext doc;
  final int serial;
  final String patient;
  final DateTime at;
  final String? doctor;
  final int? feeMinor;

  @override
  Widget build(BuildContext context) {
    final number = formatCount(serial, doc.locale);
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(doc.name, textAlign: TextAlign.center, style: paperText(14, weight: FontWeight.bold, color: doc.accent)),
        if (doc.contact.isNotEmpty) Text(doc.contact, textAlign: TextAlign.center, style: paperText(8.5, color: paperMuted)),
        const SizedBox(height: 8),
        Container(height: 1, color: paperLine),
        const SizedBox(height: 8),
        Text(doc.t('token_serial'), textAlign: TextAlign.center, style: paperText(11, color: paperMuted)),
        Text(number, textAlign: TextAlign.center, style: paperText(54, weight: FontWeight.bold, color: doc.accent, height: 1.1)),
        const SizedBox(height: 6),
        Text(patient, textAlign: TextAlign.center, style: paperText(13, weight: FontWeight.w600)),
        if (doctor != null) Text(doctor!, textAlign: TextAlign.center, style: paperText(11)),
        Text('${formatDate(at, doc.locale)}, ${formatTime(at, doc.locale)}', textAlign: TextAlign.center, style: paperText(10.5)),
        if (feeMinor != null)
          Text('${doc.t('doctor_fee')}: ${formatMoney(feeMinor!, doc.locale)}', textAlign: TextAlign.center, style: paperText(10.5)),
        const Spacer(),
        Text(doc.t('token_wait'), textAlign: TextAlign.center, style: paperText(9, color: paperMuted)),
      ]),
    );
  }
}
