import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { LiveService } from '../src/live/live.service';
import {
  LIVE_CATEGORIES,
  normalizeLiveCategory,
  normalizeLiveStatus,
  normalizeLiveTitle,
} from '../src/live/live.constants';

function make() {
  const prisma: any = {
    user: { findUnique: jest.fn() },
    liveRoom: { findMany: jest.fn(), findUnique: jest.fn(), findFirst: jest.fn(), create: jest.fn(), update: jest.fn(), count: jest.fn() },
    giftSend: { groupBy: jest.fn() },
  };
  const realtime: any = {
    liveRoomCount: jest.fn(() => 0),
    emitToLiveRoom: jest.fn(),
  };
  const service = new LiveService(prisma, realtime);
  return { prisma, realtime, service };
}

const host = { id: 'h1', username: 'nova', fullName: 'Nova', profile: { displayName: 'Nova', avatarUrl: null } };

describe('live room helpers', () => {
  it('normalizes and validates titles', () => {
    expect(normalizeLiveTitle('  Late   night chat  ')).toBe('Late night chat');
    expect(() => normalizeLiveTitle('')).toThrow(BadRequestException);
    expect(() => normalizeLiveTitle('ab')).toThrow(BadRequestException);
    expect(() => normalizeLiveTitle('x'.repeat(81))).toThrow(BadRequestException);
    expect(() => normalizeLiveTitle(42)).toThrow(BadRequestException);
  });

  it('accepts only supported live categories (case-insensitive, defaults to Chat)', () => {
    expect(normalizeLiveCategory(undefined)).toBe('Chat');
    expect(normalizeLiveCategory('music')).toBe('Music');
    expect(LIVE_CATEGORIES).toContain('Gaming');
    expect(() => normalizeLiveCategory('Cooking')).toThrow(BadRequestException);
  });

  it('normalizes status filters', () => {
    expect(normalizeLiveStatus(undefined)).toBe('live');
    expect(normalizeLiveStatus('ENDED')).toBe('ended');
    expect(normalizeLiveStatus('all')).toBe('all');
    expect(() => normalizeLiveStatus('closed')).toThrow(BadRequestException);
  });
});

