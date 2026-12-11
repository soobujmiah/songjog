# Marketplace and commerce architecture — initial baseline

No connected marketplace or working payment provider was established by the audit. This document is the target and does not claim that checkout or settlement exists.

## Boundaries and lifecycle

A seller is an authorized organization membership, separate from the buyer's personal account; one user may be both. Verification and store publishing are auditable states. Public store/listing projections expose approved name, descriptions, images, prices, availability and public reviews, never cost, private customers, reports or notes. Tenant-scoped catalog/inventory is the source; a published listing is an intentional projection, with moderation and removal. Search/filter returns only public projections and respects visibility changes.

Cart contains items from one or multiple sellers; checkout validates current price, stock and fulfillment terms and creates separately scoped seller orders with immutable item/price snapshots and a buyer order grouping where necessary. Design reservation, expiry, cancellation and concurrent inventory behavior before implementation. Buyer and authorized seller see only their order projections. Orders, payment attempts, refunds, fulfillment, platform fees and seller settlement obligations are distinct state machines linked to finance. Retries use stable idempotency keys and atomic updates; verified provider callbacks, not the UI, authorize a real payment transition. Support return/cancellation and partial refunds linked to original order lines. Reviews need purchase/abuse policy; messaging requires authorized participation and moderation/retention controls.

## Required evidence and decisions

Test price changes at checkout, cross-seller leakage, one account as buyer/seller, duplicate payment callbacks, stock races, failed and partial refunds, unauthorized order lookup, fulfillment retries and financial reconciliation. Payment provider, marketplace legal role, tax, fee model, fund custody, settlement cadence and return rules require owner/legal decisions and any paid provider setup requires approval. Until integration and end-to-end verification, show no false paid, delivered or settled states.

## Planned transitions and controls

1. **Seller and publication:** organization applies for seller status; verification and moderation states determine whether an authorized listing can be published. Listing creation requires the seller's permission, price and availability validation, and an intentional public projection. Suspension removes future discoverability without deleting order evidence.
2. **Cart and quote:** buyer may add products/services from multiple stores; cart is not a reservation or payment. Checkout validates each seller, inventory, price, taxes/charges and fulfillment options server-side and displays a quote. Price/availability changes require renewed buyer confirmation rather than silently charging new terms.
3. **Order creation:** commit seller-scoped orders and snapshots under an idempotent buyer operation. Inventory reservation and expiration policy must be atomic with order state where applicable. A multi-seller grouping cannot grant sellers access to other sellers' lines or buyer-private data beyond fulfillment need.
4. **Payment and fulfillment:** record payment attempts separately from order state; only a verified provider callback/server verification marks a real payment. Replays are idempotent. Fulfillment records and tracking use an integration adapter; unavailable provider must not be represented as shipped or paid.
5. **Returns and refund:** authorize buyer/seller action by order and policy, reference exact lines, quantities and original allocations, cap refundable amounts and record refund status separately from provider confirmation. Preserve original sale and cost/stock snapshots; verified refunds generate finance reversals/adjustments.
6. **Settlement and support:** platform fees, seller earnings, refunds and liabilities are distinct from settlement execution. Reconcile them against authenticated provider statements. Reviews require an explicit abuse/eligibility policy; conversation membership follows the order and is tenant-aware.

Provider, custody, tax, return windows and settlement cadence remain owner/legal decisions; policy must be versioned on the order. Test concurrency, reservation expiry, duplicate callback, multi-seller privacy, partial refund and failed delivery before considering the corresponding workflow accepted.
