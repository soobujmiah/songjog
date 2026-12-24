# Songjog (সংযোগ) Android app

The Flutter app. Product overview: [../../docs/PRODUCT.md](../../docs/PRODUCT.md). Architecture: [../../docs/ARCHITECTURE.md](../../docs/ARCHITECTURE.md).

## Toolchain

- Flutter 3.47.1 (stable), pinned in `.github/workflows/flutter-ci.yml`
- Android Gradle Plugin 9.1, Gradle 9.3, Kotlin 2.4, Java 21 on CI

## Build and test

```sh
flutter pub get
flutter analyze
flutter test
```

Tests need no device: SQLite runs through `sqflite_common_ffi`. APKs are built by GitHub Actions (debug APK on every push, signed release APK from the manual Release workflow). See [../../docs/TESTING_AND_RELEASE.md](../../docs/TESTING_AND_RELEASE.md).

## Layout

| Path | What it holds |
|---|---|
| `lib/main.dart` | Start-up, opening screen, choice of organization, app lock |
| `lib/app/` | `AppServices` composition root and theme |
| `lib/domain/` | Models and rules |
| `lib/application/` | Use cases |
| `lib/data/` | SQLite stores, repositories, change log, settings, export and sharing |
| `lib/presentation/` | Screens by area |
| `lib/l10n/` | Bangla and English text |
| `assets/brand/` | Logo |
| `assets/fonts/` | Galada and Comfortaa for the opening screen, with their licences |
| `android/app/src/main/res/` | Launcher icons (adaptive and legacy) and the launch screen |
| `test/` | Unit and widget tests; `test/tour/` is the screen tour |
