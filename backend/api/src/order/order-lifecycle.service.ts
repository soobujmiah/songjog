/**
 * Order lists and status changes after checkout.
 *
 * Separate from OrderService, which owns the compliance-heavy creation
 * path. Every decision uses ids from the verified session: a customer sees
 * and cancels only their own orders, a merchant only orders placed with the
 * role they are acting as. Someone else's order reads as not found, so ids
 * do not leak.
 *
 * Status changes are appended to order_status_event (compliance row C10)
 * through OrderRepository.recordStatusEvent, inside one transaction with a
 * row lock, so two taps cannot both move the same order.
 */

import { ConflictException, Inject, Injectable, NotFoundException } from '@nestjs/common';

import { UNIT_OF_WORK, UnitOfWork } from '../common/database/unit-of-work';
import { CATALOG_PORT, CatalogPort, ListingTitle } from '../common/ports/catalog.port';

import { decideTransition, nextStatuses, OrderActor } from './domain/order-transitions';
import { OrderRepository, OrderStatus, OrderSummaryRow } from './order.repository';

export interface OrderView {
  readonly orderId: string;
  readonly status: OrderStatus;
  readonly paymentMethod: string;
  readonly totalBdt: string;
  readonly advanceAmountBdt: string;
  readonly deliveryDeadlineAt: Date | null;
  readonly createdAt: Date;
  readonly merchantRoleId: string;
  readonly items: ReadonlyArray<{
    readonly listingId: string;
    readonly titleBn: string | null;
    readonly titleEn: string | null;
    readonly quantity: number;
    readonly unitPriceBdt: string;
  }>;
  /** What this caller may move the order to next. */
  readonly nextStatuses: OrderStatus[];
}

export interface ChangeStatusCommand {
  readonly userId: string;
  readonly activeRoleId: string | null;
  readonly orderId: string;
  readonly to: OrderStatus;
}

const LIST_LIMIT = 50;

const NOTE_KEYS: Partial<Record<OrderStatus, string>> = {
  confirmed: 'order.event.accepted',
  preparing: 'order.event.preparing',
  ready_for_pickup: 'order.event.ready_for_pickup',
  in_transit: 'order.event.in_transit',
  delivered: 'order.event.delivered',
  cancelled: 'order.event.cancelled',
};

@Injectable()
export class OrderLifecycleService {
  constructor(
    @Inject(UNIT_OF_WORK) private readonly uow: UnitOfWork,
    private readonly orders: OrderRepository,
    @Inject(CATALOG_PORT) private readonly catalog: CatalogPort,
  ) {}

  async mine(userId: string): Promise<OrderView[]> {
    const rows = await this.uow.withTransaction((tx) =>
      this.orders.listForCustomer(tx, userId, LIST_LIMIT),
    );
    return this.views(rows, 'customer');
  }

  async forMerchant(activeRoleId: string | null): Promise<OrderView[]> {
    if (!activeRoleId) {
      return [];
    }
    const rows = await this.uow.withTransaction((tx) =>
      this.orders.listForMerchant(tx, activeRoleId, LIST_LIMIT),
    );
    return this.views(rows, 'merchant');
  }

  async changeStatus(command: ChangeStatusCommand): Promise<OrderView> {
    const result = await this.uow.withTransaction(async (tx) => {
      const order = await this.orders.lockOrder(tx, command.orderId);
      const actor = order ? this.actorFor(order, command) : null;
      if (!order || !actor) {
        throw new NotFoundException('error.order.not_found');
      }
      const verdict = decideTransition({
        actor,
        from: order.status,
        to: command.to,
        paymentMethod: order.paymentMethod,
        advancePaid: order.advancePaidAt !== null,
      });
      if (verdict) {
        throw new ConflictException(verdict);
      }
      await this.orders.recordStatusEvent(tx, {
        orderId: order.id,
        fromStatus: order.status,
        toStatus: command.to,
        // Only a merchant acts through a role; a customer acts as a person.
        actorRoleId: actor === 'merchant' ? order.merchantRoleId : null,
        noteKey: NOTE_KEYS[command.to] ?? null,
      });
      const summary = await this.orders.findSummary(tx, order.id);
      return { summary: summary!, actor };
    });
    const [view] = await this.views([result.summary], result.actor);
    return view;
  }

  private actorFor(
    order: { customerUserId: string; merchantRoleId: string },
    command: ChangeStatusCommand,
  ): OrderActor | null {
    if (command.activeRoleId !== null && order.merchantRoleId === command.activeRoleId) {
      return 'merchant';
    }
    if (order.customerUserId === command.userId) {
      return 'customer';
    }
    return null;
  }

  private async views(rows: OrderSummaryRow[], actor: OrderActor): Promise<OrderView[]> {
    const ids = [
      ...new Set(rows.flatMap((row) => row.items.map((item) => item.listingId))),
    ];
    const titles: Map<string, ListingTitle> =
      ids.length > 0 ? await this.catalog.listingTitles(ids) : new Map();
    return rows.map((row) => ({
      orderId: row.id,
      status: row.status,
      paymentMethod: row.paymentMethod,
      totalBdt: row.totalBdt,
      advanceAmountBdt: row.advanceAmountBdt,
      deliveryDeadlineAt: row.deliveryDeadlineAt,
      createdAt: row.createdAt,
      merchantRoleId: row.merchantRoleId,
      items: row.items.map((item) => ({
        listingId: item.listingId,
        titleBn: titles.get(item.listingId)?.titleBn ?? null,
        titleEn: titles.get(item.listingId)?.titleEn ?? null,
        quantity: item.quantity,
        unitPriceBdt: item.unitPriceBdt,
      })),
      nextStatuses: nextStatuses(
        actor,
        row.status,
        row.paymentMethod,
        row.advancePaidAt !== null,
      ),
    }));
  }
}
