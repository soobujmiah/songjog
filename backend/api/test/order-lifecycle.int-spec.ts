/**
 * Order lists and status changes — INTEGRATION test against real
 * PostgreSQL, on the seeded marketplace data.
 *
 * Proves a COD order walks from created to delivered with one appended
 * status event per step (compliance row C10), lists for both sides read
 * real rows with listing titles, and a refused change writes nothing.
 *
 * Skips itself when DATABASE_URL is absent. CI always provides one.
 */

import { Pool } from 'pg';

import { CatalogAdapter } from '../src/catalog/catalog.adapter';
import { CatalogRepository } from '../src/catalog/catalog.repository';
import { PgUnitOfWork } from '../src/common/database/pg-unit-of-work';
import { MerchantAdapter } from '../src/identity/merchant.adapter';
import { LocationAdapter } from '../src/location/location.adapter';
import { NotificationAdapter } from '../src/notification/notification.adapter';
import { NotificationRepository } from '../src/notification/notification.repository';
import { OrderLifecycleService } from '../src/order/order-lifecycle.service';
import { OrderRepository } from '../src/order/order.repository';
import { OrderService } from '../src/order/order.service';

const DATABASE_URL = process.env.DATABASE_URL;
const describeIfDb = DATABASE_URL ? describe : describe.skip;

describeIfDb('order lifecycle against real PostgreSQL', () => {
  // Seeded ids from .devcontainer/seed.sql
  const CUSTOMER = '22222222-2222-4222-8222-000000000001';
  const DHAKA = '11111111-1111-4111-8111-000000000001';
  const BULB = '44444444-4444-4444-8444-000000000004'; // 180.00, ready

  let pool: Pool;
  let checkout: OrderService;
  let lifecycle: OrderLifecycleService;
  let merchant: string;
  const created: string[] = [];

  beforeAll(async () => {
    pool = new Pool({ connectionString: DATABASE_URL });
    const uow = new PgUnitOfWork(pool);
    const catalog = new CatalogAdapter(new CatalogRepository(pool));
    checkout = new OrderService(
      catalog,
      new LocationAdapter(pool),
      new MerchantAdapter(pool),
      uow,
      new NotificationAdapter(new NotificationRepository()),
      new OrderRepository(),
    );
    lifecycle = new OrderLifecycleService(uow, new OrderRepository(), catalog);
    const owner = await pool.query<{ owner_role_id: string }>(
      'SELECT owner_role_id FROM listing WHERE id = $1',
      [BULB],
    );
    merchant = owner.rows[0].owner_role_id;
  });

  afterAll(async () => {
    for (const orderId of created) {
      await pool.query('DELETE FROM notification_outbox WHERE order_id = $1', [orderId]);
      await pool.query('DELETE FROM transaction WHERE order_id = $1', [orderId]);
      await pool.query('DELETE FROM order_status_event WHERE order_id = $1', [orderId]);
      await pool.query('DELETE FROM order_item WHERE order_id = $1', [orderId]);
      await pool.query('DELETE FROM app_order WHERE id = $1', [orderId]);
    }
    await pool?.end();
  });

  async function codOrder(): Promise<string> {
    const result = await checkout.createOrder({
      customerUserId: CUSTOMER,
      merchantRoleId: merchant,
      deliveryLocationId: DHAKA,
      paymentMethod: 'cod',
      lines: [{ listingId: BULB, quantity: 1 }],
      requestedAdvance: 0,
      deliveryFee: 0,
    });
    created.push(result.orderId);
    return result.orderId;
  }

  it('walks a COD order to delivery with one event per step', async () => {
    const orderId = await codOrder();

    const listed = (await lifecycle.forMerchant(merchant)).find(
      (order) => order.orderId === orderId,
    );
    expect(listed?.nextStatuses).toEqual(['confirmed', 'cancelled']);
    expect(listed?.items[0].titleBn).toBeTruthy();
    expect(listed?.items[0].unitPriceBdt).toBe('180.00');

    for (const to of ['confirmed', 'preparing', 'ready_for_pickup', 'delivered'] as const) {
      const view = await lifecycle.changeStatus({
        userId: CUSTOMER,
        activeRoleId: merchant,
        orderId,
        to,
      });
      expect(view.status).toBe(to);
    }

    const events = await pool.query<{ to_status: string; actor_role_id: string | null }>(
      `SELECT to_status::text AS to_status, actor_role_id
         FROM order_status_event WHERE order_id = $1 ORDER BY occurred_at, id`,
      [orderId],
    );
    expect(events.rows.map((row) => row.to_status)).toEqual([
      'created',
      'confirmed',
      'preparing',
      'ready_for_pickup',
      'delivered',
    ]);
    expect(events.rows.slice(1).every((row) => row.actor_role_id === merchant)).toBe(true);

    const mine = await lifecycle.mine(CUSTOMER);
    expect(mine.find((order) => order.orderId === orderId)?.status).toBe('delivered');
  });

  it('lets the customer cancel before acceptance and then refuses more moves', async () => {
    const orderId = await codOrder();
    await lifecycle.changeStatus({
      userId: CUSTOMER,
      activeRoleId: null,
      orderId,
      to: 'cancelled',
    });
    await expect(
      lifecycle.changeStatus({
        userId: CUSTOMER,
        activeRoleId: merchant,
        orderId,
        to: 'confirmed',
      }),
    ).rejects.toThrow('error.order.transition_not_allowed');

    const events = await pool.query(
      'SELECT count(*)::int AS n FROM order_status_event WHERE order_id = $1',
      [orderId],
    );
    expect(events.rows[0].n).toBe(2);
  });
});
