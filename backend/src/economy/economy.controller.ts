import { Body, Controller, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { AdminGuard } from '../admin/admin.guard';
import { EconomyService } from './economy.service';

@Controller('economy')
export class EconomyController {
  constructor(private readonly svc: EconomyService) {}

  @Get('coin-packages')
  coinPackages() { return this.svc.listCoinPackages(); }

  @Get('diamonds')
  diamonds(@Query('userId') userId: string) { return this.svc.getDiamondBalance(userId); }

  @Post('withdraw')
  withdraw(@Body() body: any) { return this.svc.requestWithdrawal(body.userId, body); }

  @Get('withdrawals')
  withdrawals(@Query('userId') userId?: string) { return this.svc.listWithdrawals(userId); }

  // Admin
  @UseGuards(AdminGuard)
  @Get('admin/rates')
  rates() { return this.svc.getRates(); }

  @UseGuards(AdminGuard)
  @Patch('admin/rates/:key')
  upsertRate(@Param('key') key: string, @Body() body: any) { return this.svc.upsertRate(key, body.coinsPerUnit, body.diamondsPerUnit); }

  @UseGuards(AdminGuard)
  @Post('admin/coin-packages')
  createPackage(@Body() body: any) { return this.svc.createCoinPackage(body.name, body.coins, body.priceCents, body.bonusCoins); }

  @UseGuards(AdminGuard)
  @Patch('admin/withdrawals/:id')
  reviewWithdrawal(@Param('id') id: string, @Body() body: any) { return this.svc.reviewWithdrawal(id, body.status, body.reviewerId); }
}
