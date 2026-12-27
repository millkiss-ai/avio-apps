import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { RealtimeGateway } from '../realtime/realtime.gateway';
import {
  LIVE_CATEGORIES,
  LIVE_LIMITS,
  normalizeLiveCategory,
  normalizeLiveStatus,
  normalizeLiveTitle,
} from './live.constants';

const LIVE_HOST_SELECT = {
  id: true,
  username: true,
  fullName: true,
  profile: { select: { displayName: true, avatarUrl: true } },
} as const;

type LiveHost = Prisma.UserGetPayload<{ select: typeof LIVE_HOST_SELECT }>;

function shapeHost(host: LiveHost | null | undefined) {
  if (!host) return null;
  return {
    id: host.id,
    username: host.username,
    displayName: host.profile?.displayName || host.fullName || host.username,
    avatarUrl: host.profile?.avatarUrl ?? null,
  };
}

@Injectable()
export class LiveService {
  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly realtime?: RealtimeGateway,
  ) {}

  private shapeRoom(room: any, viewerCount = 0, coinTotal = 0) {
    return {
      id: room.id,
      title: room.title,
      category: room.category,
      status: room.status,
      live: room.status === 'LIVE',
      startedAt: room.startedAt,
      endedAt: room.endedAt ?? null,
      createdAt: room.createdAt,
      host: shapeHost(room.host),
      viewerCount,
      coinTotal,
    };
  }

  private async coinTotals(roomIds: string[]): Promise<Map<string, number>> {
    if (!roomIds.length) return new Map();
    const rows = await this.prisma.giftSend.groupBy({
      by: ['liveRoomId'],
      where: { liveRoomId: { in: roomIds } },
      _sum: { priceCoins: true },
    });
    const totals = new Map<string, number>();
    for (const row of rows) {
      if (row.liveRoomId) totals.set(row.liveRoomId, Number(row._sum?.priceCoins ?? 0));
    }
    return totals;
  }

  async listRooms(status?: unknown) {
    const filter = normalizeLiveStatus(status);
    const where =
      filter === 'live'
        ? { status: 'LIVE' as const }
        : filter === 'ended'
          ? { status: 'ENDED' as const }
          : {};
    const [rooms, liveCount] = await Promise.all([
      this.prisma.liveRoom.findMany({
        where,
        include: { host: { select: LIVE_HOST_SELECT } },
        orderBy: { startedAt: 'desc' },
        take: LIVE_LIMITS.maxTake,
      }),
      this.prisma.liveRoom.count({ where: { status: 'LIVE' } }),
    ]);
    const totals = await this.coinTotals(rooms.map((room: any) => room.id));
    return {
      status: filter,
      categories: [...LIVE_CATEGORIES],
      liveCount,
      count: rooms.length,
      rooms: rooms.map((room: any) =>
        this.shapeRoom(
          room,
          this.realtime?.liveRoomCount(room.id) ?? 0,
          totals.get(room.id) ?? 0,
        ),
      ),
    };
  }

  async getRoom(roomId: unknown) {
    const id = typeof roomId === 'string' ? roomId.trim() : '';
    if (!id) throw new BadRequestException('Live room is required');
    const room = await this.prisma.liveRoom.findUnique({
      where: { id },
      include: { host: { select: LIVE_HOST_SELECT } },
    });
    if (!room) throw new NotFoundException('Live room not found');
    const totals = await this.coinTotals([room.id]);
    return this.shapeRoom(
      room,
      this.realtime?.liveRoomCount(room.id) ?? 0,
      totals.get(room.id) ?? 0,
    );
  }

  async createRoom(hostId: string, body: { title?: unknown; category?: unknown }) {
    const title = normalizeLiveTitle(body?.title);
    const category = normalizeLiveCategory(body?.category);

    const host = await this.prisma.user.findUnique({
      where: { id: hostId },
      select: { id: true, status: true },
    });
    if (!host || host.status !== 'ACTIVE') throw new NotFoundException('Account not found');

    const existing = await this.prisma.liveRoom.findFirst({
      where: { hostId, status: 'LIVE' },
      select: { id: true },
    });
    if (existing) {
      throw new ConflictException('You already have an active live room. End it before going live again.');
    }

    const room = await this.prisma.liveRoom.create({
      data: { hostId, title, category },
      include: { host: { select: LIVE_HOST_SELECT } },
    });
    return this.shapeRoom(room, this.realtime?.liveRoomCount(room.id) ?? 0, 0);
  }

  async endRoom(hostId: string, roomId: unknown) {
    const id = typeof roomId === 'string' ? roomId.trim() : '';
    if (!id) throw new BadRequestException('Live room is required');
    const room = await this.prisma.liveRoom.findUnique({
      where: { id },
      include: { host: { select: LIVE_HOST_SELECT } },
    });
    if (!room) throw new NotFoundException('Live room not found');
    if (room.hostId !== hostId) throw new ForbiddenException('Only the host can end this live room');

    let finalRoom: any = room;
    if (room.status === 'LIVE') {
      finalRoom = await this.prisma.liveRoom.update({
        where: { id },
        data: { status: 'ENDED', endedAt: new Date() },
        include: { host: { select: LIVE_HOST_SELECT } },
      });
      this.realtime?.emitToLiveRoom(id, 'live:ended', {
        roomId: id,
        endedAt: finalRoom.endedAt,
      });
    }
    const totals = await this.coinTotals([id]);
    return this.shapeRoom(finalRoom, this.realtime?.liveRoomCount(id) ?? 0, totals.get(id) ?? 0);
  }
}
