# Account type review with the owner

The owner asked (2026-12-23) to go through every account category and type one at a time: what each gets now, what it should get, and what was missed. This file records each answer and the cross-cutting decisions that came out of the review. Status of the code itself lives in [PHASE_TRACKER.md](PHASE_TRACKER.md); this file is the agreed scope.

Legend: **Agreed** means the owner approved the list; "+" items are additions the owner asked for. Nothing here is built unless the tracker says so.

## Cross-cutting decisions

| Decision | Owner's direction | State |
|---|---|---|
| One app, role-based | Users and service providers use the same app; it behaves by role. No separate apps. | Accounts with many memberships exist (migration 005). |
| Shared core for every type | Staff, attendance and salaries; rent, daily and other expense heads; monthly, quarterly, half-yearly and yearly reports. One accounts engine, not one per type. | Built and tested (accounts report, expense heads, staff pay). |
| Public page for every account | Everything a business's own website would give it, inside Songjog: about, photos, hours, location, contact, products or services, ordering or booking. Attractive, business-oriented, customizable (logo, cover, colour, tagline, call and WhatsApp buttons, featured items, offers, gallery, reviews). | Page data, publishing and search on the server (migration 008). App screens and sections next. |
| Role-based staff accounts | The owner opens staff accounts (for example a receptionist) with permissions fitted to the institution. Staff cannot change money or records. Some data is fixed for everyone, owner included (receipts, payments, certificate serials, published results); corrections are reversal entries with an audit trail. | Planned. Money records are already append-only. |
| Customizable everywhere | Users can rename terms (student, patient, customer, product), categories, expense heads and services; text can be styled (bold, italic, highlight, fonts) wherever it is customizable. Interface text stays pure: Bangla in Bangla letters with common words, English fully English. What users type is their own data. | Expense heads accept owner-typed names; the rest is planned. |
| Google services for everyone | Every type, institution and service can connect Google Calendar (appointments and reminders), Drive (files and documents) and Photos (pick images), and other Google services. Sensitive permissions need Google's app verification before public launch; testers can use them before that. | Planned, shared core feature. |
| Hosting | Dec 23: server work is closed for now. Everything is tested on the phone without login; paid hosting will be bought once the product is ready. The free Render and Neon setup and the Google Cloud scripts stay in `backend/deploy` for that day. | Closed until the owner reopens it. |
| Learning hub per category | Each category gets a place to learn its skills (for example farming know-how for farmers), filled gradually by the Songjog team. Not needed now; keep in the plan. | Planned. Will reuse the LMS (platform-published courses and articles tagged by category). |
| Course fees | Long courses take "একাডেমিক ফি", never "কিস্তি". | Done in app copy. |
| Seller verification | Platform admins review seller NID by hand until an automated check exists. | Built (migration 006). |
| Lesson media | Files on Google Drive for now; YouTube lessons play in the app with Songjog's own controls. YouTube's logo stays, as its rules require. | Built. |

## Types

