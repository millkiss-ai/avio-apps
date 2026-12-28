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

  async listVipPayments(query: { take?: number; skip?: number; status?: string }) {
    const take = Math.min(Math.max(query.take ?? 20, 1), 100);
    const skip = Math.max(query.skip ?? 0, 0);
    const where: any = {};
    if (query.status) where.status = query.status;
    const [total, items] = await Promise.all([
      this.prisma.vipPayment.count({ where }),
      this.prisma.vipPayment.findMany({ where, orderBy: { createdAt: 'desc' }, skip, take }),
    ]);
    return { take, skip, total, hasMore: skip + items.length < total, items };
  }
}
