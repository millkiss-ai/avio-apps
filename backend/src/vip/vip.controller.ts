import {
  Body,
  Controller,
  Get,
  Headers,
  HttpCode,
  Patch,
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

  /** Page 43: Basic, Silver, Gold and Premium subscription plans. */
  @UseGuards(JwtAuthGuard)
  @Get('plans')
  plans(@Req() req: any) {
    return this.vip.getPlans(req.user.userId);
  }

  /** Page 44: All VIP benefits, plan comparison matrix and customisation options. */
  @UseGuards(JwtAuthGuard)
  @Get('benefits')
  benefits(@Req() req: any) {
    return this.vip.getBenefits(req.user.userId);
  }

  /** Active VIP entitlements snapshot. */
  @UseGuards(JwtAuthGuard)
  @Get('entitlements')
  entitlements(@Req() req: any) {
    return this.vip.getEntitlements(req.user.userId);
  }

  /** Page 45: Current plan, expiry, renewal date, upgrades, cancel and recent payment history. */
  @UseGuards(JwtAuthGuard)
  @Get('subscription')
  subscription(@Req() req: any) {
    return this.vip.getSubscription(req.user.userId);
  }

  /** Page 45: Paged VIP payment history. */
  @UseGuards(JwtAuthGuard)
  @Get('payments')
  payments(@Req() req: any, @Query() query: Record<string, string>) {
    return this.vip.getPaymentHistory(req.user.userId, query ?? {});
  }

  /** Start a VIP subscription (web Stripe Checkout). */
  @UseGuards(JwtAuthGuard)
  @Post('subscribe')
  subscribe(@Req() req: any, @Body() body: any) {
    return this.vip.subscribe(req.user.userId, body ?? {});
  }

  /** Upgrade an active VIP membership to a higher tier. */
  @UseGuards(JwtAuthGuard)
  @Post('upgrade')
  upgrade(@Req() req: any, @Body() body: any) {
    return this.vip.upgradeSubscription(req.user.userId, body ?? {});
  }

  /** Google Play subscription verification endpoint (honest 503 if unconfigured). */
  @UseGuards(JwtAuthGuard)
  @Post('purchases/google-play')
  @HttpCode(200)
  completeGooglePlay(@Req() req: any, @Body() body: any) {
    return this.vip.completeGooglePlaySubscription(req.user.userId, body ?? {});
  }

  /** Apple App Store subscription verification endpoint (honest 503 if unconfigured). */
  @UseGuards(JwtAuthGuard)
  @Post('purchases/app-store')
  @HttpCode(200)
  completeAppStore(@Req() req: any, @Body() body: any) {
    return this.vip.completeAppStoreSubscription(req.user.userId, body ?? {});
  }

  /** Cancel membership (keeps benefits until currentPeriodEnd unless immediate=true). */
  @UseGuards(JwtAuthGuard)
  @Post('cancel')
  @HttpCode(200)
  cancel(@Req() req: any, @Body() body: any) {
    return this.vip.cancelSubscription(req.user.userId, body ?? {});
  }

  /** Resume auto-renewal before the current period expires. */
  @UseGuards(JwtAuthGuard)
  @Post('resume')
  @HttpCode(200)
  resume(@Req() req: any) {
    return this.vip.resumeSubscription(req.user.userId);
  }

  /** Save VIP profile theme or avatar frame customisation. */
  @UseGuards(JwtAuthGuard)
  @Patch('customisation')
  customisation(@Req() req: any, @Body() body: any) {
    return this.vip.updateCustomisation(req.user.userId, body ?? {});
  }

  /** Signed Stripe webhook for VIP checkout sessions & refunds. */
  @Post('webhooks/stripe')
  @HttpCode(200)
  stripeWebhook(
    @Req() req: RawBodyRequest<Request>,
    @Headers('stripe-signature') signature?: string,
  ) {
    const raw =
      req.rawBody ?? Buffer.from(JSON.stringify((req as any).body ?? {}), 'utf8');
    return this.vip.handleStripeWebhook(raw, signature ?? '');
  }
}
