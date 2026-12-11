# Marketplace and commerce architecture — draft

No connected marketplace or working payment provider was established by the audit. This document is the target and does not claim that checkout or settlement exists.

## Boundaries and lifecycle

A seller is an authorized organization membership, separate from the buyer's personal account; one user may be both. Verification and store publishing are auditable states. Public store/listing projections expose approved name, descriptions, images, prices, availability and public reviews, never cost, private customers, reports or notes. Tenant-scoped catalog/inventory is the source; a published listing is an intentional projection, with moderation and removal. Search/filter returns only public projections and respects visibility changes.

Cart contains items from one or multiple sellers; checkout validates current price, stock and fulfillment terms and creates separately scoped seller orders with immutable item/price snapshots and a buyer order grouping where necessary. Design reservation, expiry, cancellation and concurrent inventory behavior before implementation. Buyer and authorized seller see only their order projections. Orders, payment attempts, refunds, fulfillment, platform fees and seller settlement obligations are distinct state machines linked to finance. Retries use stable idempotency keys and atomic updates; verified provider callbacks, not the UI, authorize a real payment transition. Support return/cancellation and partial refunds linked to original order lines. Reviews need purchase/abuse policy; messaging requires authorized participation and moderation/retention controls.

## Required evidence and decisions

Test price changes at checkout, cross-seller leakage, one account as buyer/seller, duplicate payment callbacks, stock races, failed and partial refunds, unauthorized order lookup, fulfillment retries and financial reconciliation. Payment provider, marketplace legal role, tax, fee model, fund custody, settlement cadence and return rules require owner/legal decisions and any paid provider setup requires approval. Until integration and end-to-end verification, show no false paid, delivered or settled states.
