import 'package:flutter/material.dart';

import 'theme_design.dart';

/// Paints the owner's background picture behind every screen and applies
/// their text size. Without a picture it only sets the text size.
class ThemeBackdrop extends StatelessWidget {
  const ThemeBackdrop({super.key, required this.design, required this.child});

  final ThemeDesign design;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final scaled = design.textScale == 1.0 ? child : MediaQuery(
      data: media.copyWith(textScaler: TextScaler.linear(media.textScaler.scale(1) * design.textScale)),
      child: child,
    );
    final picture = design.background;
    if (picture == null) return scaled;
    final surface = Theme.of(context).colorScheme.surface;
    return DecoratedBox(
      decoration: BoxDecoration(color: surface),
      child: Stack(fit: StackFit.expand, children: [
        Opacity(
          opacity: design.backgroundStrength,
          child: Image.memory(picture, fit: BoxFit.cover, gaplessPlayback: true),
        ),
        scaled,
      ]),
    );
  }
}
