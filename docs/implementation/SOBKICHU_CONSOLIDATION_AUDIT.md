# Sobkichu → Songjog consolidation audit and feature migration matrix

Snapshot: 2026-12-22. Songjog `main` @ `a1aa7b9`; Sobkichu `main` @ `ae6da7c`; SKB `main` @ `09465b2` (read for governance context). Findings are source and CI-history observations, not runtime or device validation. Decision record: [ADR 0004](../adr/0004-unified-platform-sobkichu-consolidation.md).

## 1. What each repository actually contains

| | Songjog | Sobkichu |
|---|---|---|
| Type | Flutter Android app (`apps/android`), local SQLite | NestJS backend (`api/`), PostgreSQL + PostGIS + Redis |
| Size | ~5.7k lines Dart in `lib/`, 25 test files | 68 TypeScript files, 238 tests reported (222 unit + 16 integration) |
| Last CI | Flutter CI green on `adb9ab7` (run `48979436605`, 2026-12-12) | API/schema/i18n/docs green at `87e7b69` per SKB record (2026-09); not re-run since `ae6da7c` |
| Users and auth | Local owner profile only; sign-in button disabled | Phone OTP (HMAC-hashed codes), signed sessions, global deny-by-default guard, Redis rate limit |
| Roles | Local workspace "kind" (business/institution) | Server-held roles (customer, merchant, …) with role switching that re-issues the session |
| Business data | Sales, expenses, customers, products, receivable summary, receipts, exports, diagnostics | Listings (KYC-gated, prohibited/DGDA category gates), orders, payment settlement |
| Location | None | BD Division → District → Upazila hierarchy, GPS, 1–10 km radius search |
| Compliance | Private cost never on customer documents | DCOG-2021 advance-payment cap, delivery clock, NID KYC, schema `CHECK` constraints + 22 assertions |
| Notifications | None | Transactional outbox, SMS mandatory alongside push (gateways not configured) |
| Localization | Script-pure Bangla/English `AppText` map, Bangla numerals | Bangla-first locale bundles, i18n and hardcoded-string CI checks |
| Education / LMS | Institution category only; [LMS architecture](EDUCATION_AND_LMS_ARCHITECTURE.md) is a plan | None (searched for course, lesson, education, tutor: no matches) |
| Governance | SKB-linked, deterministic `.repo/` state, phase tracker, ADRs 0001–0003 | SKB-linked, same tooling, ADRs 0001–0005 |

## 2. Feature migration matrix

Status words: **IMPORTED** (code copied into Songjog, behaviour unchanged), **INTEGRATED** (wired into the Songjog app), **PLANNED** (scheduled, not built), **NOT MIGRATED** (deliberately left out, with reason).

| Sobkichu capability | Location in Songjog | Status now | Next step |
|---|---|---|---|
| NestJS modular monolith, ports, `UnitOfWork` transactions | `backend/api/src/common` | IMPORTED | Run CI in Songjog |
| Phone OTP auth, sessions, global guard, rate limit | `backend/api/src/identity`, `common/auth` | IMPORTED | Flutter sign-in screens call `/auth/otp/*` (this milestone) |
| Role listing and switching | `identity/auth.controller.ts` | IMPORTED | Account screen shows held roles; add instructor role for LMS |
| Merchant onboarding, NID KYC submission | `identity/merchant-onboarding.*`, `kyc.*` | IMPORTED | Admin review path to reach `verified` (owner process decision) |
| BD address hierarchy, GPS | `backend/api/src/location` | IMPORTED | Address forms in app (commerce phase) |
| Listings, radius search | `backend/api/src/catalog` | IMPORTED | Manual hierarchy browse (open Sobkichu gap), listing reads |
| Orders, advance-payment cap, delivery clock | `backend/api/src/order`, `common/compliance` | IMPORTED | Buyer/seller screens (Songjog phase 6) |
| Payment settlement webhook (HMAC, idempotent) | `backend/api/src/payment` | IMPORTED | Payment initiation needs a provider decision (owner) |
| Notification outbox, SMS + push policy | `backend/api/src/notification` | IMPORTED | Provider and scheduler (owner decision) |
| Integer poisha money helpers | `backend/api/src/common/money.ts` | IMPORTED | Align Flutter exact-quantity work with it |
| Schema, migrations, seed, compliance assertions | `backend/docs/data-model`, `backend/tools`, `.devcontainer/backend` | IMPORTED | New migrations for LMS |
| i18n, hardcoded-string and link checks | `backend/tools`, `backend-*` workflows | IMPORTED | Consider extending to the Flutter catalog |
| Codespaces devcontainer | `.devcontainer/backend` | IMPORTED | Verify by opening a Codespace (owner action) |
| Architecture, compliance, localization, UX docs, ADRs | `backend/docs` | IMPORTED | Cross-link from Songjog docs as phases start |
| `mobile/` Flutter app | — | NOT MIGRATED | Never existed; Songjog's app is the client |
| `.repo/`, repo-knowledge tooling, SKB sync files | — | NOT MIGRATED | Songjog already runs identical copies |

Songjog features without a Sobkichu counterpart (local sales, expenses, customers, products, exports, diagnostics, theme and language settings) stay as they are; nothing was removed.

