# Business and financial architecture — initial baseline

Status: initial documentation review completed; financial implementation is not complete. Target invariants below supplement `../FINANCIAL_MODEL.md`; existing local behavior is described in [repository audit](REPOSITORY_AUDIT.md), not presumed compliant.

## Responsibilities

A shared finance domain records obligations, payments, allocations, expenses and corrections for retail, services, education and commerce. Business, education and marketplace modules own their domain workflows and send authorized, idempotent commands to finance; they retain links to resulting postings. A sale is not interchangeable with a tuition obligation, a payment or seller settlement. Record currency and historical item prices/costs on immutable posted entries. Unknown cost is unknown, not automatically zero profit.

Use exact integers for minor-unit currency and an explicitly scaled integer or exact decimal quantity. Specify allowed scale, rounding mode and point of rounding, bounds and currency exponent before coding; test fractional, negative correction, overflow and multi-line edge cases. Avoid binary floating point even in intermediate arithmetic. Use a transaction for business event, postings, allocations and relevant inventory movement; retry with stable idempotency keys, rejecting the same key with a different payload. Corrections, returns and refunds link back to originals; never silently replace posted records.

Receivables are not payables, received money is not revenue, refunds are not simply negative sales without cost/inventory/allocation effects, and net operating result is not gross profit. Define recognized revenue, cost of sales, operating expenses, fees, cash, discounts and unsettled liabilities by reporting period and currency. No claim of statutory accounting compliance follows from this design. A design review must determine when a double-entry ledger is required, including balanced posting rules and legacy mapping.

Marketplace captures seller order snapshots and separately represents buyer charges, platform fees, refunds and seller settlement obligations. Integrations must confirm payments from authenticated provider events with idempotent reconciliation; never infer actual payment or settlement from a client success screen. Public outputs omit internal cost and margin. Education creates fee obligations and links payments, discounts and scholarships to appropriate students and tenant, without exposing other students' data.

## Validation

Cover duplicate submissions, concurrent writes, atomic rollback, mixed missing costs, partial payment/allocation, refunds, reversals, inventory impacts, historical snapshots, multi-tenant isolation, period/timezone boundaries and reconciliation across reports. Resolve existing v3 floating quantities and mutable IDs through a documented migration strategy before asserting financial integrity.

## Lifecycle and accounting relationships

Draft business documents may be edited subject to permissions; posting validates tenant, currency, exact amounts and references, then records an immutable snapshot and atomic financial/inventory effects. A posted sale may generate a receivable and a stock movement; a payment creates a cash/bank movement and allocation, not new revenue. A purchase can create a payable and inventory/cost basis; an expense is distinguished from the cash movement that pays it. A return references original sale lines and reverses only eligible quantity/cost/receivable; a refund references payment allocations and is not marked paid merely because requested. All postings, allocations and corrections are tenant-scoped and idempotent. Offline queued actions are not described as server-posted until accepted.

Educational charges generate student fee obligations, discounts/scholarships and allocations through appropriate academic workflows; education owns the student relationship and finance owns accounting effects. Marketplace order owns seller/price snapshots, while finance separately records buyer payment, seller obligation, platform fee, refund and settlement. A buyer receives an authorized public invoice, never private cost/margin. Financial reports must separate revenue, cost of goods/services, gross profit, operating expense, net operating result, cash movement, receivable and payable. Missing cost propagates unknown status and cannot silently produce a complete profit number.

### Illustrative acceptance fixture

With all amounts in one currency's minor units and quantity one: a posted sale of 10,000 with known cost 6,000, a payment allocation of 4,000 and an operating expense of 1,000 yields revenue 10,000, gross profit 4,000, operating result 3,000, and remaining receivable 6,000 before any other activity. Cash movement depends on how the expense was paid and must be separately recorded; do not assume an expense always means cash paid. A partial return or refund must reference the original, respect remaining quantities/allocations and recompute each affected measure. This is an illustrative test oracle, not a claim of statutory accounting compliance.

## Cutover blockers

Choose quantity scale and rounding at a documented point, overflow behavior, currency exponent support, treatment of incomplete cost and the posting model before a finance migration. Keep original v1–v3 values, preserve the former computed totals, flag ambiguous binary-float conversion, and validate fixtures and rollback with a verified full backup. These choices can be decided in design review without a production commitment; jurisdiction-dependent tax and retention policy need owner input. See [decision alternatives](ARCHITECTURE_DECISIONS.md).
