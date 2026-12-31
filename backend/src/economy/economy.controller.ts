import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { EconomyService } from './economy.service';

/** Rates, diamond earnings, KYC and withdrawal requests for the signed-in user. */
@Controller('economy')
@UseGuards(JwtAuthGuard)
export class EconomyController {
  constructor(private readonly economy: EconomyService) {}

  /** Public rates + viewer eligibility (used by call, chat, wallet and earnings screens). */
  @Get('rates')
  rates(@Req() req: any) {
    return this.economy.publicRates(req.user.userId);
  }

  /** Page: Diamond earnings — balance, USD conversion, KYC state, recent activity. */
  @Get('diamonds')
  diamonds(@Req() req: any) {
    return this.economy.diamondDashboard(req.user.userId);
  }

  @Get('diamonds/transactions')
  diamondTransactions(@Req() req: any, @Query() query: any) {
    return this.economy.diamondTransactions(req.user.userId, query ?? {});
  }

  @Get('kyc')
  getKyc(@Req() req: any) {
    return this.economy.getKyc(req.user.userId);
  }

  @Post('kyc')
  @HttpCode(200)
  submitKyc(@Req() req: any, @Body() body: any) {
    return this.economy.submitKyc(req.user.userId, body ?? {});
  }

  @Get('withdrawals')
  myWithdrawals(@Req() req: any, @Query() query: any) {
    return this.economy.listMyWithdrawals(req.user.userId, query ?? {});
  }

  @Post('withdrawals')
  submitWithdrawal(@Req() req: any, @Body() body: any) {
    return this.economy.submitWithdrawal(req.user.userId, body ?? {});
  }

  @Post('withdrawals/:id/cancel')
  @HttpCode(200)
  cancelWithdrawal(@Req() req: any, @Param('id') id: string) {
    return this.economy.cancelWithdrawal(req.user.userId, id);
  }
}
