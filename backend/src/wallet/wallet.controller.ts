import { Body, Controller, Get, Headers, Post, Query, Req, UnauthorizedException, UseGuards } from '@nestjs/common';
import { createHmac, timingSafeEqual } from 'crypto';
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

  @UseGuards(JwtAuthGuard)
  @Get('transactions')
  transactions(@Req() req: any, @Query() query: Record<string, string>) {
    return this.wallet.transactions(req.user.userId, query ?? {});
  }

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