| # | Type | Agreed scope |
|---|---|---|
| 1 | General shop | POS, receipts, stock, purchases, expenses, customer dues, accounts summary. + customer records, staff and salaries, expense heads, calculator, everything a shop needs. |
| 2 | Retail | Its own setup, separate from the general shop: barcode quick checkout, discounts and offers, returns and exchanges, loyalty points, daily cash close. |
| 3 | Wholesale | Price tiers, carton/dozen/bag to piece units, credit limits per retailer, delivery challan and invoices, pre-orders. + anything else useful. |
| 4 | Restaurant | Tables, menu with sizes and add-ons, kitchen tickets, dine-in/parcel/delivery, ingredient stock per dish, split bills, service charge and tips. + online food orders from the published menu. |
| 5 | Pharmacy | Brand and generic names with strength and form, generic search for alternatives, batch and expiry with first-expiry-first-out, strip/box/piece units, prescription-only flags, drug licence on receipts, supplier dues and expired returns. + research for more. Online medicine sales only after DGDA licence verification. One pharmacy module shared with hospitals that run a pharmacy. |
| 6 | Mobile recharge and MFS | Operator and agent balances, cash in/out with commission, daily reconciliation, commission reports, low balance alerts. Records only; the app never performs a recharge or transfer. + useful extras (frequent numbers, duplicate recharge warning). |
| 7 | Online business | Orders taken from messages, delivery charge zones, courier and tracking, cash-on-delivery reconciliation, returns, storefront in the marketplace. Courier integrations need the courier's keys; manual entry first. |
| 8 | Manufacturing | Raw materials, recipes (bill of materials), production batches, cost per unit, wholesale orders, wastage. + daily production log by shift, line and worker. |
| 9 | Agriculture and farming | Land/shed and season accounts, livestock counts and events, feed and vaccine reminders, daily milk/egg/crop output, sales to wholesalers. + daily retail selling. |
| 10 | Service | Service list with price and duration, booking and assignment, job orders (tailor measurements, laundry lists), advance and due, staff commission, reminders. Fully customizable. |
| 11 | Professional service | Clients and cases or projects, time tracking and hourly billing, agreements and stage-based invoices, appointments, document links. + more, at the most professional standard. |
| 12 | Computer and mobile service | **Agreed.** Repair job cards (device, model, IMEI or serial, fault, accessories taken in), estimate and customer consent before work, parts drawn from stock onto the bill, technician assignment and commission, job status (received, in progress, waiting for parts, ready, returned) with an SMS or WhatsApp note when ready, repair warranty and lookup of the earlier job, delivery receipt, reminders for devices not collected, accessory sales through the POS. Device passwords and patterns are never stored. |
| 13 | Printing and digital | **Agreed.** Per-page price list (black and white or colour, A4 or legal, one or both sides) with page-count counter sales, job orders for banners, cards and binding (design approval, advance and due, delivery date), paper and ink stock used per job with low-stock warnings, online services (job applications, form filling, tickets) with the government fee kept apart from the service charge so the fee is not counted as income, ready and uncollected reminders, daily pages, jobs and income. |
| 14 | Institution (general) | **Agreed.** Member or service-user register (photo, phone, address, ID number, printable ID card), departments or groups, attendance for members and staff, fee or subscription collection with receipts, dues list and reminders, notices and events for everyone or one group, important documents as Google Drive links, plus the shared core (staff, pay, expenses, reports) and the public page. |
| 15 | School | **Agreed, plus everything a school usually needs.** Built: notices, class routine, exams with marks, GPA and merit list, marksheets, certificates, attendance, fee collection. Adding: online admission from the school's page with review and enrolment, student profiles (class, section, roll, guardian, photo, ID card), absence SMS to guardians, academic fees by head (monthly, exam, session) with dues and receipts, results guardians see in the app, homework and diary, transfer certificates, library lending. Also, as the owner asked for whatever else schools need: admit cards and seat plans, class tests, syllabus and lesson plans, academic calendar and events, parent-teacher meetings, transport routes and fees, hostel, scholarships and fee waivers, bulk SMS, an asset register, co-curricular activities and alumni. Teachers and staff use the shared core. |
| 16 | College | **Agreed.** Everything a school has, plus groups (science, business studies, humanities) and optional subject choice, semesters and credit-based CGPA for honours and degree, board or university registration numbers and form fill-up fees, practical and in-course marks kept apart, and merit-list admission (apply, publish the list, confirm). |
| 17 | Coaching centre | Not reviewed yet. |
| 18 | Training centre | Not reviewed yet. |
| 19 | Healthcare institution | Owner added: ambulance service, bed booking with a ward/cabin/bed map, admissions and discharge, bed charges on the bill, receptionist and other staff roles, an in-house pharmacy. Full review pending. |
| 20 | Nonprofit | Not reviewed yet. |
| 21 | Association | Not reviewed yet. |
| 22 | Other | Owner picks the modules (built). Not reviewed yet. |
