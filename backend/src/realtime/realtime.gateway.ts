import { Logger } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import {
  OnGatewayConnection,
  OnGatewayDisconnect,
  SubscribeMessage,
  WebSocketGateway,
  WebSocketServer,
} from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';
import { PrismaService } from '../prisma/prisma.service';

/**
 * Socket.IO gateway for live chat: authenticated user rooms for targeting
 * events, typing indicators, and online/offline presence broadcasts to
 * everyone the user shares a conversation with.
 */
@WebSocketGateway({ cors: { origin: true, credentials: true } })
export class RealtimeGateway implements OnGatewayConnection, OnGatewayDisconnect {
  @WebSocketServer()
  server!: Server;

  private readonly logger = new Logger(RealtimeGateway.name);
  private readonly socketsByUser = new Map<string, Set<string>>();
  private readonly offlineListeners = new Set<(userId: string) => void>();

  constructor(
    private readonly jwt: JwtService,
    private readonly prisma: PrismaService,
  ) {}

  async handleConnection(client: Socket) {
    const token = this.extractToken(client);
    let userId: string | null = null;
    try {
      const payload = this.jwt.verify(token, {
        secret: process.env.JWT_ACCESS_SECRET ?? 'development-access-secret',
      });
      userId = typeof payload?.sub === 'string' ? payload.sub : null;
    } catch {
      userId = null;
    }
    if (!userId) {
      client.emit('chat:error', { message: 'Unauthorized' });
      client.disconnect(true);
      return;
    }

    client.data.userId = userId;
    const sockets = this.socketsByUser.get(userId) ?? new Set<string>();
    const wasOffline = sockets.size === 0;
    sockets.add(client.id);
    this.socketsByUser.set(userId, sockets);

    await client.join(`user:${userId}`);
    await this.prisma.user
      .update({ where: { id: userId }, data: { lastActiveAt: new Date() } })
      .catch(() => undefined);

    client.emit('connected', { socketId: client.id, userId });
    client.emit('chat:ready', { userId });
    if (wasOffline) await this.broadcastPresence(userId, true);
  }

  async handleDisconnect(client: Socket) {
    await this.leaveAllLiveRooms(client);
    const userId = client.data?.userId as string | undefined;
    if (!userId) return;
    const sockets = this.socketsByUser.get(userId);
    if (sockets) {
      sockets.delete(client.id);
      if (sockets.size === 0) this.socketsByUser.delete(userId);
    }
    if (!sockets || sockets.size === 0) {
      const now = new Date();
      await this.prisma.user
        .update({ where: { id: userId }, data: { lastActiveAt: now } })
        .catch(() => undefined);
      await this.broadcastPresence(userId, false, now);
      this.notifyOffline(userId);
    }
  }

  /** Subscribes to "user's last socket disconnected" events (used to end calls). */
  onUserOffline(listener: (userId: string) => void): () => void {
    this.offlineListeners.add(listener);
    return () => this.offlineListeners.delete(listener);
  }

  private notifyOffline(userId: string) {
    for (const listener of this.offlineListeners) {
      try {
        listener(userId);
      } catch (error) {
        this.logger.warn(`Offline listener failed for ${userId}: ${error}`);
      }
    }
  }

  /** True when the user has at least one live socket connection. */
  isOnline(userId: string): boolean {
    return (this.socketsByUser.get(userId)?.size ?? 0) > 0;
  }

  emitToUser(userId: string, event: string, payload: unknown) {
    if (!this.server) return;
    this.server.to(`user:${userId}`).emit(event, payload);
  }

  emitToUsers(userIds: string[], event: string, payload: unknown) {
    for (const userId of new Set(userIds)) this.emitToUser(userId, event, payload);
  }

  // --- LIVE rooms (Module 10) ----------------------------------------------

  /** Number of connected sockets currently inside `live:<roomId>`. */
  liveRoomCount(roomId: string): number {
    return this.server?.sockets.adapter.rooms.get(`live:${roomId}`)?.size ?? 0;
  }

  emitToLiveRoom(roomId: string, event: string, payload: unknown) {
    if (!this.server) return;
    this.server.to(`live:${roomId}`).emit(event, payload);
  }

  private async broadcastLiveViewers(roomId: string) {
    this.emitToLiveRoom(roomId, 'live:viewers', {
      roomId,
      viewerCount: this.liveRoomCount(roomId),
    });
  }

  private async leaveLiveRoom(client: Socket, roomId: string) {
    await client.leave(`live:${roomId}`);
    const rooms = (client.data.liveRooms as string[] | undefined) ?? [];
    client.data.liveRooms = rooms.filter((id) => id !== roomId);
    await this.broadcastLiveViewers(roomId);
  }

  private async leaveAllLiveRooms(client: Socket) {
    const rooms = [...((client.data?.liveRooms as string[] | undefined) ?? [])];
    for (const roomId of rooms) {
      try {
        await this.leaveLiveRoom(client, roomId);
      } catch (error) {
        this.logger.warn(`Could not leave live room ${roomId}: ${error}`);
      }
    }
  }

