import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma, NotificationType } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { RealtimeGateway } from '../realtime/realtime.gateway';

const DEFAULT_PAGE_SIZE = 20;
const MAX_PAGE_SIZE = 100;

const TYPE_TO_SETTINGS: Record<string, string> = {
  FOLLOW: 'social',
  MESSAGE: 'messages',
  MATCH: 'matches',
  LIKE: 'social',
  COMMENT: 'social',
  GIFT: 'social',
  CALL: 'calls',
  SUBSCRIPTION: 'promotional',
  SYSTEM: 'promotional',
};

interface NotificationRow {
  id: string;
  type: string;
  title: string;
  body: string | null;
  data: Json | null;
  read: boolean;
  createdAt: Date;
  readAt: Date | null;
}

type Json = Prisma.JsonValue;

@Injectable()
export class NotificationsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly realtime: RealtimeGateway,
  ) {}

  /** Returns the settings row for [userId], creating defaults when absent. */
  async getSettings(userId: string) {
    let settings = await this.prisma.notificationSettings.findUnique({
      where: { userId },
    });
    if (!settings) {
      settings = await this.prisma.notificationSettings.create({
        data: { userId },
      });
    }
    return settings;
  }

  /** Returns `{items, total, unreadCount}` for the signed-in user. */
  async listNotifications(
    userId: string,
    query: { take?: unknown; skip?: unknown; unreadOnly?: unknown },
  ) {
    const take = Math.min(
      Math.max(Number(query.take ?? DEFAULT_PAGE_SIZE), 1),
      MAX_PAGE_SIZE,
    );
    const skip = Math.max(Number(query.skip ?? 0), 0);
    const unreadOnly = query.unreadOnly === 'true';
    const where: Prisma.NotificationWhereInput = {
      userId,
      ...(unreadOnly ? { read: false } : {}),
    };
    const [total, unreadCount, items] = await Promise.all([
      this.prisma.notification.count({ where: { userId } }),
      this.prisma.notification.count({ where: { userId, read: false } }),
      this.prisma.notification.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        skip,
        take,
      }),
    ]);
    return {
      take,
      skip,
      total,
      unreadCount,
      hasMore: skip + items.length < total,
      items: items.map((row) => this.shapeNotification(row)),
    };
  }

  /** Marks one notification as read. Returns the updated row. */
  async markRead(userId: string, notificationId: string) {
    const notification = await this.prisma.notification.findUnique({
      where: { id: notificationId },
    });
    if (!notification) throw new NotFoundException('Notification not found');
    if (notification.userId !== userId) {
      throw new ForbiddenException('You cannot mark another user\'s notification');
    }
    const updated = await this.prisma.notification.update({
      where: { id: notificationId },
      data: { read: true, readAt: new Date() },
    });
    return this.shapeNotification(updated);
  }

  /** Marks all of the user's unread notifications as read. */
  async markAllRead(userId: string) {
    await this.prisma.notification.updateMany({
      where: { userId, read: false },
      data: { read: true, readAt: new Date() },
    });
    return { markedRead: true };
  }

  /** Deletes one notification owned by the user. */
  async deleteNotification(userId: string, notificationId: string) {
    const notification = await this.prisma.notification.findUnique({
      where: { id: notificationId },
    });
    if (!notification) throw new NotFoundException('Notification not found');
    if (notification.userId !== userId) {
      throw new ForbiddenException('You cannot delete another user\'s notification');
    }
    await this.prisma.notification.delete({ where: { id: notificationId } });
    return { deleted: true };
  }

  /** Updates notification settings for the signed-in user. */
  async updateSettings(userId: string, body: any) {
    const input = body && typeof body === 'object' ? body : {};
    const allowed: Record<string, boolean> = {};
    for (const key of [
      'messages',
      'calls',
      'matches',
      'social',
      'promotional',
    ] as const) {
      if (input[key] !== undefined) allowed[key] = input[key] === true;
    }
    const settings = await this.getSettings(userId);
    return this.prisma.notificationSettings.update({
      where: { id: settings.id },
      data: allowed,
    });
  }

  /** Creates a notification for [userId] when the user's settings allow it.
   * Emits a `notification:new` Socket.IO event if the user is online. */
  async createNotification(params: {
    userId: string;
    type: NotificationType;
    title: string;
    body?: string;
    data?: Record<string, unknown>;
  }) {
    const { userId, type, title, body, data } = params;
    const settingsCategory = TYPE_TO_SETTINGS[type];
    const settings = await this.getSettings(userId);
    if (!(settings as any)[settingsCategory]) {
      return { suppressed: true };
    }
    const created = await this.prisma.notification.create({
      data: {
        userId,
        type,
        title,
        body: body ?? null,
        data: data ? (data as Prisma.InputJsonValue) : Prisma.DbNull,
      },
    });
    this.realtime.emitToUser(userId, 'notification:new', {
      id: created.id,
      type: created.type,
      title: created.title,
      body: created.body,
      data: created.data,
      read: created.read,
      createdAt: created.createdAt,
    });
    return { created: true, notification: this.shapeNotification(created) };
  }

  private shapeNotification(row: NotificationRow) {
    return {
      id: row.id,
      type: row.type,
      title: row.title,
      body: row.body,
      data: row.data,
      read: row.read,
      createdAt: row.createdAt,
      readAt: row.readAt,
    };
  }
}
