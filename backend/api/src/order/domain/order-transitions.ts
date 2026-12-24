/**
 * Who may move an order to which status, and when.
 *
 * Pure rules, no I/O, so they are tested exhaustively without a database.
 *
 * - A prepaid order (bKash, Nagad, escrow) is confirmed only by its payment
 *   settling (PaymentService); a merchant cannot mark it confirmed by hand.
 * - A cash-on-delivery order is confirmed by the merchant accepting it.
 * - A customer can cancel only before the merchant accepts.
 * - Once an advance has been paid, cancelling needs a refund, which has its
 *   own flow (not built yet), so a plain cancel is refused.
 */

import { OrderStatus } from '../order.repository';

export type OrderActor = 'merchant' | 'customer';

export interface TransitionFacts {
  readonly actor: OrderActor;
  readonly from: OrderStatus;
  readonly to: OrderStatus;
  readonly paymentMethod: string;
  readonly advancePaid: boolean;
}

/** null when allowed, otherwise the i18n error key. */
export type TransitionVerdict = null | string;

const MERCHANT_STEPS: Partial<Record<OrderStatus, readonly OrderStatus[]>> = {
  created: ['confirmed', 'cancelled'],
  awaiting_payment: ['cancelled'],
  confirmed: ['preparing', 'cancelled'],
  preparing: ['ready_for_pickup', 'cancelled'],
  ready_for_pickup: ['in_transit', 'delivered'],
  in_transit: ['delivered'],
};

const CUSTOMER_STEPS: Partial<Record<OrderStatus, readonly OrderStatus[]>> = {
  created: ['cancelled'],
  awaiting_payment: ['cancelled'],
};

export function decideTransition(facts: TransitionFacts): TransitionVerdict {
  const steps = facts.actor === 'merchant' ? MERCHANT_STEPS : CUSTOMER_STEPS;
  if (!(steps[facts.from] ?? []).includes(facts.to)) {
    return 'error.order.transition_not_allowed';
  }
  if (facts.to === 'confirmed' && facts.paymentMethod !== 'cod') {
    return 'error.order.confirmed_by_payment';
  }
  if (facts.to === 'cancelled' && facts.advancePaid) {
    return 'error.order.paid_needs_refund';
  }
  return null;
}

/** Statuses an actor can choose next, for the app to offer as buttons. */
export function nextStatuses(
  actor: OrderActor,
  from: OrderStatus,
  paymentMethod: string,
  advancePaid: boolean,
): OrderStatus[] {
  const steps = actor === 'merchant' ? MERCHANT_STEPS : CUSTOMER_STEPS;
  return (steps[from] ?? []).filter(
    (to) => decideTransition({ actor, from, to, paymentMethod, advancePaid }) === null,
  );
}
