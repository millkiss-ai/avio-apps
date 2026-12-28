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
  // Gift Management
  @Get('gifts')
  gifts() { return this.admin.listGifts(); }
  @Post('gifts')
  createGift(@Body() body: any) { return this.admin.createGift(body); }
  @Patch('gifts/:id')
  updateGift(@Param('id') id: string, @Body() body: any) { return this.admin.updateGift(id, body); }
  @Delete('gifts/:id')
  deleteGift(@Param('id') id: string) { return this.admin.deleteGift(id); }
  @Patch('gifts/:id/price')
  setGiftPrice(@Param('id') id: string, @Body() body: { price: number }) { return this.admin.setGiftPrice(id, body?.price); }

  // Subscription Management
  @Get('subscriptions/plans')
  subscriptionPlans() { return this.admin.listSubscriptionPlans(); }
  @Patch('subscriptions/plans/:id')
  updatePlan(@Param('id') id: string, @Body() body: any) { return this.admin.updateSubscriptionPlan(id, body); }
  @Get('subscriptions/active')
  activeSubscriptions(@Query('take') take?: string, @Query('skip') skip?: string) { return this.admin.listActiveSubscriptions({ take: take ? Number(take) : undefined, skip: skip ? Number(skip) : undefined }); }
  @Patch('subscriptions/:id/status')
  updateSubscriptionStatus(@Param('id') id: string, @Body() body: { status: string }) { return this.admin.updateSubscriptionStatus(id, body?.status ?? 'ACTIVE'); }

  // Reports & Analytics
  @Get('analytics/overview')
  analyticsOverview() { return this.admin.getAnalyticsOverview(); }
  @Get('analytics/user-growth')
  userGrowth(@Query('days') days?: string) { return this.admin.getUserGrowth(days ? Number(days) : 30); }
  @Get('analytics/revenue')
  revenueAnalytics() { return this.admin.getRevenueAnalytics(); }
  @Get('analytics/countries')
  popularCountries() { return this.admin.getPopularCountries(); }
  @Get('analytics/features')
  popularFeatures() { return this.admin.getPopularFeatures(); }

  // System Management
  @Get('system/config')
  systemConfig() { return this.admin.getSystemConfig(); }
  @Patch('system/config')
  updateSystemConfig(@Body() body: any) { return this.admin.updateSystemConfig(body); }
  @Post('system/announcements')
  createAnnouncement(@Body() body: any) { return this.admin.createAnnouncement(body); }
  @Get('system/announcements')
  announcements() { return this.admin.listAnnouncements(); }
  @Delete('system/announcements/:id')
  deleteAnnouncement(@Param('id') id: string) { return this.admin.deleteAnnouncement(id); }
  @Post('system/banners')
  createBanner(@Body() body: any) { return this.admin.createBanner(body); }
  @Get('system/banners')
  banners() { return this.admin.listBanners(); }
  @Delete('system/banners/:id')
  deleteBanner(@Param('id') id: string) { return this.admin.deleteBanner(id); }
  @Post('system/notifications/push')
  pushNotification(@Body() body: any) { return this.admin.sendPushNotification(body); }
  @Get('system/languages')
  languages() { return this.admin.listLanguages(); }
  @Patch('system/languages/:code')
  updateLanguage(@Param('code') code: string, @Body() body: any) { return this.admin.updateLanguage(code, body); }
  @Get('system/permissions')
  permissions() { return this.admin.listPermissions(); }
}
