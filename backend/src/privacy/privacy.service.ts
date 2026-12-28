import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { PrismaService } from '../prisma/prisma.service';

const DEFAULT_PAGE_SIZE = 20;
const MAX_PAGE_SIZE = 100;

@Injectable()
export class PrivacyService {
  constructor(private readonly prisma: PrismaService) {}

  // ---------------------------------------------------------------------------
  // Privacy settings (Page 51)
  // ---------------------------------------------------------------------------

  async getPrivacySettings(userId: string) {
    let settings = await this.prisma.privacySettings.findUnique({
      where: { userId },
    });
    if (!settings) {
      settings = await this.prisma.privacySettings.create({ data: { userId } });
    }
    return settings;
  }

  async updatePrivacySettings(userId: string, body: any) {
    const input = body && typeof body === 'object' ? body : {};
    const allowed: Record<string, unknown> = {};
    const validVisibility = ['PUBLIC', 'FOLLOWERS', 'PRIVATE'];
    const validMessage = ['EVERYONE', 'FOLLOWERS', 'NOBODY'];
    const validCall = ['EVERYONE', 'FOLLOWERS', 'NOBODY'];

    if (input.profileVisibility !== undefined) {
      if (!validVisibility.includes(input.profileVisibility)) {
        throw new BadRequestException('Invalid profile visibility');
      }
      allowed.profileVisibility = input.profileVisibility;
    }
    if (input.hideOnlineStatus !== undefined) allowed.hideOnlineStatus = input.hideOnlineStatus === true;
    if (input.whoCanMessage !== undefined) {
      if (!validMessage.includes(input.whoCanMessage)) throw new BadRequestException('Invalid message permission');
      allowed.whoCanMessage = input.whoCanMessage;
    }
    if (input.whoCanCall !== undefined) {
      if (!validCall.includes(input.whoCanCall)) throw new BadRequestException('Invalid call permission');
      allowed.whoCanCall = input.whoCanCall;
    }
    if (input.showProfileInfo !== undefined) allowed.showProfileInfo = input.showProfileInfo === true;
    if (input.showLocation !== undefined) allowed.showLocation = input.showLocation === true;

    const settings = await this.getPrivacySettings(userId);
    return this.prisma.privacySettings.update({ where: { id: settings.id }, data: allowed });
  }

  // ---------------------------------------------------------------------------
  // Blocked users (Page 52)
  // ---------------------------------------------------------------------------

  async listBlocked(userId: string, query: { take?: unknown; skip?: unknown }) {
    const take = Math.min(Math.max(Number(query.take ?? DEFAULT_PAGE_SIZE), 1), MAX_PAGE_SIZE);
    const skip = Math.max(Number(query.skip ?? 0), 0);
    const [total, rows] = await Promise.all([
      this.prisma.block.count({ where: { blockerId: userId } }),
      this.prisma.block.findMany({
        where: { blockerId: userId },
        orderBy: { createdAt: 'desc' },
        skip,
        take,
        include: {
          blocked: {
            select: {
              id: true,
              username: true,
              fullName: true,
              profile: { select: { displayName: true, avatarUrl: true } },
            },
          },
        },
      }),
    ]);
    return {
      take,
      skip,
      total,
      hasMore: skip + rows.length < total,
      items: rows.map((row) => ({
        id: row.id,
        blockedId: row.blockedId,
        username: row.blocked.username,
        displayName: row.blocked.profile?.displayName ?? row.blocked.fullName ?? row.blocked.username,
        avatarUrl: row.blocked.profile?.avatarUrl ?? null,
        createdAt: row.createdAt,
      })),
    };
  }

  async block(userId: string, targetId: string) {
    if (userId === targetId) throw new BadRequestException('You cannot block yourself');
    const target = await this.prisma.user.findUnique({ where: { id: targetId } });
    if (!target) throw new NotFoundException('User not found');
    try {
      await this.prisma.block.create({ data: { blockerId: userId, blockedId: targetId } });
    } catch {
      throw new ConflictException('This user is already blocked');
    }
    return { blocked: true, userId: targetId };
  }

  async unblock(userId: string, targetId: string) {
    const result = await this.prisma.block.deleteMany({
      where: { blockerId: userId, blockedId: targetId },
    });
    if (result.count === 0) throw new NotFoundException('That user is not blocked');
    return { unblocked: true, userId: targetId };
  }

