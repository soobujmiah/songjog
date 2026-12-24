import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_theme.dart';
import 'package:songjog/app/theme_design.dart';

void main() {
  test('a design survives saving, and damaged values fall back to safe ones', () {
    final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==');
    final design = ThemeDesign(seed: 0xFF1565C0, corners: ThemeCorners.round, cardBorders: false, textScale: 1.2, background: png);
    final back = ThemeDesign.decode(design.encode());
    expect(back.seed, 0xFF1565C0);
    expect(back.corners, ThemeCorners.round);
    expect(back.cardBorders, isFalse);
    expect(back.textScale, 1.2);
    expect(back.background, isNotNull);
    expect(ThemeDesign.decode('{"text": 9, "corners": "odd"}').textScale, 1.3);
    expect(ThemeDesign.decode('not json').isDefault, isTrue);
  });

  test('light and dark themes follow the chosen colour and corners', () {
    const design = ThemeDesign(seed: 0xFFC2185B, corners: ThemeCorners.sharp, cardBorders: false);
    final light = AppTheme.light(design);
    final dark = AppTheme.dark(design);
    expect(light.colorScheme.primary, isNot(AppTheme.light().colorScheme.primary));
    expect(dark.brightness, Brightness.dark);
    final shape = light.cardTheme.shape! as RoundedRectangleBorder;
    expect(shape.side, BorderSide.none);
    expect((shape.borderRadius as BorderRadius).topLeft.x, 8);
  });
}
