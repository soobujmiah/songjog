/**
 * Order repository.
 *
 * `order` owns app_order, order_item and order_status_event
 * (docs/architecture/backend-modules.md ownership table).
 *
 * Every method takes a TransactionContext rather than reaching for a pool
 * connection. That is deliberate: it makes it impossible to write half an
 * order outside a transaction, which is how Order/Transaction desync
 * happens in practice.
 */

import { Injectable } from '@nestjs/common';

import { TransactionContext } from '../common/database/unit-of-work';

export type OrderStatus =
  | 'created'
  | 'awaiting_payment'
  | 'confirmed'
  | 'preparing'
  | 'ready_for_pickup'
  | 'in_transit'
  | 'delivered'
  | 'cancelled'
  | 'refund_requested'
  | 'refunded';

export interface NewOrderItem {
  readonly listingId: string;
  readonly quantity: number;
  readonly unitPriceBdt: string;
  readonly readyToShipAtOrder: boolean;
}

export interface NewOrderRecord {
  readonly customerUserId: string;
  readonly merchantRoleId: string;
  readonly deliveryLocationId: string;
  readonly paymentMethod: string;
  readonly subtotalBdt: string;
  readonly deliveryFeeBdt: string;
  readonly totalBdt: string;
  readonly advanceAmountBdt: string;
  readonly advanceCapBdt: string;
  readonly isEscrow: boolean;
  readonly allItemsReadyToShip: boolean;
  readonly isSameCity: boolean;
  readonly items: readonly NewOrderItem[];
}

export interface StatusEvent {
  readonly orderId: string;
  readonly fromStatus: OrderStatus | null;
  readonly toStatus: OrderStatus;
  readonly actorRoleId: string | null;
  /** i18n key, never free English text. */
  readonly noteKey: string | null;
}

export interface PendingTransaction {
  readonly orderId: string;
  readonly method: string;
  readonly amountBdt: string;
  readonly isAdvance: boolean;
}


export interface OrderSummaryRow {
  readonly id: string;
  readonly customerUserId: string;
  readonly merchantRoleId: string;
  readonly status: OrderStatus;
  readonly paymentMethod: string;
  readonly totalBdt: string;
  readonly advanceAmountBdt: string;
  readonly advancePaidAt: Date | null;
  readonly deliveryDeadlineAt: Date | null;
  readonly createdAt: Date;
  readonly items: ReadonlyArray<{
    readonly listingId: string;
    readonly quantity: number;
    readonly unitPriceBdt: string;
  }>;
}

export interface LockedOrder {
  readonly id: string;
  readonly customerUserId: string;
  readonly merchantRoleId: string;
  readonly status: OrderStatus;
  readonly paymentMethod: string;
  readonly advancePaidAt: Date | null;
}

interface SummaryDbRow {
  id: string;
  customer_user_id: string;
  merchant_role_id: string;
  status: OrderStatus;
  payment_method: string;
  total_bdt: string;
  advance_amount_bdt: string;
  advance_paid_at: Date | null;
  delivery_deadline_at: Date | null;
  created_at: Date;
  items: Array<{ listingId: string; quantity: number; unitPriceBdt: string }> | null;
}

const SUMMARY_SELECT = `
  SELECT o.id, o.customer_user_id, o.merchant_role_id, o.status, o.payment_method,
         o.total_bdt::text AS total_bdt,
         o.advance_amount_bdt::text AS advance_amount_bdt,
         o.advance_paid_at, o.delivery_deadline_at, o.created_at,
         (SELECT json_agg(json_build_object(
                   'listingId', i.listing_id,
                   'quantity', i.quantity,
                   'unitPriceBdt', i.unit_price_bdt::text) ORDER BY i.id)
            FROM order_item i WHERE i.order_id = o.id) AS items
    FROM app_order o`;

function toSummary(row: SummaryDbRow): OrderSummaryRow {
  return {
    id: row.id,
    customerUserId: row.customer_user_id,
    merchantRoleId: row.merchant_role_id,
    status: row.status,
    paymentMethod: row.payment_method,
    totalBdt: row.total_bdt,
    advanceAmountBdt: row.advance_amount_bdt,
    advancePaidAt: row.advance_paid_at,
    deliveryDeadlineAt: row.delivery_deadline_at,
    createdAt: row.created_at,
    items: row.items ?? [],
  };
}

@Injectable()
export class OrderRepository {
  async insertOrder(tx: TransactionContext, record: NewOrderRecord): Promise<string> {
    const rows = await tx.query<{ id: string }>(
      `INSERT INTO app_order (
         customer_user_id, merchant_role_id, delivery_location_id,
         status, payment_method,
         subtotal_bdt, delivery_fee_bdt, total_bdt,
         advance_amount_bdt, advance_cap_bdt,
         is_escrow, all_items_ready_to_ship, is_same_city
       ) VALUES ($1,$2,$3,'created',$4,$5,$6,$7,$8,$9,$10,$11,$12)
       RETURNING id`,
      [
        record.customerUserId,
        record.merchantRoleId,
        record.deliveryLocationId,
        record.paymentMethod,
        record.subtotalBdt,
        record.deliveryFeeBdt,
        record.totalBdt,
        record.advanceAmountBdt,
        record.advanceCapBdt,
        record.isEscrow,
        record.allItemsReadyToShip,
        record.isSameCity,
      ],
    );

    return rows[0].id;
  }

