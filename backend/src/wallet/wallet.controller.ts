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
  UnauthorizedException,
  UseGuards,
} from '@nestjs/common';
import { createHmac, timingSafeEqual } from 'crypto';
import { Request } from 'express';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { WalletService } from './wallet.service';

@Controller('wallet')
export class WalletController {
  constructor(private readonly wallet: WalletService) {}

  @UseGuards(JwtAuthGuard)
  @Get()
  balance(@Req() req: any) {
    return this.wallet.balance(req.user.userId);
  }

  /** Page 39: balance, available rewards and recent transactions. */
  @UseGuards(JwtAuthGuard)
  @Get('dashboard')
  dashboard(@Req() req: any) {
    return this.wallet.dashboard(req.user.userId);
  }

  /** Page 40: Starter, Standard, Premium and VIP coin packages. */
  @UseGuards(JwtAuthGuard)
  @Get('packages')
  packages() {
    return this.wallet.packages();
  }

  /** Page 42: Google Play Billing, Apple In-App Purchase and web Stripe Checkout. */
  @UseGuards(JwtAuthGuard)
  @Get('payment-methods')
  paymentMethods() {
    return this.wallet.paymentMethods();
  }

  /** Combined payload for the Buy Coins screen (balance + packages + methods). */
  @UseGuards(JwtAuthGuard)
  @Get('store')
  store(@Req() req: any) {
    return this.wallet.store(req.user.userId);
  }

  /** Page 41: coin purchases, gifts, rewards, refunds, call charges and status/reference. */
  @UseGuards(JwtAuthGuard)
  @Get('transactions')
  transactions(@Req() req: any, @Query() query: Record<string, string>) {
    return this.wallet.transactions(req.user.userId, query ?? {});
  }

  /** Claims a real ledger-backed daily or weekly coin reward. */
  @UseGuards(JwtAuthGuard)
  @Post('rewards/:rewardId/claim')
  @HttpCode(200)
  claimReward(@Req() req: any, @Param('rewardId') rewardId: string) {
    return this.wallet.claimReward(req.user.userId, rewardId);
  }

  /** Starts a purchase. WEB_GATEWAY returns a real Stripe Checkout URL. */
  @UseGuards(JwtAuthGuard)
  @Post('purchases')
  createPurchase(@Req() req: any, @Body() body: any) {
    return this.wallet.createPurchase(req.user.userId, body ?? {});
  }

  /** Verifies + consumes a Google Play purchase token, then credits coins once. */
  @UseGuards(JwtAuthGuard)
  @Post('purchases/google-play')
  @HttpCode(200)
  completeGooglePlayPurchase(@Req() req: any, @Body() body: any) {
    return this.wallet.completeGooglePlayPurchase(req.user.userId, body ?? {});
  }

  /** Verifies an Apple transaction with the App Store Server API, then credits coins once. */
  @UseGuards(JwtAuthGuard)
  @Post('purchases/app-store')
  @HttpCode(200)
  completeAppStorePurchase(@Req() req: any, @Body() body: any) {
    return this.wallet.completeAppStorePurchase(req.user.userId, body ?? {});
  }

  /** Polls one purchase's payment status by id or reference. */
  @UseGuards(JwtAuthGuard)
  @Get('purchases/:id')
  getPurchase(@Req() req: any, @Param('id') id: string) {
    return this.wallet.getPurchase(req.user.userId, id);
  }

  /**
   * Stripe webhook: signature is checked against the raw request body before
   * any purchase is fulfilled. No JWT (Stripe calls this endpoint directly).
   */
  @Post('webhooks/stripe')
  @HttpCode(200)
  stripeWebhook(
    @Req() req: RawBodyRequest<Request>,
    @Headers('stripe-signature') signature?: string,
  ) {
    const raw =
      req.rawBody ?? Buffer.from(JSON.stringify((req as any).body ?? {}), 'utf8');
    return this.wallet.handleStripeWebhook(raw, signature ?? '');
  }

  /**
   * Legacy generic signed webhook kept for backwards compatibility with older
   * deployments. New payment integrations use /wallet/webhooks/stripe, Google
   * Play or App Store verification above.
   */
  @Post('provider-webhook')
  async providerWebhook(
    @Headers('x-pulse-signature') signature: string,
    @Body() body: { userId: string; amount: number; providerRef: string; idempotencyKey: string },
  ) {
    const secret = process.env.PAYMENT_WEBHOOK_SECRET;
    if (!secret) throw new UnauthorizedException('Payment webhook is not configured');
    const expected = createHmac('sha256', secret).update(JSON.stringify(body)).digest('hex');
    const supplied = Buffer.from(signature ?? '', 'utf8');
    const calculated = Buffer.from(expected, 'utf8');
    if (supplied.length !== calculated.length || !timingSafeEqual(supplied, calculated)) {
      throw new UnauthorizedException('Invalid payment webhook signature');
    }
    return this.wallet.creditVerifiedPurchase(body);
  }
}