## 3. LMS scope added by the owner (2026-12-22)

The owner asked for a full LMS with courses and everything a learning system needs. Neither repository had LMS code. Build order, each step tested before the next:

1. **Backend course core (this milestone):** course (draft/published/archived, Bangla title, category, level, price in poisha with free courses only for now), ordered lessons (text or video URL), instructor ownership through the session's user, publish rules (a course needs at least one lesson), public catalog of published courses, free enrollment, per-lesson completion and course progress/completion percentage. Unpublished courses and lessons are invisible to non-owners; lesson content requires enrollment unless the lesson is marked as a free preview.
2. **Flutter LMS screens (this milestone):** course catalog, course detail, lesson reader with "mark complete", my courses with progress, instructor "my courses" with create course/lesson and publish.
3. **Next:** quizzes and assignments with grading, certificates with a verifiable issuer record, protected media storage, paid enrollment through the shared finance and a payment provider, institution academic management (sessions, classes, attendance, results, guardian access) per [phase 5](phases/05-education-lms.md).

## 4. Phase mapping

Sobkichu's "Phase 1 MVP" (customer + merchant commerce) maps to Songjog phases 2 (identity), 6 (marketplace) and 9 (backend). LMS maps to Songjog phase 5. Songjog's [phase tracker](PHASE_TRACKER.md) remains the single status record.

## 5. Risks found during the audit

- Sobkichu CI has not run since its last commit (`ae6da7c`) and its lockfile is still missing, so dependency resolution is not reproducible; first Songjog CI run is the real check.
- Merchant KYC cannot reach `verified`, so listing creation cannot be exercised with real users.
- Songjog's open release blockers are unchanged by this import: debug signing, binary floating-point quantities, replace-on-save transactions, release-variant intent verification on device.
- The Flutter app has no network permission in its main manifest today; connecting to the backend requires adding `INTERNET` to the release manifest, which is a reviewed change.

## 6. উন্নতির পরামর্শ (অগ্রাধিকার অনুযায়ী)

1. **রিলিজ সাইনিং ঠিক করা।** এখন রিলিজ বিল্ড ডিবাগ কী দিয়ে সাইন হয়, তাই অ্যাপ প্রকাশ করা যাবে না। আপনার নিজের রিলিজ কী তৈরি করে GitHub Secrets-এ রাখলে CI থেকেই সাইন করা বিল্ড বের হবে।
2. **হিসাবের নির্ভুলতা।** পরিমাণ এখন দশমিক ভগ্নাংশে (`double`) গুণ হয়, এতে পয়সার হিসাবে ভুল হতে পারে। ব্যাকএন্ডের মতো পূর্ণসংখ্যা-ভিত্তিক (পয়সা) হিসাব আর নির্দিষ্ট স্কেলের পরিমাণ ব্যবহার করা দরকার।
3. **লেনদেন মুছে না ফেলে সংশোধন।** সংরক্ষিত বিক্রি এখন একই আইডিতে ওভাররাইট হতে পারে। ফেরত/সমন্বয় এন্ট্রি দিয়ে সংশোধন করলে অডিট ট্রেইল থাকবে।
4. **প্রোভাইডার সিদ্ধান্ত।** SMS (OTP-এর জন্য), পেমেন্ট (bKash/Nagad বা SSLCommerz), হোস্টিং আর ফাইল স্টোরেজ বেছে না নিলে লগইন ও পেইড কোর্স বাস্তবে চালু হবে না। খরচ ও ডেটা কোথায় থাকবে সেটা আপনার সিদ্ধান্ত।
5. **KYC যাচাইয়ের পথ।** মার্চেন্টকে `verified` করার কোনো উপায় নেই; একটি অ্যাডমিন রিভিউ প্যানেল লাগবে।
6. **ব্যাকআপ ও রিস্টোর।** বর্তমান এক্সপোর্টে কাস্টমার ও প্রোডাক্ট নেই; সম্পূর্ণ ব্যাকআপ-রিস্টোর থাকলে ফোন হারালেও ডেটা ফেরত আনা যাবে।
7. **লোকাল ডেটা থেকে অনলাইন অ্যাকাউন্টে নেওয়া।** লগইন করার পর ফোনের পুরোনো হিসাব সার্ভারে তোলার একটি স্পষ্ট, সম্মতিভিত্তিক মাইগ্রেশন ধাপ রাখা দরকার; নিজে থেকে কিছু আপলোড হবে না।
8. **LMS-এর পরের ধাপ।** কুইজ, সার্টিফিকেট, সুরক্ষিত ভিডিও আর ইনস্টিটিউশনের হাজিরা/ফলাফল যোগ করা।
9. **কম দামের ফোনে পরীক্ষা।** ২–৪ GB RAM-এর ফোনে গতি আর মেমরি যাচাই করা দরকার; Redmi Turbo 4 Pro-তে পাস হওয়া মানে কম দামের ফোনেও ঠিক চলবে তা নয়।
10. **Sobkichu আর্কাইভ।** মাইগ্রেশন যাচাই হয়ে গেলে আপনার অনুমতি নিয়ে রিপোটি আর্কাইভ করা, যাতে ভুল করে সেখানে কাজ না হয়।
