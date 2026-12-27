import { BadRequestException, ConflictException, NotFoundException } from '@nestjs/common';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { GiftsService } from '../src/gifts/gifts.service';
import { GIFT_CATALOG, GIFT_CATEGORIES } from '../src/gifts/gifts.constants';

describe('TikTok LIVE gift catalogue', () => {
  const byName = (name: string) => GIFT_CATALOG.find((gift) => gift.name === name);

  it('contains the required TikTok LIVE gifts with real names and prices', () => {
    const expected: Record<string, number | null> = {
      Lion: 29999,
      'Baby Lion': null,
      'Heart Me': 1,
      Rose: 1,
      Perfume: 20,
      Galaxy: 1000,
      Rocket: 5,
      'Money Gun': 500,
      'Drama Queen': 5000,
      Swan: 699,
    };
    for (const [name, price] of Object.entries(expected)) {
      const gift = byName(name);
      expect(gift).toBeDefined();
      expect(gift?.priceCoins).toBe(price);
    }
  });

  it('does not include TikTok-branded gift names', () => {
    const branded = GIFT_CATALOG.filter((gift) => /tiktok/i.test(gift.name));
    expect(branded).toEqual([]);
    expect(GIFT_CATALOG.some((gift) => ['tiktok', 'tiktok_universe', 'tiktok_universe_plus', 'tiktok_stars', 'tiktok_wonderland'].includes(gift.code))).toBe(false);
  });

  it('orders verified gifts cheapest -> most expensive and keeps unverified gifts at the end', () => {
    const verified = GIFT_CATALOG.filter((gift) => gift.verified);
    const unverified = GIFT_CATALOG.filter((gift) => !gift.verified);
    const prices = verified.map((gift) => gift.priceCoins as number);
    expect(prices).toEqual([...prices].sort((a, b) => a - b));
    expect(GIFT_CATALOG.slice(0, verified.length).every((gift) => gift.verified)).toBe(true);
    expect(GIFT_CATALOG.slice(verified.length).every((gift) => !gift.verified)).toBe(true);
    expect(unverified.map((gift) => gift.name)).toEqual(
      expect.arrayContaining(['Baby Lion', 'Rocket', 'Drama Queen']),
    );
  });

  it('enforces verification metadata and bundled icons', () => {
    const codes = new Set<string>();
    for (const gift of GIFT_CATALOG) {
      expect(codes.has(gift.code)).toBe(false);
      codes.add(gift.code);
      expect(gift.priceCoins === null || (Number.isInteger(gift.priceCoins) && gift.priceCoins > 0)).toBe(true);
      expect(GIFT_CATEGORIES.some((category) => category.id === gift.category)).toBe(true);
      if (gift.verified) {
        expect(gift.priceCoins).not.toBeNull();
        expect(gift.sources.length).toBeGreaterThanOrEqual(2);
        expect(gift.verificationNote).toBeNull();
        expect(gift.icon).toBe(`assets/gifts/${gift.code}.webp`);
        const iconPath = join(__dirname, '..', '..', 'mobile', gift.icon as string);
        expect(existsSync(iconPath)).toBe(true);
      } else {
        expect(gift.verified).toBe(false);
        expect(gift.verificationNote).toBeTruthy();
      }
      if (gift.icon) {
        const iconPath = join(__dirname, '..', '..', 'mobile', gift.icon);
        expect(existsSync(iconPath)).toBe(true);
      }
    }
  });

  it('marks conflicting or retired prices instead of guessing', () => {
    const rocket = byName('Rocket');
    expect(rocket?.verified).toBe(false);
    expect(rocket?.verificationStatus).toBe('conflicting');
    expect(rocket?.verificationNote).toMatch(/disagree/i);

    const dramaQueen = byName('Drama Queen');
    expect(dramaQueen?.verified).toBe(false);
    expect(dramaQueen?.verificationStatus).toBe('retired');

    const babyLion = byName('Baby Lion');
    expect(babyLion?.verified).toBe(false);
    expect(babyLion?.priceCoins).toBeNull();
    expect(babyLion?.verificationStatus).toBe('unlisted');
  });
});

