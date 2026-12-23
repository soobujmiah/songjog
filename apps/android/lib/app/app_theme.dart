import 'package:flutter/material.dart';

/// Colours for meaning (money in, money out, waiting), tuned for light and
/// dark. Always paired with words or icons, never colour alone.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({required this.positive, required this.negative, required this.attention});

  final Color positive;
  final Color negative;
  final Color attention;

  static const light = StatusColors(
    positive: Color(0xFF1B7A3A),
    negative: Color(0xFFB3261E),
    attention: Color(0xFF9A5B00),
  );

  static const dark = StatusColors(
    positive: Color(0xFF7DD99A),
    negative: Color(0xFFFFB4AB),
    attention: Color(0xFFFFB95C),
  );

  static StatusColors of(BuildContext context) => Theme.of(context).extension<StatusColors>() ?? light;

  @override
  StatusColors copyWith({Color? positive, Color? negative, Color? attention}) => StatusColors(
        positive: positive ?? this.positive,
        negative: negative ?? this.negative,
        attention: attention ?? this.attention,
      );

  @override
  StatusColors lerp(ThemeExtension<StatusColors>? other, double t) {
    if (other is! StatusColors) return this;
    return StatusColors(
      positive: Color.lerp(positive, other.positive, t)!,
      negative: Color.lerp(negative, other.negative, t)!,
      attention: Color.lerp(attention, other.attention, t)!,
    );
  }
}

/// Songjog's one look across every screen: a calm deep teal, rounded
/// surfaces, clear type with room for Bangla conjuncts, and the same shapes
/// for every button, field, card and sheet.
class AppTheme {
  const AppTheme._();

  static const brand = Color(0xFF0B6E63);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: brightness);
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness);
    // The phone's Bangla font is used as is; the named fallback lets the
    // screen tour draw Bangla in tests, where no system fonts exist.
    final text = base.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
      fontFamilyFallback: const ['Noto Sans Bengali'],
    );
    // Bangla vowel signs sit above and below the line; a little more height
    // keeps lines from touching.
    TextStyle? tall(TextStyle? s, {FontWeight? weight}) => s?.copyWith(height: 1.4, fontWeight: weight);
    final textTheme = text.copyWith(
      headlineSmall: tall(text.headlineSmall, weight: FontWeight.w600),
      titleLarge: tall(text.titleLarge, weight: FontWeight.w600),
      titleMedium: tall(text.titleMedium, weight: FontWeight.w600),
      titleSmall: tall(text.titleSmall, weight: FontWeight.w600),
      bodyLarge: tall(text.bodyLarge),
      bodyMedium: tall(text.bodyMedium),
      bodySmall: tall(text.bodySmall)?.copyWith(color: scheme.onSurfaceVariant),
      labelLarge: tall(text.labelLarge, weight: FontWeight.w600),
    );
    final rounded12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );
    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: scheme.surface,
      extensions: [brightness == Brightness.light ? StatusColors.light : StatusColors.dark],
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 48), shape: rounded12, textStyle: textTheme.labelLarge),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48), shape: rounded12, textStyle: textTheme.labelLarge),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: rounded12)),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(shape: rounded12),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        border: field(scheme.outline),
        enabledBorder: field(scheme.outlineVariant),
        focusedBorder: field(scheme.primary, 2),
        errorBorder: field(scheme.error),
        focusedErrorBorder: field(scheme.error, 2),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        shape: rounded12,
        subtitleTextStyle: textTheme.bodySmall,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        extendedTextStyle: textTheme.labelLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded12,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: textTheme.titleLarge,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        showDragHandle: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.6), space: 1),
      navigationBarTheme: NavigationBarThemeData(
        indicatorColor: scheme.secondaryContainer,
        labelTextStyle: WidgetStatePropertyAll(textTheme.labelMedium),
      ),
      popupMenuTheme: PopupMenuThemeData(shape: rounded12),
    );
  }
}
