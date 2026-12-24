# Delivery log

What has been built, on branch `feature/unified-platform`, with the commits that carry it. Each batch passed Flutter CI (analysis, tests and debug APK) before it was reported to the owner; the latest run for any commit is on the repository's Actions page.

## Foundation (Dec 2026, before v1)

| Area | Commits |
|---|---|
| Sobkichu backend imported as `backend/`, history kept in Sobkichu | `f8efac8` |
| Daily cash close; barcodes, counter scanning, discounts, product editing | `20d0fdd`, `c0bafa3` |
| Full backup of every table and restore on a new phone | `032fe73`, `03d0d87` |
| Designed receipts, fee receipts, marksheets, prescriptions and certificates in the organization's style | `51c4d8f`, `b536b04` |
| Settings in three parts, app lock, own names for labels | `ad501a0` |
| Everything editable except finished money entries; change log | `a876ba0` |
| One theme across the app; screen tour | `53c05ed`, `1a8759f` |
| Returns, loyalty points, own page, staff PINs and permissions | `08854e8`, `267df16`, `3e490e8`, `627bc76` |
| Nonprofit and association tools; Google Calendar add | `f7e9e39`, `275e3aa` |

## Version 1 batch (Dec 23, 2026)

| Area | Commits |
|---|---|
| Class setup with seats, subjects and result sheet; institute type; signature image; switch organization | `c067fbd` |
| Learning centre: courses, lessons, quizzes, progress, completion certificate | `9baef32` |
| Hospital beds and ambulance; ID cards; dashboard parts per organization | `f01bb51`, `94422bc` |
| Admit cards; move a class up; dues list with reminders; move a patient's bed | `c351134`, `2eab587` |
| Release workflow; only the owner can leave an organization | `31192f6`, `a70bdc6` |
| Person photo; payment heads; fees for a whole class | `5d386c3`, `51f8443`, `3a8acf2` |
| Certificates, marksheet, result sheet and notices redesigned; calendar with routine and days off | `661d852` |
| LMS near the top of the dashboard; income by payment head; monthly fee per class | `3c975ac`, `3b2d8de` |
| Full person details and admission form; fixed prices for payment heads | `f14c02d`, `4425636` |
| Personal wallet | `5af85eb` |
| Saved signatories, signer per spot, blank line to sign by hand | `4cb0835` |
| New logo, app icon and opening screen; start choice (provide, use, own money); Songjog pass for members | `49136b2` |
| Course academy type | `4cb7fe1` |
| Discharge summary; yearly donor statement | `94cfac2` |

## After the v1 test build (Dec 24, 2026)

| Area | Commits |
|---|---|
| Standing discount or scholarship; printable fee book | `6a91b6e` |
| Grading scale editor | `49253f3`, `210dd4c` |
| Membership and appreciation certificates | `811e6d8` |
| Doctor list, serial number per doctor, serial slip | `4f42f6b` |
| Sizes and colours; barcode label sheets | `6f56ce6` |

## Not started (needs the server)

Online member login with a join code, Google sign-in, cloud sync and backup, online payments in sandbox, SMS gateway, online shop and course checkout. The server code is in `backend/` and has its own CI; it is not deployed.
