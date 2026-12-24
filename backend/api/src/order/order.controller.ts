/**
 * Order HTTP surface.
 *
 * Thin by design: no business rules here. Everything that affects money or
 * compliance lives in OrderService and the domain layer, so it is testable
 * without HTTP and cannot be bypassed by another caller.
 */

import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Post,
} from '@nestjs/common';

import { AuthenticatedCaller } from '../common/auth/auth.guard';
import { Caller } from '../common/auth/caller.decorator';

import { ChangeOrderStatusDto } from './dto/change-status.dto';
import { CreateOrderDto } from './dto/create-order.dto';
import { OrderLifecycleService, OrderView } from './order-lifecycle.service';
import { CreatedOrder, OrderService } from './order.service';

@Controller('orders')
export class OrderController {
  constructor(
    private readonly orders: OrderService,
    private readonly lifecycle: OrderLifecycleService,
  ) {}

  @Get('mine')
  async mine(@Caller() caller: AuthenticatedCaller): Promise<OrderView[]> {
    return this.lifecycle.mine(caller.userId);
  }

  // Orders placed with the merchant role the caller is acting as.
  @Get('merchant')
  async merchant(@Caller() caller: AuthenticatedCaller): Promise<OrderView[]> {
    return this.lifecycle.forMerchant(caller.activeRoleId);
  }

  @Post(':orderId/status')
  @HttpCode(200)
  async changeStatus(
    @Param('orderId', new ParseUUIDPipe()) orderId: string,
    @Body() dto: ChangeOrderStatusDto,
    @Caller() caller: AuthenticatedCaller,
  ): Promise<OrderView> {
    return this.lifecycle.changeStatus({
      userId: caller.userId,
      activeRoleId: caller.activeRoleId,
      orderId,
      to: dto.to,
    });
  }

  @Post()
  @HttpCode(201)
  async create(
    @Body() dto: CreateOrderDto,
    @Caller() caller: AuthenticatedCaller,
  ): Promise<CreatedOrder> {
    return this.orders.createOrder({
      // From the verified session, never from the body: reading it from the
      // request would let any client place orders as any user.
      customerUserId: caller.userId,
      merchantRoleId: dto.merchantRoleId,
      deliveryLocationId: dto.deliveryLocationId,
      paymentMethod: dto.paymentMethod,
      lines: dto.lines,
      requestedAdvance: dto.requestedAdvancePoisha,
      // Priced server-side. Zero until the delivery-pricing rule lands;
      // a client-supplied fee would change the advance cap.
      deliveryFee: 0,
    });
  }
}
