import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

/// How rounded cards, buttons and fields are.
enum ThemeCorners { sharp, soft, round }

/// The owner's own look for the whole app: a main colour, corner shape,
/// card borders, text size and an optional background picture. Dark and
/// light themes are both made from it, so the two stay matched.
class ThemeDesign {
  const ThemeDesign({
    this.seed = defaultSeed,
    this.corners = ThemeCorners.soft,
    this.cardBorders = true,
    this.textScale = 1.0,
    this.background,
    this.backgroundStrength = 0.25,
  });

  static const defaultSeed = 0xFF0B6E63;

  /// Ready colour themes: name key and colour.
  static const presets = <(String, int)>[
    ('theme_preset_songjog', 0xFF0B6E63),
    ('theme_preset_ocean', 0xFF1565C0),
    ('theme_preset_royal', 0xFF5E35B1),
    ('theme_preset_sunset', 0xFFE65100),
    ('theme_preset_rose', 0xFFC2185B),
    ('theme_preset_forest', 0xFF2E7D32),
    ('theme_preset_slate', 0xFF455A64),
    ('theme_preset_gold', 0xFF8D6E00),
  ];

  final int seed;
  final ThemeCorners corners;
  final bool cardBorders;

  /// 0.9 to 1.3.
  final double textScale;

  /// A PNG or JPG shown behind the screens, already made small.
  final Uint8List? background;

  /// How strongly the picture shows through, 0.1 to 0.6.
  final double backgroundStrength;

  double get radius => switch (corners) {
        ThemeCorners.sharp => 4,
        ThemeCorners.soft => 12,
        ThemeCorners.round => 22,
      };

  bool get isDefault =>
      seed == defaultSeed && corners == ThemeCorners.soft && cardBorders && textScale == 1.0 && background == null;

  ThemeDesign copyWith({
    int? seed,
    ThemeCorners? corners,
    bool? cardBorders,
    double? textScale,
    Uint8List? Function()? background,
    double? backgroundStrength,
  }) =>
      ThemeDesign(
        seed: seed ?? this.seed,
        corners: corners ?? this.corners,
        cardBorders: cardBorders ?? this.cardBorders,
        textScale: textScale ?? this.textScale,
        background: background == null ? this.background : background(),
        backgroundStrength: backgroundStrength ?? this.backgroundStrength,
      );

  String encode() => jsonEncode({
        'seed': seed,
        'corners': corners.name,
        'borders': cardBorders,
        'text': textScale,
        'bg': background == null ? null : base64Encode(background!),
        'bg_strength': backgroundStrength,
      });

  static ThemeDesign decode(String? raw) {
    if (raw == null || raw.isEmpty) return const ThemeDesign();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const ThemeDesign();
      Uint8List? bg;
      if (m['bg'] is String) {
        try {
          bg = base64Decode(m['bg'] as String);
        } on FormatException {
          bg = null;
        }
      }
      double within(Object? v, double fallback, double lo, double hi) => v is num ? v.toDouble().clamp(lo, hi) : fallback;
      return ThemeDesign(
        seed: m['seed'] is int ? m['seed'] as int : defaultSeed,
        corners: ThemeCorners.values.where((c) => c.name == m['corners']).firstOrNull ?? ThemeCorners.soft,
        cardBorders: m['borders'] != false,
        textScale: within(m['text'], 1.0, 0.9, 1.3),
        background: bg,
        backgroundStrength: within(m['bg_strength'], 0.25, 0.1, 0.6),
      );
    } on FormatException {
      return const ThemeDesign();
    }
  }
}

/// Keeps the design for the whole app, across organizations.
class ThemeDesignStore {
  static const _key = 'songjog_theme_design';

  static Future<ThemeDesign> load() async => ThemeDesign.decode((await SharedPreferences.getInstance()).getString(_key));

  static Future<void> save(ThemeDesign design) async {
    final prefs = await SharedPreferences.getInstance();
    if (design.isDefault) {
      await prefs.remove(_key);
    } else if (!await prefs.setString(_key, design.encode())) {
      throw StateError('Theme design could not be saved');
    }
  }
}
