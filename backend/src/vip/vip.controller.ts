import {
  Body,
  Controller,
  Get,
  Headers,
  HttpCode,
  Param,
  Post,
  Query,
  RawBodyRequest,
  Req,
  UseGuards,
} from '@nestjs/common';
import { Request } from 'express';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { VipService } from './vip.service';

@Controller('vip')
export class VipController {
  constructor(private readonly vip: VipService) {}

  /** Page 43: Basic, Silver, Gold and Premium plans with the current plan. */
  @UseGuards(JwtAuthGuard)
  @Get('plans')
  plans(@Req() req: any) {
    return this.vip.plansOverview(req.user.userId);
  }

  /** Page 44: VIP badge, visibility boost, advanced filters and more. */
  @UseGuards(JwtAuthGuard)
  @Get('benefits')
  benefits(@Req() req: any) {
    return this.vip.benefitsOverview(req.user.userId);
  }

  /** Page 45: current plan, expiry, renewal date, upgrades, cancel and payment history. */
  @UseGuards(JwtAuthGuard)
  @Get('subscription')
  subscription(@Req() req: any) {
    return this.vip.subscriptionManagement(req.user.userId);
  }

  /** Paged VIP payment history. */
  @UseGuards(JwtAuthGuard)
  @Get('payments')
  payments(@Req() req: any, @Query() query: Record<string, string>) {
    return this.vip.paymentHistory(req.user.userId, query ?? {});
  }

  /** Polls one VIP payment by id or reference (e.g. returning from Stripe Checkout). */
  @UseGuards(JwtAuthGuard)
  @Get('payments/:id')
  payment(@Req() req: any, @Param('id') id: string) {
    return this.vip.getPayment(req.user.userId, id);
  }

  /** Starts a paid plan (Silver, Gold or Premium) via real Stripe Checkout. */
  @UseGuards(JwtAuthGuard)
  @Post('subscribe')
  subscribe(@Req() req: any, @Body() body: any) {
    return this.vip.subscribe(req.user.userId, body ?? {});
  }

  /** Upgrades an active paid membership to a higher plan via Stripe Checkout. */
  @UseGuards(JwtAuthGuard)
  @Post('upgrade')
  upgrade(@Req() req: any, @Body() body: any) {
    return this.vip.upgrade(req.user.userId, body ?? {});
  }

  /** Cancels renewal at period end (paid memberships only). */
  @UseGuards(JwtAuthGuard)
  @Post('cancel')
  @HttpCode(200)
  cancel(@Req() req: any) {
    return this.vip.cancel(req.user.userId);
  }

  /**
   * Stripe webhook for VIP subscriptions: signature is checked against the raw
   * request body before any membership is activated or renewed. No JWT.
   */
  @Post('webhooks/stripe')
  @HttpCode(200)
  stripeWebhook(
    @Req() req: RawBodyRequest<Request>,
    @Headers('stripe-signature') signature?: string,
  ) {
    const raw = req.rawBody ?? Buffer.from(JSON.stringify((req as any).body ?? {}), 'utf8');
    return this.vip.handleStripeWebhook(raw, signature ?? '');
  }
}
