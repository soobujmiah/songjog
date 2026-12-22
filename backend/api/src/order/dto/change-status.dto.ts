/** Requested order status change. Who is asking comes from the session. */

import { IsIn } from 'class-validator';

export const CHANGEABLE_STATUSES = [
  'confirmed',
  'preparing',
  'ready_for_pickup',
  'in_transit',
  'delivered',
  'cancelled',
] as const;

export class ChangeOrderStatusDto {
  @IsIn([...CHANGEABLE_STATUSES])
  to!: (typeof CHANGEABLE_STATUSES)[number];
}