  async insertItems(
    tx: TransactionContext,
    orderId: string,
    items: readonly NewOrderItem[],
  ): Promise<void> {
    for (const item of items) {
      await tx.query(
        `INSERT INTO order_item (
           order_id, listing_id, quantity, unit_price_bdt, ready_to_ship_at_order
         ) VALUES ($1,$2,$3,$4,$5)`,
        [
          orderId,
          item.listingId,
          item.quantity,
          item.unitPriceBdt,
          item.readyToShipAtOrder,
        ],
      );
    }
  }

  /**
   * Append a status event.
   *
   * Append-only by design: the timeline is retained evidence and must be
   * producible to government entities on request (compliance row C10).
   * Status is never updated by overwriting a single column.
   */
  async recordStatusEvent(tx: TransactionContext, event: StatusEvent): Promise<void> {
    await tx.query(
      `INSERT INTO order_status_event (
         order_id, from_status, to_status, actor_role_id, note_key
       ) VALUES ($1,$2,$3,$4,$5)`,
      [event.orderId, event.fromStatus, event.toStatus, event.actorRoleId, event.noteKey],
    );

    await tx.query(`UPDATE app_order SET status = $2, updated_at = now() WHERE id = $1`, [
      event.orderId,
      event.toStatus,
    ]);
  }

  /**
   * Insert the pending Transaction alongside the Order.
   *
   * Written inside the SAME transaction as the order (master prompt
   * Section 8): a payment record and an order must never be able to desync.
   */
  async insertPendingTransaction(
    tx: TransactionContext,
    payment: PendingTransaction,
  ): Promise<void> {
    await tx.query(
      `INSERT INTO transaction (order_id, method, amount_bdt, status, is_advance)
       VALUES ($1,$2,$3,'pending',$4)`,
      [payment.orderId, payment.method, payment.amountBdt, payment.isAdvance],
    );
  }

  /**
   * Stamp the regulated delivery clock (compliance row C4).
   *
   * Called when the advance payment settles, in the same transaction as the
   * settlement write. The 5/10-day window is passed in from the domain layer
   * rather than computed in SQL, so there is one implementation of the rule.
   */
  async stampDeliveryClock(
    tx: TransactionContext,
    orderId: string,
    advancePaidAt: Date,
    deadlineAt: Date,
  ): Promise<void> {
    await tx.query(
      `UPDATE app_order
          SET advance_paid_at = $2, delivery_deadline_at = $3, updated_at = now()
        WHERE id = $1`,
      [orderId, advancePaidAt, deadlineAt],
    );
  }

  /** A customer's orders, newest first. */
  async listForCustomer(
    tx: TransactionContext,
    customerUserId: string,
    limit: number,
  ): Promise<OrderSummaryRow[]> {
    const rows = await tx.query<SummaryDbRow>(
      `${SUMMARY_SELECT}
        WHERE o.customer_user_id = $1
        ORDER BY o.created_at DESC LIMIT $2`,
      [customerUserId, limit],
    );
    return rows.map(toSummary);
  }

  /** A merchant role's orders, newest first. */
  async listForMerchant(
    tx: TransactionContext,
    merchantRoleId: string,
    limit: number,
  ): Promise<OrderSummaryRow[]> {
    const rows = await tx.query<SummaryDbRow>(
      `${SUMMARY_SELECT}
        WHERE o.merchant_role_id = $1
        ORDER BY o.created_at DESC LIMIT $2`,
      [merchantRoleId, limit],
    );
    return rows.map(toSummary);
  }

  async findSummary(
    tx: TransactionContext,
    orderId: string,
  ): Promise<OrderSummaryRow | null> {
    const rows = await tx.query<SummaryDbRow>(`${SUMMARY_SELECT} WHERE o.id = $1`, [
      orderId,
    ]);
    return rows[0] ? toSummary(rows[0]) : null;
  }

  /** Locks the order row so two status changes cannot race. */
  async lockOrder(tx: TransactionContext, orderId: string): Promise<LockedOrder | null> {
    const rows = await tx.query<{
      id: string;
      customer_user_id: string;
      merchant_role_id: string;
      status: OrderStatus;
      payment_method: string;
      advance_paid_at: Date | null;
    }>(
      `SELECT id, customer_user_id, merchant_role_id, status, payment_method,
              advance_paid_at
         FROM app_order WHERE id = $1 FOR UPDATE`,
      [orderId],
    );
    const row = rows[0];
    return row
      ? {
          id: row.id,
          customerUserId: row.customer_user_id,
          merchantRoleId: row.merchant_role_id,
          status: row.status,
          paymentMethod: row.payment_method,
          advancePaidAt: row.advance_paid_at,
        }
      : null;
  }
}
