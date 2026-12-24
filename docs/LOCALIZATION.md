# Localization

## Two pure versions

- **Bangla:** every word on screen in Bangla letters, using common words people already use on their phones (রসিদ, বকেয়া, জমা, খাত). No English words mixed in, no Latin letters. Numbers in Bangla digits.
- **English:** 100% English, written for an international audience.
- A screen never mixes the two. User-entered data (names, notes) is shown as entered.

The text lives in `apps/android/lib/l10n/app_text.dart` and `institution_text.dart`. Every key has both languages; `AppText.get` fails loudly on a missing key, and a test checks that Bangla values contain no Latin letters.

## Terms

| Use | Not |
|---|---|
| একাডেমিক ফি (academic fee) | কিস্তি (instalment) |
| সেবা দিই / সেবা নিই for the two account kinds | technical role names |
| খাত for a payment or spending head | category jargon |

Owners can rename the main words for people and groups (student, patient, member, class, batch) in settings.

## Fonts

- App text uses the system font.
- The opening screen sets the app name in **Galada** (Bangla) and **Comfortaa** (English), both under the SIL Open Font License; the licence files are next to the fonts in `apps/android/assets/fonts/`.
- Printed pages are drawn by the app, so Bangla conjuncts print exactly as on screen.
