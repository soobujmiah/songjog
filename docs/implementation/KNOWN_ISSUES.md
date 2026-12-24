# Known issues and limits

Observations and risks in the current app, not a complete defect list. Absence from this list does not mean a feature is secure or finished.

| Priority | Issue | Follow-up |
|---|---|---|
| High | All data is on one phone. Losing the phone without a backup loses the data. | Remind owners to save backups from settings; cloud backup when the server runs. |
| High | A member's Songjog pass is a copy at the time it was sent; it does not update by itself. | Live updates through the server with a join code. |
| High | No server-side authorization exists yet, because nothing is online. | Server-enforced organization isolation and tests before any connected feature. |
| High | Payment gateways, SMS gateway and Google sign-in are not connected. | Sandbox adapters need the owner's sandbox credentials; live keys need owner approval. |
| Medium | Staff PINs (4 to 6 digits, salted SHA-256, 30-second wait after 5 wrong tries) are a counter lock; someone with the phone's files could try every PIN. | Move staff sign-in to the server. |
| Medium | Diagnostic export filters known keys; free text in errors can still hold sensitive values. | Shared only when the owner chooses; add free-text redaction. |
| Medium | Quick sale saves the sale and then takes stock in a second step; if the stock step fails, the sale stays and the failure is logged. | One transaction for sale and stock. |
| Medium | Printed pages are pictures inside a PDF (text is not selectable); no Bluetooth receipt printer yet. | Add a Bluetooth printer path if owners need it. |
| Medium | Session tokens would be kept in shared preferences. | Move to Android Keystore-backed storage before a connected release. |
| Low | Courses, class setup, beds, payment heads, holidays, signatories, the personal book and member passes are JSON in the settings table, not their own tables. | Move to tables if lists grow large. |
| Low | Moving a patient to another bed charges any part of a day as a day in each bed. | Let the owner waive a day if needed. |
| Low | The dues reminder opens the phone's messages app with a ready text; the owner sends it. | SMS gateway with the owner's account when the server runs. |
| Low | The personal wallet uses the standard category list; own categories are not editable yet. | Category editor. |
| Low | Sizes and colours are made as separate products; there is no single parent product with combined stock. | Group variants under one product if owners need combined reports. |
| Low | Doctors, appointment-to-doctor links, standing discounts and the grading scale are JSON in the settings table. | Move to tables with the server. |
| Low | A label sheet prints one page of 24 labels at a time. | Several pages in one go if owners need it. |