  @SubscribeMessage('live:join')
  async joinLive(client: Socket, payload: { roomId?: string } | string) {
    const userId = client.data?.userId as string | undefined;
    const roomId = (typeof payload === 'string' ? payload : payload?.roomId)?.trim();
    if (!userId || !roomId) return { ok: false, error: 'Live room is required' };
    const room = await this.prisma.liveRoom
      .findUnique({ where: { id: roomId }, select: { id: true, status: true } })
      .catch(() => null);
    if (!room) return { ok: false, error: 'Live room not found' };
    if (room.status !== 'LIVE') return { ok: false, error: 'This live has ended' };
    await client.join(`live:${roomId}`);
    const rooms = (client.data.liveRooms as string[] | undefined) ?? [];
    if (!rooms.includes(roomId)) client.data.liveRooms = [...rooms, roomId];
    await this.broadcastLiveViewers(roomId);
    return { ok: true, roomId, viewerCount: this.liveRoomCount(roomId) };
  }

  @SubscribeMessage('live:leave')
  async leaveLive(client: Socket, payload: { roomId?: string } | string) {
    const roomId = (typeof payload === 'string' ? payload : payload?.roomId)?.trim();
    if (roomId) await this.leaveLiveRoom(client, roomId);
    return { ok: true };
  }

  private extractToken(client: Socket): string {
    const auth = client.handshake.auth as Record<string, unknown> | undefined;
    const header = client.handshake.headers.authorization;
    const raw = (auth?.token ?? header ?? '') as string;
    if (!raw) return '';
    return raw.startsWith('Bearer ') ? raw.slice(7) : raw;
  }

  private async conversationIdsFor(userId: string): Promise<string[]> {
    const memberships = await this.prisma.conversationMember.findMany({
      where: { userId, deletedAt: null },
      select: { conversationId: true },
    });
    return memberships.map((membership) => membership.conversationId);
  }

  private async partnerIds(userId: string): Promise<string[]> {
    const conversationIds = await this.conversationIdsFor(userId);
    if (!conversationIds.length) return [];
    const others = await this.prisma.conversationMember.findMany({
      where: { conversationId: { in: conversationIds }, userId: { not: userId } },
      select: { userId: true },
    });
    return [...new Set(others.map((other) => other.userId))];
  }

  private async isMember(userId: string, conversationId: string): Promise<boolean> {
    if (!conversationId) return false;
    const member = await this.prisma.conversationMember
      .findUnique({ where: { conversationId_userId: { conversationId, userId } }, select: { userId: true } })
      .catch(() => null);
    return !!member;
  }

  private async broadcastPresence(userId: string, isOnline: boolean, lastSeenAt: Date = new Date()) {
    try {
      const partners = await this.partnerIds(userId);
      this.emitToUsers(partners, 'chat:presence', {
        userId,
        isOnline,
        lastSeenAt: lastSeenAt.toISOString(),
      });
    } catch (error) {
      this.logger.warn(`Could not broadcast presence for ${userId}: ${error}`);
    }
  }

  @SubscribeMessage('chat:join')
  async joinChat(client: Socket, payload: { conversationId?: string } | string) {
    const userId = client.data?.userId as string | undefined;
    const conversationId = typeof payload === 'string' ? payload : payload?.conversationId;
    if (!userId || !conversationId || !(await this.isMember(userId, conversationId))) {
      return { ok: false };
    }
    await client.join(`conversation:${conversationId}`);
    return { ok: true };
  }

  @SubscribeMessage('chat:leave')
  async leaveChat(client: Socket, payload: { conversationId?: string } | string) {
    const conversationId = typeof payload === 'string' ? payload : payload?.conversationId;
    if (conversationId) await client.leave(`conversation:${conversationId}`);
    return { ok: true };
  }

  @SubscribeMessage('chat:typing')
  async typing(client: Socket, payload: { conversationId?: string; typing?: boolean }) {
    const userId = client.data?.userId as string | undefined;
    const conversationId = payload?.conversationId;
    if (!userId || !conversationId || !(await this.isMember(userId, conversationId))) return;
    const others = await this.prisma.conversationMember.findMany({
      where: { conversationId, userId: { not: userId } },
      select: { userId: true },
    });
    this.emitToUsers(
      others.map((other) => other.userId),
      'chat:typing',
      { conversationId, userId, typing: payload?.typing !== false },
    );
  }

  // --- Legacy events kept so older realtime clients keep working -----------

  @SubscribeMessage('conversation.join')
  async joinConversation(client: Socket, conversationId: string) {
    const userId = client.data?.userId as string | undefined;
    if (userId && (await this.isMember(userId, conversationId))) {
      await client.join(`conversation:${conversationId}`);
    }
  }

  @SubscribeMessage('conversation.message')
  relayMessage(client: Socket, payload: { conversationId: string; message: unknown }) {
    const userId = client.data?.userId as string | undefined;
    if (!userId || !payload?.conversationId) return;
    this.server
      .to(`conversation:${payload.conversationId}`)
      .emit('conversation.message', { ...(typeof payload.message === 'object' && payload.message ? payload.message : {}), senderId: userId });
  }
}
