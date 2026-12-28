import { Body, Controller, Delete, Get, Param, Patch, Post, Query, Req, UseGuards } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { PrismaService } from '../prisma/prisma.service';
import { AdminGuard } from './admin.guard';
import { AdminService } from './admin.service';

@UseGuards(AdminGuard)
@Controller('admin')
export class AdminController {
  constructor(private readonly admin: AdminService) {}

  // Dashboard
  @Get('dashboard')
  dashboard() { return this.admin.getDashboardStats(); }

  // Users
  @Get('users')
  users(@Query('take') take?: string, @Query('skip') skip?: string, @Query('search') search?: string, @Query('status') status?: string) {
    return this.admin.listUsers({ take: take ? Number(take) : undefined, skip: skip ? Number(skip) : undefined, search, status });
  }
  @Get('users/:id')
  user(@Param('id') id: string) { return this.admin.getUser(id); }
  @Patch('users/:id')
  updateUser(@Param('id') id: string, @Body() body: any) { return this.admin.updateUser(id, body); }
  @Post('users/:id/verify')
  verify(@Param('id') id: string) { return this.admin.verifyAccount(id); }
  @Post('users/:id/suspend')
  suspend(@Param('id') id: string) { return this.admin.suspendAccount(id); }
  @Post('users/:id/ban')
  ban(@Param('id') id: string) { return this.admin.banAccount(id); }
  @Delete('users/:id')
  deleteUser(@Param('id') id: string) { return this.admin.deleteAccount(id); }

  // Content
  @Get('posts')
  posts(@Query('take') take?: string, @Query('skip') skip?: string) {
    return this.admin.listPosts({ take: take ? Number(take) : undefined, skip: skip ? Number(skip) : undefined });
  }
  @Delete('posts/:id')
  removePost(@Param('id') id: string) { return this.admin.removePost(id); }
  @Get('reports')
  reports(@Query('take') take?: string, @Query('skip') skip?: string, @Query('status') status?: string) {
    return this.admin.listReports({ take: take ? Number(take) : undefined, skip: skip ? Number(skip) : undefined, status });
  }
  @Patch('reports/:id')
  updateReport(@Param('id') id: string, @Body() body: { status: string }) {
    return this.admin.updateReportStatus(id, body?.status ?? 'REVIEWED');
  }

  // Chat
  @Get('chat/reported')
  reportedChats(@Query('take') take?: string, @Query('skip') skip?: string) {
    return this.admin.listReportedConversations({ take: take ? Number(take) : undefined, skip: skip ? Number(skip) : undefined });
  }

  // Financial
  @Get('financial/summary')
  financialSummary() { return this.admin.getFinancialSummary(); }
  @Get('financial/coin-purchases')
  coinPurchases(@Query('take') take?: string, @Query('skip') skip?: string, @Query('status') status?: string) {
    return this.admin.listCoinPurchases({ take: take ? Number(take) : undefined, skip: skip ? Number(skip) : undefined, status });
  }
  @Get('financial/vip-payments')
  vipPayments(@Query('take') take?: string, @Query('skip') skip?: string, @Query('status') status?: string) {
    return this.admin.listVipPayments({ take: take ? Number(take) : undefined, skip: skip ? Number(skip) : undefined, status });
  }
}
