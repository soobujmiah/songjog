import 'dart:convert';

/// One grade: from [minPercent] up, the letter and its grade point.
class GradeBand {
  const GradeBand(this.minPercent, this.letter, this.point);

  final double minPercent;
  final String letter;
  final double point;

  Map<String, Object?> toJson() => {'min': minPercent, 'letter': letter, 'point': point};
}

/// The marks-to-grade table an institution uses. The standard one is the
/// Bangladesh secondary scale (80 A+, 70 A, 60 A-, 50 B, 40 C, 33 D).
class GradingScale {
  const GradingScale(this.bands);

  static const storageKey = 'grading_scale';

  static const standard = GradingScale([
    GradeBand(80, 'A+', 5),
    GradeBand(70, 'A', 4),
    GradeBand(60, 'A-', 3.5),
    GradeBand(50, 'B', 3),
    GradeBand(40, 'C', 2),
    GradeBand(33, 'D', 1),
  ]);

  /// Highest first. Anything below the last band is a fail.
  final List<GradeBand> bands;

  /// The mark needed to pass, in percent.
  double get passPercent => bands.isEmpty ? 0 : bands.last.minPercent;

  /// The band for [percent], or null for a fail.
  GradeBand? forPercent(double percent) {
    for (final b in bands) {
      if (percent >= b.minPercent) return b;
    }
    return null;
  }

  /// The overall letter for an average grade point.
  GradeBand? forPoint(double gpa) {
    for (final b in bands) {
      if (gpa >= b.point) return b;
    }
    return bands.isEmpty ? null : bands.last;
  }

  String encode() => jsonEncode([for (final b in bands) b.toJson()]);

  /// Reads a saved scale. A damaged or empty one falls back to [standard],
  /// so results always have a scale.
  static GradingScale decode(String? raw) {
    if (raw == null || raw.isEmpty) return standard;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return standard;
      final bands = <GradeBand>[
        for (final b in list)
          if (b is Map && b['min'] is num && b['letter'] is String && (b['letter'] as String).trim().isNotEmpty && b['point'] is num)
            GradeBand((b['min'] as num).toDouble(), (b['letter'] as String).trim(), (b['point'] as num).toDouble()),
      ]..sort((a, b) => b.minPercent.compareTo(a.minPercent));
      return bands.isEmpty ? standard : GradingScale(bands);
    } on FormatException {
      return standard;
    }
  }
}
