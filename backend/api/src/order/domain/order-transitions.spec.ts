import { decideTransition, nextStatuses } from './order-transitions';

describe('order transitions', () => {
  it('lets a merchant accept a COD order and walk it to delivery', () => {
    expect(nextStatuses('merchant', 'created', 'cod', false)).toEqual([
      'confirmed',
      'cancelled',
    ]);
    expect(nextStatuses('merchant', 'confirmed', 'cod', false)).toEqual([
      'preparing',
      'cancelled',
    ]);
    expect(nextStatuses('merchant', 'preparing', 'cod', false)).toEqual([
      'ready_for_pickup',
      'cancelled',
    ]);
    expect(nextStatuses('merchant', 'ready_for_pickup', 'cod', false)).toEqual([
      'in_transit',
      'delivered',
    ]);
    expect(nextStatuses('merchant', 'in_transit', 'cod', false)).toEqual(['delivered']);
    expect(nextStatuses('merchant', 'delivered', 'cod', false)).toEqual([]);
  });

  it('never lets a merchant confirm a prepaid order by hand', () => {
    expect(
      decideTransition({
        actor: 'merchant',
        from: 'created',
        to: 'confirmed',
        paymentMethod: 'bkash',
        advancePaid: false,
      }),
    ).toBe('error.order.confirmed_by_payment');
    expect(nextStatuses('merchant', 'created', 'nagad', false)).toEqual(['cancelled']);
  });

  it('refuses a plain cancel once an advance is paid', () => {
    expect(
      decideTransition({
        actor: 'merchant',
        from: 'confirmed',
        to: 'cancelled',
        paymentMethod: 'bkash',
        advancePaid: true,
      }),
    ).toBe('error.order.paid_needs_refund');
    expect(nextStatuses('merchant', 'confirmed', 'bkash', true)).toEqual(['preparing']);
  });

  it('lets a customer cancel only before acceptance', () => {
    expect(nextStatuses('customer', 'created', 'cod', false)).toEqual(['cancelled']);
    expect(nextStatuses('customer', 'awaiting_payment', 'bkash', false)).toEqual([
      'cancelled',
    ]);
    expect(nextStatuses('customer', 'confirmed', 'cod', false)).toEqual([]);
    expect(
      decideTransition({
        actor: 'customer',
        from: 'created',
        to: 'delivered',
        paymentMethod: 'cod',
        advancePaid: false,
      }),
    ).toBe('error.order.transition_not_allowed');
  });

  it('refuses skipping steps and moving finished orders', () => {
    for (const [from, to] of [
      ['created', 'delivered'],
      ['confirmed', 'in_transit'],
      ['cancelled', 'confirmed'],
      ['delivered', 'cancelled'],
    ] as const) {
      expect(
        decideTransition({
          actor: 'merchant',
          from,
          to,
          paymentMethod: 'cod',
          advancePaid: false,
        }),
      ).toBe('error.order.transition_not_allowed');
    }
  });
});
