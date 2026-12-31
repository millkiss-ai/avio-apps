import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { AdminGuard } from '../auth/admin.guard';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { EconomyService } from './economy.service';

/**
 * Admin dashboard API for the coin/diamond economy. Every route requires a
 * valid JWT whose account currently has role ADMIN (checked in the database).
 */
@Controller('admin')
@UseGuards(JwtAuthGuard, AdminGuard)
export class AdminController {
  constructor(private readonly economy: EconomyService) {}

  @Get('overview')
  async overview() {
    const [stats, settings, withdrawals, kyc, audit] = await Promise.all([
      this.economy.adminStats(),
      this.economy.adminGetSettings(),
      this.economy.adminListWithdrawals({ status: 'PENDING', take: 10 }),
      this.economy.adminListKyc({ status: 'PENDING', take: 10 }),
      this.economy.adminAuditLogs({ take: 12 }),
    ]);
    return {
      stats,
      settings,
      pendingWithdrawals: withdrawals.items,
      pendingWithdrawalsTotal: withdrawals.total,
      withdrawalCounts: withdrawals.counts,
      pendingKyc: kyc.items,
      pendingKycTotal: kyc.total,
      kycCounts: kyc.counts,
      recentAudit: audit.items,
    };
  }

  @Get('settings')
  getSettings() {
    return this.economy.adminGetSettings();
  }

  @Patch('settings')
  updateSettings(@Req() req: any, @Body() body: any) {
    return this.economy.updateSettings(body ?? {}, req.user.userId);
  }

  @Get('packages')
  async listPackages() {
    return { packages: await this.economy.adminListPackages() };
  }

  @Post('packages')
  createPackage(@Req() req: any, @Body() body: any) {
    return this.economy.adminCreatePackage(body ?? {}, req.user.userId);
  }

  @Patch('packages/:id')
  updatePackage(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    return this.economy.adminUpdatePackage(id, body ?? {}, req.user.userId);
  }

  @Delete('packages/:id')
  deactivatePackage(@Req() req: any, @Param('id') id: string) {
    return this.economy.adminDeactivatePackage(id, req.user.userId);
  }

  @Get('withdrawals')
  listWithdrawals(@Query() query: any) {
    return this.economy.adminListWithdrawals(query ?? {});
  }

  @Post('withdrawals/:id/approve')
  @HttpCode(200)
  approveWithdrawal(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    return this.economy.adminApproveWithdrawal(id, req.user.userId, body ?? {});
  }

  @Post('withdrawals/:id/paid')
  @HttpCode(200)
  markWithdrawalPaid(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    return this.economy.adminMarkWithdrawalPaid(id, req.user.userId, body ?? {});
  }

  @Post('withdrawals/:id/reject')
  @HttpCode(200)
  rejectWithdrawal(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    return this.economy.adminRejectWithdrawal(id, req.user.userId, body ?? {});
  }

  @Get('kyc')
  listKyc(@Query() query: any) {
    return this.economy.adminListKyc(query ?? {});
  }

  @Post('kyc/:id/review')
  @HttpCode(200)
  reviewKyc(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    return this.economy.adminReviewKyc(id, req.user.userId, body ?? {});
  }

  @Get('users')
  users(@Query() query: any) {
    return this.economy.adminUsers(query ?? {});
  }

  @Get('audit')
  audit(@Query() query: any) {
    return this.economy.adminAuditLogs(query ?? {});
  }
}
