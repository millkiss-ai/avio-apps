import { BadRequestException, ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

const ENTRY_USER_SELECT = {
  id: true,
  username: true,
  fullName: true,
  profile: { select: { displayName: true, avatarUrl: true } },
} as const;

type EntryUser = Prisma.UserGetPayload<{ select: typeof ENTRY_USER_SELECT }>;

function shapeUser(user: EntryUser | null | undefined) {
  if (!user) return null;
  return {
    id: user.id,
    username: user.username,
    displayName: user.profile?.displayName || user.fullName || user.username,
    avatarUrl: user.profile?.avatarUrl ?? null,
  };
}

function parseTake(value: unknown, fallback = 30): number {
  if (value === undefined || value === null || value === '') return fallback;
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(1, Math.min(Math.floor(n), 50));
}

function parseSkip(value: unknown): number {
  if (value === undefined || value === null || value === '') return 0;
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return 0;
  return Math.max(0, Math.floor(n));
}

@Injectable()
export class WalletService {
  constructor(private readonly prisma: PrismaService) {}

  private async ensureWallet(userId: string) {
    const existing = await this.prisma.wallet.findUnique({ where: { userId } });
    if (existing) return existing;
    return this.prisma.wallet.create({ data: { userId, balance: 0n } });
  }

  async balance(userId: string) {
    const wallet = await this.ensureWallet(userId);
    return { balance: Number(wallet.balance) };
  }

  async transactions(userId: string, query: { type?: unknown; take?: unknown; skip?: unknown }) {
    const wallet = await this.ensureWallet(userId);

    const rawType = typeof query?.type === 'string' ? query.type.trim().toUpperCase() : '';
    const allowed = new Set(['ALL', 'GIFT_SENT', 'GIFT_RECEIVED', 'COIN_PURCHASE']);
    const type = !rawType || rawType === 'ALL' ? 'ALL' : rawType;
    if (!allowed.has(type)) {
      throw new BadRequestException('Transaction type must be ALL, GIFT_SENT, GIFT_RECEIVED, or COIN_PURCHASE');
    }
    const take = parseTake(query?.take);
    const skip = parseSkip(query?.skip);
    const where = { walletId: wallet.id, ...(type !== 'ALL' ? { type: type as any } : {}) };

    const [entries, total] = await Promise.all([
      this.prisma.ledgerEntry.findMany({
        where,
        include: { actor: { select: ENTRY_USER_SELECT } },
        orderBy: { createdAt: 'desc' },
        take,
        skip,
      }),
      this.prisma.ledgerEntry.count({ where }),
    ]);

    const giftIds = entries.map((entry) => entry.providerRef).filter((v): v is string => !!v && (v.startsWith('cm') || v.length > 10));
    const sends = giftIds.length
      ? await this.prisma.giftSend.findMany({
          where: { id: { in: giftIds } },
          include: { sender: { select: ENTRY_USER_SELECT }, recipient: { select: ENTRY_USER_SELECT } },
        })
      : [];
    const sendById = new Map(sends.map((send) => [send.id, send]));

    return {
      balance: Number(wallet.balance),
      type,
      take,
      skip,
      total,
      hasMore: skip + entries.length < total,
      items: entries.map((entry) => {
        const send = entry.providerRef ? sendById.get(entry.providerRef) : null;
        const isSent = entry.type === 'GIFT_SENT';
        const counterparty = send ? shapeUser(isSent ? send.recipient : send.sender) : (isSent ? null : shapeUser(entry.actor));
        return {
          id: entry.id,
          type: entry.type,
          amount: Number(entry.amount),
          balanceAfter: Number(entry.balanceAfter),
          createdAt: entry.createdAt,
          providerRef: entry.providerRef,
          counterparty,
          gift: send
            ? {
                code: send.giftCode,
                name: send.giftName,
                category: send.category,
                emoji: send.emoji,
                priceCoins: send.priceCoins,
                animated: send.animated,
              }
            : null,
        };
      }),
    };
  }

  async creditVerifiedPurchase(body: {
    userId: string;
    amount: number;
    providerRef: string;
    idempotencyKey: string;
  }) {
    if (!Number.isSafeInteger(body.amount) || body.amount <= 0) {
      throw new ConflictException('Invalid coin amount');
    }

    return this.prisma.$transaction(async (tx) => {
      const duplicate = await tx.ledgerEntry.findUnique({
        where: { idempotencyKey: body.idempotencyKey },
      });
      if (duplicate) return { balance: Number(duplicate.balanceAfter), alreadyApplied: true };

      const wallet = await tx.wallet.findUnique({ where: { userId: body.userId } });
      if (!wallet) throw new NotFoundException('Wallet not found');

      const balanceAfter = wallet.balance + BigInt(body.amount);
      await tx.wallet.update({ where: { id: wallet.id }, data: { balance: balanceAfter } });
      await tx.ledgerEntry.create({
        data: {
          walletId: wallet.id,
          actorId: body.userId,
          type: 'COIN_PURCHASE',
          amount: BigInt(body.amount),
          balanceAfter,
          providerRef: body.providerRef,
          idempotencyKey: body.idempotencyKey,
        },
      });
      return { balance: Number(balanceAfter), alreadyApplied: false };
    });
  }
}
