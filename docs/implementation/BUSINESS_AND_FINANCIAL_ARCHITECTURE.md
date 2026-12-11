# Business and financial architecture — draft

Status: IN_PROGRESS. Target invariants below supplement `../FINANCIAL_MODEL.md`; existing local behavior is described in [repository audit](REPOSITORY_AUDIT.md), not presumed compliant.

## Responsibilities

A shared finance domain records obligations, payments, allocations, expenses and corrections for retail, services, education and commerce. Business, education and marketplace modules own their domain workflows and send authorized, idempotent commands to finance; they retain links to resulting postings. A sale is not interchangeable with a tuition obligation, a payment or seller settlement. Record currency and historical item prices/costs on immutable posted entries. Unknown cost is unknown, not automatically zero profit.

Use exact integers for minor-unit currency and an explicitly scaled integer or exact decimal quantity. Specify allowed scale, rounding mode and point of rounding, bounds and currency exponent before coding; test fractional, negative correction, overflow and multi-line edge cases. Avoid binary floating point even in intermediate arithmetic. Use a transaction for business event, postings, allocations and relevant inventory movement; retry with stable idempotency keys, rejecting the same key with a different payload. Corrections, returns and refunds link back to originals; never silently replace posted records.

Receivables are not payables, received money is not revenue, refunds are not simply negative sales without cost/inventory/allocation effects, and net operating result is not gross profit. Define recognized revenue, cost of sales, operating expenses, fees, cash, discounts and unsettled liabilities by reporting period and currency. No claim of statutory accounting compliance follows from this design. A design review must determine when a double-entry ledger is required, including balanced posting rules and legacy mapping.

Marketplace captures seller order snapshots and separately represents buyer charges, platform fees, refunds and seller settlement obligations. Integrations must confirm payments from authenticated provider events with idempotent reconciliation; never infer actual payment or settlement from a client success screen. Public outputs omit internal cost and margin. Education creates fee obligations and links payments, discounts and scholarships to appropriate students and tenant, without exposing other students' data.

## Validation

Cover duplicate submissions, concurrent writes, atomic rollback, mixed missing costs, partial payment/allocation, refunds, reversals, inventory impacts, historical snapshots, multi-tenant isolation, period/timezone boundaries and reconciliation across reports. Resolve existing v3 floating quantities and mutable IDs through a documented migration strategy before asserting financial integrity.