describe('LiveService', () => {
  it('lists live rooms with host, viewer count and gift coin totals', async () => {
    const { prisma, realtime, service } = make();
    prisma.liveRoom.findMany.mockResolvedValue([
      { id: 'r1', hostId: 'h1', title: 'Late night chat', category: 'Chat', status: 'LIVE', startedAt: new Date('2026-12-27T10:00:00Z'), endedAt: null, createdAt: new Date('2026-12-27T10:00:00Z'), host },
    ]);
    prisma.liveRoom.count.mockResolvedValue(1);
    prisma.giftSend.groupBy.mockResolvedValue([{ liveRoomId: 'r1', _sum: { priceCoins: 1500 } }]);
    realtime.liveRoomCount.mockReturnValue(4);

    const result = await service.listRooms();

    expect(prisma.liveRoom.findMany).toHaveBeenCalledWith(expect.objectContaining({ where: { status: 'LIVE' }, take: 50 }));
    expect(result).toMatchObject({ status: 'live', liveCount: 1, count: 1 });
    expect(result.categories).toEqual([...LIVE_CATEGORIES]);
    expect(result.rooms[0]).toMatchObject({
      id: 'r1',
      live: true,
      viewerCount: 4,
      coinTotal: 1500,
      host: { id: 'h1', displayName: 'Nova' },
    });
  });

  it('supports ended and all status filters', async () => {
    const { prisma, service } = make();
    prisma.liveRoom.findMany.mockResolvedValue([]);
    prisma.liveRoom.count.mockResolvedValue(2);
    prisma.giftSend.groupBy.mockResolvedValue([]);

    await service.listRooms('ended');
    expect(prisma.liveRoom.findMany).toHaveBeenLastCalledWith(expect.objectContaining({ where: { status: 'ENDED' } }));
    await service.listRooms('all');
    expect(prisma.liveRoom.findMany).toHaveBeenLastCalledWith(expect.objectContaining({ where: {} }));
    expect(prisma.giftSend.groupBy).not.toHaveBeenCalled();
    await expect(service.listRooms('bogus')).rejects.toBeInstanceOf(BadRequestException);
  });

  it('creates a live room for an active host', async () => {
    const { prisma, realtime, service } = make();
    prisma.user.findUnique.mockResolvedValue({ id: 'h1', status: 'ACTIVE' });
    prisma.liveRoom.findFirst.mockResolvedValue(null);
    prisma.liveRoom.create.mockResolvedValue({
      id: 'r2', hostId: 'h1', title: 'Sing with me', category: 'Music', status: 'LIVE',
      startedAt: new Date('2026-12-27T11:00:00Z'), endedAt: null, createdAt: new Date('2026-12-27T11:00:00Z'), host,
    });
    realtime.liveRoomCount.mockReturnValue(1);

    const room = await service.createRoom('h1', { title: 'Sing with me', category: 'music' });

    expect(prisma.liveRoom.create).toHaveBeenCalledWith(expect.objectContaining({
      data: { hostId: 'h1', title: 'Sing with me', category: 'Music' },
    }));
    expect(room).toMatchObject({ id: 'r2', category: 'Music', live: true, viewerCount: 1, coinTotal: 0 });
  });

  it('prevents a host from opening a second active room and validates input', async () => {
    const { prisma, service } = make();
    prisma.user.findUnique.mockResolvedValue({ id: 'h1', status: 'ACTIVE' });
    prisma.liveRoom.findFirst.mockResolvedValue({ id: 'r1' });
    await expect(service.createRoom('h1', { title: 'Another stream' })).rejects.toBeInstanceOf(ConflictException);

    prisma.user.findUnique.mockResolvedValue({ id: 'h1', status: 'ACTIVE' });
    prisma.liveRoom.findFirst.mockResolvedValue(null);
    await expect(service.createRoom('h1', { title: 'x' })).rejects.toBeInstanceOf(BadRequestException);
    await expect(service.createRoom('h1', { title: 'Valid title', category: 'Cooking' })).rejects.toBeInstanceOf(BadRequestException);
    expect(prisma.liveRoom.create).not.toHaveBeenCalled();
  });

  it('only lets the host end a room and notifies viewers once', async () => {
    const { prisma, realtime, service } = make();
    const live = {
      id: 'r1', hostId: 'h1', title: 'Live', category: 'Chat', status: 'LIVE',
      startedAt: new Date('2026-12-27T10:00:00Z'), endedAt: null, createdAt: new Date('2026-12-27T10:00:00Z'), host,
    };
    prisma.liveRoom.findUnique.mockResolvedValueOnce(live);
    await expect(service.endRoom('other', 'r1')).rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.liveRoom.update).not.toHaveBeenCalled();

    prisma.liveRoom.findUnique.mockResolvedValueOnce(live);
    prisma.liveRoom.update.mockResolvedValue({ ...live, status: 'ENDED', endedAt: new Date('2026-12-27T12:00:00Z') });
    prisma.giftSend.groupBy.mockResolvedValue([]);
    const ended = await service.endRoom('h1', 'r1');

    expect(ended.live).toBe(false);
    expect(ended.status).toBe('ENDED');
    expect(realtime.emitToLiveRoom).toHaveBeenCalledWith('r1', 'live:ended', expect.objectContaining({ roomId: 'r1' }));
    expect(realtime.emitToLiveRoom).toHaveBeenCalledTimes(1);

    // Ending an already ended room is idempotent and does not broadcast again.
    prisma.liveRoom.findUnique.mockResolvedValueOnce({ ...live, status: 'ENDED', endedAt: new Date('2026-12-27T12:00:00Z') });
    const again = await service.endRoom('h1', 'r1');
    expect(again.status).toBe('ENDED');
    expect(realtime.emitToLiveRoom).toHaveBeenCalledTimes(1);
  });

  it('returns NotFound for unknown rooms', async () => {
    const { prisma, service } = make();
    prisma.liveRoom.findUnique.mockResolvedValue(null);
    await expect(service.getRoom('missing')).rejects.toBeInstanceOf(NotFoundException);
    await expect(service.endRoom('h1', 'missing')).rejects.toBeInstanceOf(NotFoundException);
    await expect(service.getRoom('')).rejects.toBeInstanceOf(BadRequestException);
  });
});
