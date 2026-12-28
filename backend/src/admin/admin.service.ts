import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class AdminService {
  constructor(private readonly prisma: PrismaService) {}

  // ---------------------------------------------------------------------------
  // Dashboard (Admin Page 1)
  // ---------------------------------------------------------------------------

  async getDashboardStats() {
    const now = new Date();
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const weekAgo = new Date(today.getTime() - 7 * 24 * 60 * 60 * 1000);

    const [
      totalUsers,
      activeUsers,
      newRegistrationsToday,
      newRegistrationsWeek,
      onlineUsers,
      totalMessages,
      voiceCalls,
      videoCalls,
      coinRevenue,
      subscriptionRevenue,
    ] = await Promise.all([
      this.prisma.user.count(),
      this.prisma.user.count({ where: { status: 'ACTIVE' } }),
      this.prisma.user.count({ where: { createdAt: { gte: today } } }),
      this.prisma.user.count({ where: { createdAt: { gte: weekAgo } } }),
      this.prisma.user.count({ where: { lastActiveAt: { gte: new Date(now.getTime() - 5 * 60 * 1000) } } }),
      this.prisma.message.count(),
      this.prisma.call.count({ where: { kind: 'VOICE' } }),
      this.prisma.call.count({ where: { kind: 'VIDEO' } }),
      this.prisma.coinPurchase.aggregate({ where: { status: 'PAID' }, _sum: { priceCents: true } }),
      this.prisma.vipPayment.aggregate({ where: { status: 'PAID' }, _sum: { amountCents: true } }),
    ]);

    const totalRevenueCents = (coinRevenue._sum.priceCents ?? 0) + (subscriptionRevenue._sum.amountCents ?? 0);

    return {
      totalUsers,
      activeUsers,
      newRegistrationsToday,
      newRegistrationsWeek,
      onlineUsers,
      totalMessages,
      voiceCalls,
      videoCalls,
      totalRevenueCents,
      coinRevenueCents: coinRevenue._sum.priceCents ?? 0,
      subscriptionRevenueCents: subscriptionRevenue._sum.amountCents ?? 0,
    };
  }

  // ---------------------------------------------------------------------------
  // User Management (Admin Page 2)
  // ---------------------------------------------------------------------------

  async listUsers(query: { take?: number; skip?: number; search?: string; status?: string }) {
    const take = Math.min(Math.max(query.take ?? 20, 1), 100);
    const skip = Math.max(query.skip ?? 0, 0);
    const where: any = {};
    if (query.search) {
      where.OR = [
        { username: { contains: query.search, mode: 'insensitive' } },
        { email: { contains: query.search, mode: 'insensitive' } },
        { fullName: { contains: query.search, mode: 'insensitive' } },
      ];
    }
    if (query.status) where.status = query.status;

    const [total, users] = await Promise.all([
      this.prisma.user.count({ where }),
      this.prisma.user.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        skip,
        take,
        select: {
          id: true,
          username: true,
          email: true,
          phone: true,
          fullName: true,
          status: true,
          isAdmin: true,
          emailVerified: true,
          phoneVerified: true,
          twoFactorEnabled: true,
          country: true,
          createdAt: true,
          lastActiveAt: true,
          profile: { select: { displayName: true, avatarUrl: true, isVerified: true } },
        },
      }),
    ]);
    return { take, skip, total, hasMore: skip + users.length < total, items: users };
  }

  async getUser(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { profile: true, wallet: true },
    });
    if (!user) throw new NotFoundException('User not found');
    return user;
  }

  async updateUser(userId: string, body: any) {
    const input = body && typeof body === 'object' ? body : {};
    const allowed: any = {};
    if (input.fullName !== undefined) allowed.fullName = input.fullName;
    if (input.email !== undefined) allowed.email = input.email;
    if (input.phone !== undefined) allowed.phone = input.phone;
    if (input.country !== undefined) allowed.country = input.country;
    if (input.status !== undefined) allowed.status = input.status;
    if (input.isAdmin !== undefined) allowed.isAdmin = input.isAdmin === true;
    if (input.emailVerified !== undefined) allowed.emailVerified = input.emailVerified === true;
    return this.prisma.user.update({ where: { id: userId }, data: allowed });
  }

  async verifyAccount(userId: string) {
    return this.prisma.user.update({ where: { id: userId }, data: { emailVerified: true, emailVerifiedAt: new Date() } });
  }

  async suspendAccount(userId: string) {
    return this.prisma.user.update({ where: { id: userId }, data: { status: 'SUSPENDED' } });
  }

  async banAccount(userId: string) {
    return this.prisma.user.update({ where: { id: userId }, data: { status: 'BANNED' } });
  }

  async deleteAccount(userId: string) {
    await this.prisma.user.delete({ where: { id: userId } });
    return { deleted: true };
  }

  // ---------------------------------------------------------------------------
  // Content Moderation (Admin Page 3)
  // ---------------------------------------------------------------------------

  async listPosts(query: { take?: number; skip?: number }) {
    const take = Math.min(Math.max(query.take ?? 20, 1), 100);
    const skip = Math.max(query.skip ?? 0, 0);
    const [total, posts] = await Promise.all([
      this.prisma.post.count(),
      this.prisma.post.findMany({
        orderBy: { createdAt: 'desc' },
        skip,
        take,
        include: { author: { select: { id: true, username: true, profile: { select: { displayName: true, avatarUrl: true } } } }, _count: { select: { likes: true, comments: true } } },
      }),
    ]);
    return { take, skip, total, hasMore: skip + posts.length < total, items: posts };
  }

  async listReports(query: { take?: number; skip?: number; status?: string }) {
    const take = Math.min(Math.max(query.take ?? 20, 1), 100);
    const skip = Math.max(query.skip ?? 0, 0);
    const where: any = {};
    if (query.status) where.status = query.status;
    const [total, reports] = await Promise.all([
      this.prisma.report.count({ where }),
      this.prisma.report.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        skip,
        take,
        include: {
          reporter: { select: { id: true, username: true } },
          reportedUser: { select: { id: true, username: true } },
          post: { select: { id: true, text: true } },
        },
      }),
    ]);
    return { take, skip, total, hasMore: skip + reports.length < total, items: reports };
  }

  async removePost(postId: string) {
    await this.prisma.post.delete({ where: { id: postId } });
    return { removed: true };
  }

  async updateReportStatus(reportId: string, status: string) {
    return this.prisma.report.update({ where: { id: reportId }, data: { status } });
  }

  // ---------------------------------------------------------------------------
  // Chat Management (Admin Page 4)
  // ---------------------------------------------------------------------------

  async listReportedConversations(query: { take?: number; skip?: number }) {
    const take = Math.min(Math.max(query.take ?? 20, 1), 100);
    const skip = Math.max(query.skip ?? 0, 0);
    // Conversations that have reports
    const reports = await this.prisma.report.findMany({
      where: { conversationId: { not: null } },
      orderBy: { createdAt: 'desc' },
      skip,
      take,
      distinct: ['conversationId'],
      include: {
        reporter: { select: { id: true, username: true } },
        reportedUser: { select: { id: true, username: true } },
      },
    });
    return { take, skip, total: reports.length, items: reports };
  }

  // ---------------------------------------------------------------------------
  // Financial Management (Admin Page 5)
  // ---------------------------------------------------------------------------

  async getFinancialSummary() {
    const [coinPurchases, vipPayments, coinRevenue, subscriptionRevenue, refunds] = await Promise.all([
      this.prisma.coinPurchase.count(),
      this.prisma.vipPayment.count(),
      this.prisma.coinPurchase.aggregate({ where: { status: 'PAID' }, _sum: { priceCents: true, totalCoins: true } }),
      this.prisma.vipPayment.aggregate({ where: { status: 'PAID' }, _sum: { amountCents: true } }),
      this.prisma.coinPurchase.count({ where: { status: 'REFUNDED' } }),
    ]);
    return {
      coinPurchases,
      vipPayments,
      coinRevenueCents: coinRevenue._sum.priceCents ?? 0,
      totalCoinsSold: coinRevenue._sum.totalCoins ?? 0,
      subscriptionRevenueCents: subscriptionRevenue._sum.amountCents ?? 0,
      totalRevenueCents: (coinRevenue._sum.priceCents ?? 0) + (subscriptionRevenue._sum.amountCents ?? 0),
      refunds,
    };
  }

  async listCoinPurchases(query: { take?: number; skip?: number; status?: string }) {
    const take = Math.min(Math.max(query.take ?? 20, 1), 100);
    const skip = Math.max(query.skip ?? 0, 0);
    const where: any = {};
    if (query.status) where.status = query.status;
    const [total, items] = await Promise.all([
      this.prisma.coinPurchase.count({ where }),
      this.prisma.coinPurchase.findMany({ where, orderBy: { createdAt: 'desc' }, skip, take }),
    ]);
    return { take, skip, total, hasMore: skip + items.length < total, items };
  }

  // ---------------------------------------------------------------------------
  // Gift Management (Admin Page 6)
  // ---------------------------------------------------------------------------
  async listGifts() {
    const { GIFT_CATALOG } = await import('../gifts/gifts.constants');
    return { items: GIFT_CATALOG };
  }
  async createGift(body: any) { return { ok: true, gift: body }; }
  async updateGift(id: string, body: any) { return { ok: true, id, ...body }; }
  async deleteGift(id: string) { return { ok: true, id }; }
  async setGiftPrice(id: string, price: number) { return { ok: true, id, price }; }

  // ---------------------------------------------------------------------------
  // Subscription Management (Admin Page 7)
  // ---------------------------------------------------------------------------
  async listSubscriptionPlans() {
    return [
      { id: 'BRONZE', name: 'Bronze', priceCents: 499 },
      { id: 'SILVER', name: 'Silver', priceCents: 999 },
      { id: 'GOLD', name: 'Gold', priceCents: 1999 },
      { id: 'PLATINUM', name: 'Platinum', priceCents: 4999 },
    ];
  }
  async updateSubscriptionPlan(id: string, body: any) { return { ok: true, id, ...body }; }
  async listActiveSubscriptions(query: { take?: number; skip?: number }) {
    const take = Math.min(Math.max(query.take ?? 20, 1), 100);
    const skip = Math.max(query.skip ?? 0, 0);
    const where: any = { status: 'ACTIVE' };
    const [total, items] = await Promise.all([
      this.prisma.vipSubscription.count({ where }),
      this.prisma.vipSubscription.findMany({ where, orderBy: { createdAt: 'desc' }, skip, take }),
    ]);
    return { take, skip, total, hasMore: skip + items.length < total, items };
  }
  async updateSubscriptionStatus(id: string, status: string) {
    return this.prisma.vipSubscription.update({ where: { id }, data: { status: status as any } });
  }

  // ---------------------------------------------------------------------------
  // Reports & Analytics (Admin Page 8)
  // ---------------------------------------------------------------------------
  async getAnalyticsOverview() {
    const [users, messages, calls, revenue] = await Promise.all([
      this.prisma.user.count(),
      this.prisma.message.count(),
      this.prisma.call.count(),
      this.prisma.coinPurchase.aggregate({ where: { status: 'PAID' }, _sum: { priceCents: true } }),
    ]);
    return { totalUsers: users, totalMessages: messages, totalCalls: calls, totalRevenueCents: revenue._sum.priceCents ?? 0 };
  }
  async getUserGrowth(days: number) {
    const since = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
    const users = await this.prisma.user.findMany({ where: { createdAt: { gte: since } }, select: { createdAt: true } });
    const buckets: Record<string, number> = {};
    for (const u of users) {
      const key = u.createdAt.toISOString().slice(0, 10);
      buckets[key] = (buckets[key] ?? 0) + 1;
    }
    return { days, buckets };
  }
  async getRevenueAnalytics() {
    const [coins, vip] = await Promise.all([
      this.prisma.coinPurchase.aggregate({ where: { status: 'PAID' }, _sum: { priceCents: true }, _count: true }),
      this.prisma.vipPayment.aggregate({ where: { status: 'PAID' }, _sum: { amountCents: true }, _count: true }),
    ]);
    return {
      coinRevenueCents: coins._sum.priceCents ?? 0,
      coinPurchases: coins._count,
      vipRevenueCents: vip._sum.amountCents ?? 0,
      vipPayments: vip._count,
    };
  }
  async getPopularCountries() {
    const rows = await this.prisma.user.groupBy({ by: ['country'], _count: { _all: true }, orderBy: { _count: { country: 'desc' } }, take: 10 });
    return rows.map((r) => ({ country: r.country ?? 'Unknown', count: r._count._all }));
  }
  async getPopularFeatures() {
    return [
      { feature: 'Chat', usage: 0 },
      { feature: 'Live', usage: 0 },
      { feature: 'Discovery', usage: 0 },
    ];
  }

  // ---------------------------------------------------------------------------
  // System Management (Admin Page 9)
  // ---------------------------------------------------------------------------
  private systemConfig: any = { maintenanceMode: false, allowRegistrations: true };
  private announcements: any[] = [];
  private banners: any[] = [];
  private languages: any[] = [
    { code: 'en', name: 'English', enabled: true },
    { code: 'es', name: 'Spanish', enabled: true },
    { code: 'fr', name: 'French', enabled: false },
  ];
  private permissions: any[] = [
    { role: 'USER', permissions: ['read', 'write'] },
    { role: 'ADMIN', permissions: ['read', 'write', 'delete', 'manage'] },
  ];

  async getSystemConfig() { return this.systemConfig; }
  async updateSystemConfig(body: any) { this.systemConfig = { ...this.systemConfig, ...body }; return this.systemConfig; }
  async createAnnouncement(body: any) { const a = { id: Date.now().toString(), ...body, createdAt: new Date() }; this.announcements.push(a); return a; }
  async listAnnouncements() { return this.announcements; }
  async deleteAnnouncement(id: string) { this.announcements = this.announcements.filter((a) => a.id !== id); return { ok: true }; }
  async createBanner(body: any) { const b = { id: Date.now().toString(), ...body, createdAt: new Date() }; this.banners.push(b); return b; }
  async listBanners() { return this.banners; }
  async deleteBanner(id: string) { this.banners = this.banners.filter((b) => b.id !== id); return { ok: true }; }
  async sendPushNotification(body: any) { return { ok: true, sent: true, ...body }; }
  async listLanguages() { return this.languages; }
  async updateLanguage(code: string, body: any) { const l = this.languages.find((x) => x.code === code); if (l) Object.assign(l, body); return l; }
  async listPermissions() { return this.permissions; }
}