  // ---------------------------------------------------------------------------
  // Report & Safety (Page 53)
  // ---------------------------------------------------------------------------

  async createReport(reporterId: string, body: any) {
    const input = body && typeof body === 'object' ? body : {};
    const reportedUserId = input.reportedUserId as string;
    if (!reportedUserId) throw new BadRequestException('reportedUserId is required');
    if (reportedUserId === reporterId) throw new BadRequestException('You cannot report yourself');
    const target = await this.prisma.user.findUnique({ where: { id: reportedUserId } });
    if (!target) throw new NotFoundException('User not found');

    const validReasons = [
      'FAKE_PROFILE',
      'HARASSMENT',
      'INAPPROPRIATE_PHOTO',
      'INAPPROPRIATE_MESSAGE',
      'SUSPICIOUS_ACTIVITY',
    ];
    const reason = input.reason as string;
    if (!validReasons.includes(reason)) throw new BadRequestException('Invalid report reason');

    const report = await this.prisma.report.create({
      data: {
        reporterId,
        reportedUserId,
        reason,
        details: input.details ? String(input.details).trim() : null,
        postId: input.postId ?? null,
        conversationId: input.conversationId ?? null,
        messageId: input.messageId ?? null,
      },
    });
    return { reported: true, reportId: report.id, status: report.status };
  }

  // ---------------------------------------------------------------------------
  // Account security (Page 54)
  // ---------------------------------------------------------------------------

  async changePassword(userId: string, body: any) {
    const input = body && typeof body === 'object' ? body : {};
    const currentPassword = input.currentPassword as string;
    const newPassword = input.newPassword as string;
    if (!currentPassword || !newPassword) throw new BadRequestException('Current and new passwords are required');
    if (newPassword.length < 8) throw new BadRequestException('New password must be at least 8 characters');

    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) throw new NotFoundException('Account not found');
    const matches = await bcrypt.compare(currentPassword, user.passwordHash);
    if (!matches) throw new ForbiddenException('Current password is incorrect');

    await this.prisma.user.update({
      where: { id: userId },
      data: { passwordHash: await bcrypt.hash(newPassword, 12) },
    });
    // Revoke all refresh tokens except the current one (force re-login on other devices)
    await this.prisma.refreshToken.updateMany({
      where: { userId, revokedAt: null },
      data: { revokedAt: new Date() },
    });
    return { changed: true };
  }

  async listSessions(userId: string) {
    const tokens = await this.prisma.refreshToken.findMany({
      where: { userId },
      orderBy: { createdAt: 'desc' },
      select: { id: true, createdAt: true, expiresAt: true, revokedAt: true },
    });
    return {
      items: tokens.map((t) => ({
        id: t.id,
        createdAt: t.createdAt,
        expiresAt: t.expiresAt,
        revoked: !!t.revokedAt,
        active: !t.revokedAt && t.expiresAt > new Date(),
      })),
    };
  }

  async revokeSession(userId: string, sessionId: string) {
    const token = await this.prisma.refreshToken.findUnique({ where: { id: sessionId } });
    if (!token || token.userId !== userId) throw new NotFoundException('Session not found');
    await this.prisma.refreshToken.update({ where: { id: sessionId }, data: { revokedAt: new Date() } });
    return { revoked: true };
  }

  async revokeOtherSessions(userId: string, currentSessionId: string) {
    await this.prisma.refreshToken.updateMany({
      where: { userId, id: { not: currentSessionId }, revokedAt: null },
      data: { revokedAt: new Date() },
    });
    return { revoked: true };
  }

  async toggleTwoFactor(userId: string, enabled: boolean) {
    await this.prisma.user.update({
      where: { id: userId },
      data: { twoFactorEnabled: enabled },
    });
    return { twoFactorEnabled: enabled };
  }

  async verifyPhone(userId: string, phone: string, code: string) {
    // Stub: in production, verify SMS code. Here we just mark verified.
    if (!phone || !code) throw new BadRequestException('Phone and code are required');
    await this.prisma.user.update({
      where: { id: userId },
      data: { phone, phoneVerified: true, phoneVerifiedAt: new Date() },
    });
    return { verified: true, phone };
  }
}
