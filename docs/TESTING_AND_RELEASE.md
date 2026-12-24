# Testing and release

## Continuous integration

On every push to `main` and `feature/*` (`.github/workflows/flutter-ci.yml`):

1. `flutter analyze` with infos treated as failures
2. `flutter test`: unit and widget tests, SQLite through `sqflite_common_ffi`, no device needed
3. a debug APK, uploaded as the `songjog-debug-apk` artifact for testing on a phone
4. a release-variant boundary check on the merged manifest and DEX
5. a legacy product-name audit

The **Screen tour** workflow (`screen-tour.yml`) drives the main screens in Bangla and English and saves pictures of each, to check layout, overflow and wording by eye.

The server has its own workflows (`backend-*.yml`, `deploy-smoke.yml`).

## Testing on a phone

Open the latest green **Flutter CI** run on `feature/unified-platform`, download `songjog-debug-apk`, unzip and install. A debug build installs over an earlier debug build and keeps its data.

## Release on GitHub

Releases go to GitHub, not the Play Store for now. Run the **Release** workflow by hand with a tag (for example `v1.0.0`) and a notes file (for example `docs/releases/v1.0.0.md`). It builds a release APK signed with the owner's key and creates the GitHub release with the APK attached. A release is made only after the owner has checked the test build.
