# Education and LMS architecture — initial baseline

Education and LMS are first-class but no complete academic workflow is established in current source. `../CONNECTED_PARTICIPANT_MODEL.md` supplies earlier relationship intent. Schools, colleges, universities, madrasas, coaching, training, technical and professional providers share enrollment and authorization primitives without requiring all modules to be active.

## Domain model and flow

Institution configures academic sessions, departments, classes/sections/batches, subjects, teachers, timetables and grading schemes. Enrollment connects an institution-owned student relationship to a session and permitted account. Staff assignments limit attendance, assignments and grading; administrators approve membership and guardian links. Students see only permitted classes, materials, schedules, results, fees and notices. Verified guardians receive explicitly scoped dependent access, subject to applicable consent and local law. Store result publication and corrections as audited state transitions rather than overwriting history.

LMS independently manages course categories, draft/published courses, instructors, lessons and protected video/doc resources, enrollment, quizzes, assignments, progress and completion/certificates. Enrollment or entitlement and publication state gate access on the server; object storage downloads cannot rely on unguessable URLs alone. A school may enable physical academic management, LMS or both. Course purchases create obligations/payments through shared finance, not fabricated payment confirmation. Tuition, admission, scholarships, discounts and outstanding balances are linked to student and fee schedule, with corrections and payment allocations; do not force them into generic retail sales.

## Tests and decisions

Exercise invitation/approval, assigned vs unassigned teacher, multiple institutions, guardian access/revocation, sensitive student documents, grade publication/correction, fee allocation and LMS enrollment/paid access. Define child consent, record retention, academic grading rules, certificate authenticity, video delivery and accessibility before production. Unknown jurisdiction-dependent policies require owner/legal input.

## Planned workflows and state boundaries

- **Setup:** administrator creates academic session, department, class/section/batch and subject, and assigns teachers. Archived settings remain referenced by historical records. Student or parent account creation is not implicit in a local student profile.
- **Admission/enrollment:** institution collects minimal application and guardian information, reviews it, and explicitly enrolls a relationship for an academic session/class. An invitation is accepted by an authenticated verified account; a parent relationship is separately reviewed. Enrollment can be suspended or ended without deleting past results, fees or identity.
- **Attendance and teaching:** an assigned teacher records attendance against an actual class/session. Subsequent corrections include author/reason and preserve prior history. Teacher may manage only assigned subjects/students and separately granted actions; learner and verified guardian see only approved records.
- **Assessment:** assignments and examinations have draft, published and closed states; grades/results are reviewed and published to the authorized audience. Later corrections are audited and date/versioned. No published result should be silently overwritten or disclosed through a guessed document ID.
- **Fees:** admission and tuition create fee obligations associated with student/session. Scholarship/discount changes the obligation through traceable entries; payments allocate against eligible obligations. A refund or adjustment references the original payment/obligation and produces a finance effect. Finance totals must reconcile with student balance and authorized institution reports.
- **LMS:** instructor creates draft course, lessons and assessments; only an authorized publisher can publish. Learners enroll in free courses by policy or paid courses only after verified authorization. Progress and completion are per learner and course version; certificates require approved completion and a verifiable issuer record. Media access is permissioned even for a valid object URL.

## Interactions and open policies

`Identity → active institutional membership/relationship → assignment/enrollment → academic action` is checked server-side; verified guardian links are independent scopes, not general student impersonation. Student records and notifications stay institution-scoped. Education writes finance through obligation/payment commands and references resulting ledger records, not a retail sales form. LMS and academic setup can be enabled separately. Child consent age, records retention, grading frameworks and certificate/legal requirements depend on jurisdiction and owner review; until decided, avoid real production collection of sensitive child data.
