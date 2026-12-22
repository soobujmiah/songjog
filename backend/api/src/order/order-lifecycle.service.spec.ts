/**
 * Order lists and status changes — service tests with in-memory fakes.
 *
 * Proves callers only reach their own orders, each side gets the right
 * next steps, every change is appended as a status event, and refused
 * changes write nothing.
 */

import { ConflictException, NotFoundException } from '@nestjs/common';

import { TransactionContext, UnitOfWork } from '../common/database/unit-of-work';
import { CatalogPort } from '../common/ports/catalog.port';

import { OrderLifecycleService } from './order-lifecycle.service';
import {
  LockedOrder,
  OrderRepository,
  OrderStatus,
  OrderSummaryRow,
  StatusEvent,
} from './order.repository';

const CUSTOMER = '22222222-2222-4222-8222-000000000001';
const STRANGER = '22222222-2222-4222-8222-000000000009';
const MERCHANT_ROLE = '33333333-3333-4333-8333-000000000003';
const OTHER_ROLE = '33333333-3333-4333-8333-000000000004';
const COD_ORDER = '55555555-5555-4555-8555-000000000001';
const PAID_ORDER = '55555555-5555-4555-8555-000000000002';
const LISTING = '44444444-4444-4444-8444-000000000001';

class FakeUow implements UnitOfWork {
  async withTransaction<T>(work: (tx: TransactionContext) => Promise<T>): Promise<T> {
    return work({ query: async () => [] });
  }
}

class FakeOrders extends OrderRepository {
  events: StatusEvent[] = [];
  orders = new Map<string, OrderSummaryRow>([
    [COD_ORDER, summary(COD_ORDER, 'cod', null)],
    [
      PAID_ORDER,
      summary(PAID_ORDER, 'bkash', new Date('2026-12-20T10:00:00Z'), 'confirmed'),
    ],
  ]);

  override async listForCustomer(_tx: TransactionContext, userId: string) {
    return [...this.orders.values()].filter((order) => order.customerUserId === userId);
  }

  override async listForMerchant(_tx: TransactionContext, roleId: string) {
    return [...this.orders.values()].filter((order) => order.merchantRoleId === roleId);
  }

  override async findSummary(_tx: TransactionContext, id: string) {
    return this.orders.get(id) ?? null;
  }

  override async lockOrder(
    _tx: TransactionContext,
    id: string,
  ): Promise<LockedOrder | null> {
    const order = this.orders.get(id);
    return order
      ? {
          id: order.id,
          customerUserId: order.customerUserId,
          merchantRoleId: order.merchantRoleId,
          status: order.status,
          paymentMethod: order.paymentMethod,
          advancePaidAt: order.advancePaidAt,
        }
      : null;
  }

  override async recordStatusEvent(_tx: TransactionContext, event: StatusEvent) {
    this.events.push(event);
    const order = this.orders.get(event.orderId)!;
    this.orders.set(event.orderId, { ...order, status: event.toStatus });
  }
}

function summary(
  id: string,
  paymentMethod: string,
  advancePaidAt: Date | null,
  status: OrderStatus = 'created',
): OrderSummaryRow {
  return {
    id,
    customerUserId: CUSTOMER,
    merchantRoleId: MERCHANT_ROLE,
    status,
    paymentMethod,
    totalBdt: '420.00',
    advanceAmountBdt: paymentMethod === 'cod' ? '0.00' : '420.00',
    advancePaidAt,
    deliveryDeadlineAt: null,
    createdAt: new Date('2026-12-20T09:00:00Z'),
    items: [{ listingId: LISTING, quantity: 1, unitPriceBdt: '420.00' }],
  };
}

const catalog: CatalogPort = {
  resolveCartLines: async () => [],
  listingTitles: async (ids) =>
    new Map(ids.map((id) => [id, { titleBn: 'চাল ৫ কেজি', titleEn: 'Rice 5 kg' }])),
};

function build() {
  const orders = new FakeOrders();
  return { orders, service: new OrderLifecycleService(new FakeUow(), orders, catalog) };
}

describe('OrderLifecycleService', () => {
  it('lists a customer their own orders with titles and what they may do', async () => {
    const { service } = build();
    const mine = await service.mine(CUSTOMER);
    expect(mine.map((order) => order.orderId).sort()).toEqual([COD_ORDER, PAID_ORDER]);
    const cod = mine.find((order) => order.orderId === COD_ORDER)!;
    expect(cod.items[0]).toMatchObject({ titleBn: 'চাল ৫ কেজি', quantity: 1 });
    expect(cod.nextStatuses).toEqual(['cancelled']);
    expect(await service.mine(STRANGER)).toEqual([]);
  });

  it('lists a merchant only the orders of the role they act as', async () => {
    const { service } = build();
    const orders = await service.forMerchant(MERCHANT_ROLE);
    expect(orders.find((order) => order.orderId === COD_ORDER)?.nextStatuses).toEqual([
      'confirmed',
      'cancelled',
    ]);
    expect(orders.find((order) => order.orderId === PAID_ORDER)?.nextStatuses).toEqual([
      'preparing',
    ]);
    expect(await service.forMerchant(OTHER_ROLE)).toEqual([]);
    expect(await service.forMerchant(null)).toEqual([]);
  });

  it('records a merchant accepting a COD order as a status event', async () => {
    const { service, orders } = build();
    const view = await service.changeStatus({
      userId: STRANGER,
      activeRoleId: MERCHANT_ROLE,
      orderId: COD_ORDER,
      to: 'confirmed',
    });
    expect(view.status).toBe('confirmed');
    expect(orders.events).toEqual([
      {
        orderId: COD_ORDER,
        fromStatus: 'created',
        toStatus: 'confirmed',
        actorRoleId: MERCHANT_ROLE,
        noteKey: 'order.event.accepted',
      },
    ]);
  });

  it('lets the customer cancel before acceptance, as a person', async () => {
    const { service, orders } = build();
    await service.changeStatus({
      userId: CUSTOMER,
      activeRoleId: null,
      orderId: COD_ORDER,
      to: 'cancelled',
    });
    expect(orders.events[0]).toMatchObject({ toStatus: 'cancelled', actorRoleId: null });
  });

  it('hides others’ orders and refuses disallowed moves without writing', async () => {
    const { service, orders } = build();
    await expect(
      service.changeStatus({
        userId: STRANGER,
        activeRoleId: OTHER_ROLE,
        orderId: COD_ORDER,
        to: 'cancelled',
      }),
    ).rejects.toBeInstanceOf(NotFoundException);
    await expect(
      service.changeStatus({
        userId: CUSTOMER,
        activeRoleId: null,
        orderId: COD_ORDER,
        to: 'delivered',
      }),
    ).rejects.toBeInstanceOf(ConflictException);
    await expect(
      service.changeStatus({
        userId: STRANGER,
        activeRoleId: MERCHANT_ROLE,
        orderId: PAID_ORDER,
        to: 'cancelled',
      }),
    ).rejects.toThrow('error.order.paid_needs_refund');
    expect(orders.events).toHaveLength(0);
  });
});
