import 'dart:convert';
import 'dart:typed_data';

/// How printed pages are laid out.
enum DocumentTemplate {
  /// Centred heading, double rule, double border on certificates.
  classic,

  /// A coloured band across the top, logo at the side.
  modern,

  /// Plain heading on the left and thin lines.
  simple,
}

/// Paper the counter receipt is made for.
enum ReceiptPaper { roll58, roll80, a4 }

/// One person who signs papers, such as the head teacher or a doctor, with
/// their saved signature image. A signer with no image prints as a blank line
/// for a hand signature.
class Signer {
  const Signer({required this.id, required this.name, this.title, this.png});

  final String id;
  final String name;
  final String? title;
  final Uint8List? png;

  Signer copyWith({String? name, String? Function()? title, Uint8List? Function()? png}) =>
      Signer(id: id, name: name ?? this.name, title: title == null ? this.title : title(), png: png == null ? this.png : png());

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'title': title, 'png': png == null ? null : base64Encode(png!)};
}

/// The signature spots that printed papers have, by label key.
const signatureRoles = <String>[
  'head_signature', 'class_teacher_signature', 'guardian_signature', 'cert_prepared_by',
  'result_prepared_by', 'result_checked_by', 'receipt_received_by', 'receipt_paid_by',
  'receipt_customer_signature', 'receipt_payer_signature', 'receipt_receiver_signature',
  'rx_doctor_signature', 'meeting_chair', 'meeting_secretary', 'election_officer',
  'profile_sign_student', 'profile_sign_patient', 'profile_sign_member',
];

/// What a signature spot shows when set: a saved signer, or a blank line.
const signatureBlank = 'blank';

/// The institution's own look for receipts, certificates, marksheets and
/// prescriptions. Set once in settings; every printed page uses it.
class DocumentStyle {
  const DocumentStyle({
    this.template = DocumentTemplate.classic,
    this.accent = defaultAccent,
    this.receiptPaper = ReceiptPaper.roll80,
    this.tagline,
    this.footer,
    this.signatoryName,
    this.signatoryTitle,
    this.logoPng,
    this.signaturePng,
    this.signers = const [],
    this.slots = const {},
  });

  static const defaultAccent = 0xFF0B5D57;

  final DocumentTemplate template;

  /// ARGB colour for headings, rules and borders.
  final int accent;
  final ReceiptPaper receiptPaper;

  /// A line under the name, such as a slogan, registration or EIIN number.
  final String? tagline;

  /// A closing line, such as "Thank you, come again".
  final String? footer;
  final String? signatoryName;
  final String? signatoryTitle;

  /// The logo as a small PNG, or null.
  final Uint8List? logoPng;

  /// The signatory's signature as a small PNG, printed above their line.
  final Uint8List? signaturePng;

  /// Everyone whose signature is saved.
  final List<Signer> signers;

  /// Signature spot (a key from [signatureRoles]) to a signer id or
  /// [signatureBlank]. A spot not listed keeps the default.
  final Map<String, String> slots;

  Signer? signerById(String id) => signers.where((s) => s.id == id).firstOrNull;

  DocumentStyle copyWith({
    DocumentTemplate? template,
    int? accent,
    ReceiptPaper? receiptPaper,
    String? Function()? tagline,
    String? Function()? footer,
    String? Function()? signatoryName,
    String? Function()? signatoryTitle,
    Uint8List? Function()? logoPng,
    Uint8List? Function()? signaturePng,
    List<Signer>? signers,
    Map<String, String>? slots,
  }) =>
      DocumentStyle(
        template: template ?? this.template,
        accent: accent ?? this.accent,
        receiptPaper: receiptPaper ?? this.receiptPaper,
        tagline: tagline == null ? this.tagline : tagline(),
        footer: footer == null ? this.footer : footer(),
        signatoryName: signatoryName == null ? this.signatoryName : signatoryName(),
        signatoryTitle: signatoryTitle == null ? this.signatoryTitle : signatoryTitle(),
        logoPng: logoPng == null ? this.logoPng : logoPng(),
        signaturePng: signaturePng == null ? this.signaturePng : signaturePng(),
        signers: signers ?? this.signers,
        slots: slots ?? this.slots,
      );

  Map<String, Object?> toJson() => {
        'template': template.name,
        'accent': accent,
        'receipt_paper': receiptPaper.name,
        'tagline': tagline,
        'footer': footer,
        'signatory_name': signatoryName,
        'signatory_title': signatoryTitle,
        'logo_png': logoPng == null ? null : base64Encode(logoPng!),
        'signature_png': signaturePng == null ? null : base64Encode(signaturePng!),
        'signers': [for (final s in signers) s.toJson()],
        'slots': slots,
      };

  /// Reads a stored style. Unknown or damaged values fall back to defaults
  /// rather than failing, so a bad setting never blocks printing.
  factory DocumentStyle.fromJson(Map<String, Object?> json) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((v) => v.name == name).firstOrNull ?? fallback;
    String? text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;
    Uint8List? image(Object? raw) {
      if (raw is! String || raw.isEmpty) return null;
      try {
        return base64Decode(raw);
      } on FormatException {
        return null;
      }
    }

    final logo = image(json['logo_png']);
    final rawSigners = json['signers'];
    final rawSlots = json['slots'];
    final accent = json['accent'];
    return DocumentStyle(
      template: pick(DocumentTemplate.values, json['template'], DocumentTemplate.classic),
      accent: accent is int ? accent : defaultAccent,
      receiptPaper: pick(ReceiptPaper.values, json['receipt_paper'], ReceiptPaper.roll80),
      tagline: text(json['tagline']),
      footer: text(json['footer']),
      signatoryName: text(json['signatory_name']),
      signatoryTitle: text(json['signatory_title']),
      logoPng: logo,
      signaturePng: image(json['signature_png']),
      signers: [
        if (rawSigners is List)
          for (final r in rawSigners)
            if (r is Map && r['id'] is String && text(r['name']) != null)
              Signer(id: r['id'] as String, name: text(r['name'])!, title: text(r['title']), png: image(r['png'])),
      ],
      slots: {
        if (rawSlots is Map)
          for (final e in rawSlots.entries)
            if (e.key is String && e.value is String) e.key as String: e.value as String,
      },
    );
  }
}

/// Loads and saves the [DocumentStyle].
class DocumentStyleStore {
  DocumentStyleStore(this._read, this._write);

  static const key = 'document_style';

  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;

  Future<DocumentStyle> load() async {
    final raw = await _read(key);
    if (raw == null) return const DocumentStyle();
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, Object?> ? DocumentStyle.fromJson(decoded) : const DocumentStyle();
    } on FormatException {
      return const DocumentStyle();
    }
  }

  Future<void> save(DocumentStyle style) => _write(key, jsonEncode(style.toJson()));
}