describe('GiftsService', () => {
  function make() {
    const prisma: any = {
      wallet: { findUnique: jest.fn(), create: jest.fn(), update: jest.fn() },
      giftSend: { findMany: jest.fn(), count: jest.fn(), create: jest.fn() },
      user: { findUnique: jest.fn() },
      liveRoom: { findUnique: jest.fn() },
      ledgerEntry: { findMany: jest.fn(), count: jest.fn(), create: jest.fn() },
      $transaction: jest.fn(async (fn: any) => fn(prisma)),
    };
    const service = new GiftsService(prisma);
    return { prisma, service };
  }

  it('returns catalog categories, verification metadata and filters by category', async () => {
    const { service } = make();
    const all = await service.catalog();
    expect(all.categories.map((c: any) => c.id)).toEqual([
      'popular',
      'love',
      'animals',
      'fantasy',
      'luxury',
      'fanclub',
    ]);
    expect(all.items.length).toBe(GIFT_CATALOG.length);
    expect(all.total).toBe(GIFT_CATALOG.length);
    expect(all.sort).toBe('price_asc');
    expect(all.checkedAt).toBe('2026-12-27');
    expect(all.references.length).toBeGreaterThanOrEqual(6);
    expect(all.unverifiedCount).toBe(3);
    expect(all.items[0].priceCoins).toBe(1);
    expect(all.items[all.items.length - 1].verified).toBe(false);
    const firstVerified = all.items.filter((g: any) => g.verified).map((g: any) => g.priceCoins as number);
    expect(firstVerified).toEqual([...firstVerified].sort((a, b) => a - b));

    const animals = await service.catalog('animals');
    expect(animals.category).toBe('animals');
    expect(animals.items.length).toBeGreaterThan(3);
    expect(animals.items.every((g: any) => g.category === 'animals')).toBe(true);
  });

  it('searches the catalogue by name and keeps price ordering', async () => {
    const { service } = make();
    const lion = await service.catalog(undefined, '  LION ');
    expect(lion.query).toBe('lion');
    expect(lion.items.map((g: any) => g.name)).toEqual(['Lion', 'Leon and Lion', 'Baby Lion']);
    expect(lion.verifiedCount).toBe(2);
    expect(lion.unverifiedCount).toBe(1);

    const falcon = await service.catalog(undefined, 'falcon');
    expect(falcon.items.map((g: any) => g.name)).toEqual(['Falcon', 'Thunder Falcon']);

    const removed = await service.catalog(undefined, 'tiktok universe');
    expect(removed.items).toEqual([]);

    const heart = await service.catalog('love', 'hand');
    expect(heart.items.map((g: any) => g.name)).toEqual(['Hand Heart']);

    const none = await service.catalog(undefined, 'zzz-no-gift');
    expect(none.items).toEqual([]);
    expect(none.count).toBe(0);
  });

  it('rejects invalid category, invalid search type and invalid gift code', async () => {
    const { service } = make();
    await expect(service.catalog('cars')).rejects.toBeInstanceOf(BadRequestException);
    await expect(service.catalog(undefined, { q: 'rose' })).rejects.toBeInstanceOf(BadRequestException);
    await expect(service.sendGift('u1', { recipientId: 'u2', giftCode: 'nope' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
  });

  it('refuses to send gifts whose TikTok coin price is not verified', async () => {
    const { service, prisma } = make();
    for (const code of ['baby_lion', 'rocket', 'drama_queen']) {
      await expect(
        service.sendGift('u1', { recipientId: 'u2', giftCode: code }),
      ).rejects.toBeInstanceOf(BadRequestException);
    }
    expect(prisma.$transaction).not.toHaveBeenCalled();
  });

  it('rejects self-send and missing recipient', async () => {
    const { service, prisma } = make();
    await expect(service.sendGift('u1', { recipientId: 'u1', giftCode: 'rose' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
    await expect(service.sendGift('u1', { recipientId: '', giftCode: 'rose' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(prisma.$transaction).not.toHaveBeenCalled();
  });

  it('sends a gift atomically and records both ledger entries', async () => {
    const { service, prisma } = make();
    prisma.user.findUnique
      .mockResolvedValueOnce({ id: 'u2', status: 'ACTIVE', username: 'kai', fullName: 'Kai', profile: { displayName: 'Kai', avatarUrl: null } }) // recipient lookup
      .mockResolvedValueOnce({ id: 'u1', username: 'nova', fullName: 'Nova', profile: { displayName: 'Nova', avatarUrl: null } }); // sender shape
    prisma.wallet.findUnique
      .mockResolvedValueOnce({ id: 'w1', userId: 'u1', balance: 100n }) // sender wallet
      .mockResolvedValueOnce({ id: 'w2', userId: 'u2', balance: 20n }); // recipient wallet
    prisma.wallet.update.mockResolvedValue({});
    prisma.giftSend.create.mockImplementation(async ({ data }: any) => ({
      id: 'g1',
      ...data,
      createdAt: new Date('2026-12-26T00:00:00.000Z'),
      sender: { id: 'u1', username: 'nova', fullName: 'Nova', profile: { displayName: 'Nova', avatarUrl: null } },
      recipient: { id: 'u2', username: 'kai', fullName: 'Kai', profile: { displayName: 'Kai', avatarUrl: null } },
    }));
    prisma.ledgerEntry.create.mockResolvedValue({});

    const result = await service.sendGift('u1', { recipientId: 'u2', giftCode: 'rose' });

    expect(result.ok).toBe(true);
    expect(result.balance).toBe(99);
    expect(result.send.gift.code).toBe('rose');
    expect(result.send.gift.name).toBe('Rose');
    expect(result.send.gift.priceCoins).toBe(1);
    expect(result.send.gift.icon).toBe('assets/gifts/rose.webp');
    expect(result.send.gift.categoryLabel).toBe('Popular');
    expect(result.send.gift.verified).toBe(true);
    expect(result.send.recipient?.username).toBe('kai');

    expect(prisma.wallet.update).toHaveBeenCalledWith({ where: { id: 'w1' }, data: { balance: 99n } });
    expect(prisma.wallet.update).toHaveBeenCalledWith({ where: { id: 'w2' }, data: { balance: 21n } });
    expect(prisma.ledgerEntry.create).toHaveBeenCalledTimes(2);
    expect(prisma.ledgerEntry.create).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ type: 'GIFT_SENT', amount: -1n, balanceAfter: 99n, idempotencyKey: 'gift:g1:sent' }),
    }));
    expect(prisma.ledgerEntry.create).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ type: 'GIFT_RECEIVED', amount: 1n, balanceAfter: 21n, idempotencyKey: 'gift:g1:received' }),
    }));
  });

  it('deducts the exact TikTok coin price for a mid-tier gift', async () => {
    const { service, prisma } = make();
    prisma.user.findUnique
      .mockResolvedValueOnce({ id: 'u2', status: 'ACTIVE', username: 'kai', fullName: 'Kai', profile: { displayName: 'Kai', avatarUrl: null } })
      .mockResolvedValueOnce({ id: 'u1', username: 'nova', fullName: 'Nova', profile: { displayName: 'Nova', avatarUrl: null } });
    prisma.wallet.findUnique
      .mockResolvedValueOnce({ id: 'w1', userId: 'u1', balance: 1000n })
      .mockResolvedValueOnce({ id: 'w2', userId: 'u2', balance: 0n });
    prisma.giftSend.create.mockImplementation(async ({ data }: any) => ({
      id: 'g2',
      ...data,
      createdAt: new Date('2026-12-26T00:00:00.000Z'),
    }));
    prisma.ledgerEntry.create.mockResolvedValue({});

    const result = await service.sendGift('u1', { recipientId: 'u2', giftCode: 'swan' });

    expect(result.balance).toBe(301);
    expect(result.gift.priceCoins).toBe(699);
    expect(result.send.gift.categoryLabel).toBe('Animals');
    expect(prisma.wallet.update).toHaveBeenCalledWith({ where: { id: 'w1' }, data: { balance: 301n } });
    expect(prisma.wallet.update).toHaveBeenCalledWith({ where: { id: 'w2' }, data: { balance: 699n } });
  });

  it('rejects send when balance is insufficient', async () => {
    const { service, prisma } = make();
    prisma.user.findUnique.mockResolvedValueOnce({ id: 'u2', status: 'ACTIVE', username: 'kai', fullName: 'Kai', profile: { displayName: 'Kai', avatarUrl: null } });
    prisma.wallet.findUnique
      .mockResolvedValueOnce({ id: 'w1', userId: 'u1', balance: 5n })
      .mockResolvedValueOnce({ id: 'w2', userId: 'u2', balance: 20n });

    await expect(service.sendGift('u1', { recipientId: 'u2', giftCode: 'perfume' })).rejects.toBeInstanceOf(
      ConflictException,
    );
    expect(prisma.giftSend.create).not.toHaveBeenCalled();
    expect(prisma.ledgerEntry.create).not.toHaveBeenCalled();
  });

  describe('live room gifting', () => {
    function primeSend(prisma: any, room: any) {
      prisma.liveRoom.findUnique.mockResolvedValueOnce(room);
      prisma.user.findUnique
        .mockResolvedValueOnce({ id: 'u2', status: 'ACTIVE', username: 'kai', fullName: 'Kai', profile: { displayName: 'Kai', avatarUrl: null } })
        .mockResolvedValueOnce({ id: 'u1', username: 'nova', fullName: 'Nova', profile: { displayName: 'Nova', avatarUrl: null } });
      prisma.wallet.findUnique
        .mockResolvedValueOnce({ id: 'w1', userId: 'u1', balance: 1000n })
        .mockResolvedValueOnce({ id: 'w2', userId: 'u2', balance: 0n });
      prisma.giftSend.create.mockImplementation(async ({ data }: any) => ({
        id: 'g-live',
        ...data,
        createdAt: new Date('2026-12-27T00:00:00.000Z'),
      }));
      prisma.ledgerEntry.create.mockResolvedValue({});
    }

    it('stores the live room on the gift and broadcasts live:gift to everyone in the room', async () => {
      const { prisma } = make();
      const realtime = { emitToLiveRoom: jest.fn() } as any;
      const service = new GiftsService(prisma, realtime);
      primeSend(prisma, { id: 'room1', status: 'LIVE', hostId: 'u2' });

      const result = await service.sendGift('u1', { recipientId: 'u2', giftCode: 'money_gun', liveRoomId: 'room1' });

      expect(result.ok).toBe(true);
      expect(result.balance).toBe(500);
      expect(result.send.liveRoomId).toBe('room1');
      expect(prisma.giftSend.create).toHaveBeenCalledWith(expect.objectContaining({
        data: expect.objectContaining({ liveRoomId: 'room1', giftCode: 'money_gun', priceCoins: 500 }),
      }));
      expect(realtime.emitToLiveRoom).toHaveBeenCalledTimes(1);
      expect(realtime.emitToLiveRoom).toHaveBeenCalledWith('room1', 'live:gift', expect.objectContaining({
        roomId: 'room1',
        sendId: 'g-live',
        gift: expect.objectContaining({ code: 'money_gun', name: 'Money Gun', priceCoins: 500, icon: 'assets/gifts/money_gun.webp' }),
        sender: expect.objectContaining({ id: 'u1', username: 'nova' }),
      }));
    });

    it('refuses live gifts when the room is ended, missing, or the recipient is not the host', async () => {
      for (const scenario of [
        { room: { id: 'room1', status: 'ENDED', hostId: 'u2' }, error: BadRequestException },
        { room: { id: 'room1', status: 'LIVE', hostId: 'someone-else' }, error: BadRequestException },
        { room: null, error: NotFoundException },
      ]) {
        const { prisma } = make();
        const realtime = { emitToLiveRoom: jest.fn() } as any;
        const service = new GiftsService(prisma, realtime);
        prisma.liveRoom.findUnique.mockResolvedValueOnce(scenario.room);
        prisma.user.findUnique.mockResolvedValueOnce({
          id: 'u2', status: 'ACTIVE', username: 'kai', fullName: 'Kai', profile: { displayName: 'Kai', avatarUrl: null },
        });

        await expect(
          service.sendGift('u1', { recipientId: 'u2', giftCode: 'rose', liveRoomId: 'room1' }),
        ).rejects.toBeInstanceOf(scenario.error);
        expect(prisma.$transaction).not.toHaveBeenCalled();
        expect(realtime.emitToLiveRoom).not.toHaveBeenCalled();
      }
    });

    it('rejects malformed liveRoomId values without touching wallets', async () => {
      const { prisma } = make();
      const service = new GiftsService(prisma);
      await expect(
        service.sendGift('u1', { recipientId: 'u2', giftCode: 'rose', liveRoomId: 42 }),
      ).rejects.toBeInstanceOf(BadRequestException);
      expect(prisma.$transaction).not.toHaveBeenCalled();
    });
  });
});
