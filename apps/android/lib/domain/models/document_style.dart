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
