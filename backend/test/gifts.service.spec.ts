import { BadRequestException, ConflictException } from '@nestjs/common';
import { GiftsService } from '../src/gifts/gifts.service';

describe('GiftsService', () => {
  function make() {
    const prisma: any = {
      wallet: { findUnique: jest.fn(), update: jest.fn() },
      giftSend: { findMany: jest.fn(), count: jest.fn(), create: jest.fn() },
      user: { findUnique: jest.fn() },
      ledgerEntry: { findMany: jest.fn(), count: jest.fn(), create: jest.fn() },
      $transaction: jest.fn(async (fn: any) => fn(prisma)),
    };
    const service = new GiftsService(prisma);
    return { prisma, service };
  }

  it('returns catalog categories and filters by category', async () => {
    const { service } = make();
    const all = await service.catalog();
    expect(all.categories.map((c: any) => c.id)).toEqual([
      'flowers',
      'hearts',
      'romantic',
      'luxury',
      'animated',
      'special',
    ]);
    expect(all.items.length).toBeGreaterThan(10);

    const flowers = await service.catalog('flowers');
    expect(flowers.category).toBe('flowers');
    expect(flowers.items.every((g: any) => g.category === 'flowers')).toBe(true);
  });

  it('rejects invalid category and invalid gift code', async () => {
    const { service } = make();
    await expect(service.catalog('cars')).rejects.toBeInstanceOf(BadRequestException);
    await expect(service.sendGift('u1', { recipientId: 'u2', giftCode: 'nope' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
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
    expect(result.balance).toBe(90);
    expect(result.send.gift.code).toBe('rose');
    expect(result.send.gift.priceCoins).toBe(10);
    expect(result.send.recipient?.username).toBe('kai');

    expect(prisma.wallet.update).toHaveBeenCalledWith({ where: { id: 'w1' }, data: { balance: 90n } });
    expect(prisma.wallet.update).toHaveBeenCalledWith({ where: { id: 'w2' }, data: { balance: 30n } });
    expect(prisma.ledgerEntry.create).toHaveBeenCalledTimes(2);
    expect(prisma.ledgerEntry.create).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ type: 'GIFT_SENT', amount: -10n, balanceAfter: 90n, idempotencyKey: 'gift:g1:sent' }),
    }));
    expect(prisma.ledgerEntry.create).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ type: 'GIFT_RECEIVED', amount: 10n, balanceAfter: 30n, idempotencyKey: 'gift:g1:received' }),
    }));
  });

  it('rejects send when balance is insufficient', async () => {
    const { service, prisma } = make();
    prisma.user.findUnique.mockResolvedValueOnce({ id: 'u2', status: 'ACTIVE', username: 'kai', fullName: 'Kai', profile: { displayName: 'Kai', avatarUrl: null } });
    prisma.wallet.findUnique
      .mockResolvedValueOnce({ id: 'w1', userId: 'u1', balance: 5n })
      .mockResolvedValueOnce({ id: 'w2', userId: 'u2', balance: 20n });

    await expect(service.sendGift('u1', { recipientId: 'u2', giftCode: 'rose' })).rejects.toBeInstanceOf(
      ConflictException,
    );
    expect(prisma.giftSend.create).not.toHaveBeenCalled();
    expect(prisma.ledgerEntry.create).not.toHaveBeenCalled();
  });
});
