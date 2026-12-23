import 'package:flutter/material.dart';

import '../../l10n/app_text.dart';

/// The opening screen: the logo and the app's name set in a display face,
/// in Bangla or English to match the chosen language.
class BrandSplash extends StatefulWidget {
  const BrandSplash({super.key, required this.locale});

  final AppLocale locale;

  static const background = Color(0xFF022A21);

  @override
  State<BrandSplash> createState() => _BrandSplashState();
}

class _BrandSplashState extends State<BrandSplash> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bangla = widget.locale == AppLocale.bangla;
    final logo = CurvedAnimation(parent: _controller, curve: const Interval(0, 0.6, curve: Curves.easeOutBack));
    final words = CurvedAnimation(parent: _controller, curve: const Interval(0.35, 1, curve: Curves.easeOut));
    return Scaffold(
      key: const Key('brand_splash'),
      backgroundColor: BrandSplash.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.25),
            radius: 1.1,
            colors: [Color(0xFF0B5D45), BrandSplash.background],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: logo,
                child: Image.asset('assets/brand/logo.png', width: 132, height: 132, filterQuality: FilterQuality.medium),
              ),
              const SizedBox(height: 22),
              FadeTransition(
                opacity: words,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(words),
                  child: Column(children: [
                    ShaderMask(
                      shaderCallback: (rect) => const LinearGradient(
                        colors: [Color(0xFFD9FF6B), Color(0xFF3FE08A)],
                      ).createShader(rect),
                      child: Text(
                        AppText.get(widget.locale, 'app_name'),
                        style: bangla
                            ? const TextStyle(fontFamily: 'Galada', fontSize: 58, height: 1.3, color: Colors.white)
                            : const TextStyle(
                                fontFamily: 'Comfortaa',
                                fontSize: 46,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.5,
                                color: Colors.white,
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppText.get(widget.locale, 'splash_tagline'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 14, letterSpacing: bangla ? 0 : 0.4),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
