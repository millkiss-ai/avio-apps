import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { EconomyService } from '../economy/economy.service';
import { PrismaService } from '../prisma/prisma.service';
import { RealtimeGateway } from '../realtime/realtime.gateway';
import {
  GIFT_BY_CODE,
  GIFT_CATALOG,
  GIFT_CATALOG_CHECKED_AT,
  GIFT_CATALOG_REFERENCES,
  GIFT_CATALOG_SOURCE_NOTE,
  GIFT_CATALOG_VERSION,
  GIFT_CATEGORIES,
  GiftCatalogItem,
} from './gifts.constants';
import {
  matchesGiftSearch,
  normalizeGiftSearch,
  parseSkip,
  parseTake,
  resolveCategory,
  resolveGift,
} from './gifts.utils';

const USER_SELECT = {
  id: true,
  username: true,
  fullName: true,
  profile: { select: { displayName: true, avatarUrl: true } },
} as const;

type GiftUser = Prisma.UserGetPayload<{ select: typeof USER_SELECT }>;

function shapeUser(user: GiftUser | null | undefined) {
  if (!user) return null;
  return {
    id: user.id,
    username: user.username,
    displayName: user.profile?.displayName || user.fullName || user.username,
    avatarUrl: user.profile?.avatarUrl ?? null,
  };
}

function shapeSend(send: any) {
  const catalogGift = GIFT_BY_CODE.get(send.giftCode);
  return {
    id: send.id,
    gift: {
      code: send.giftCode,
      name: send.giftName,
      category: send.category,
      categoryLabel: catalogGift?.categoryLabel ?? send.category,
      emoji: send.emoji,
      icon: catalogGift?.icon ?? null,
      priceCoins: send.priceCoins,
      animated: !!send.animated,
      verified: catalogGift?.verified ?? true,
      verificationNote: catalogGift?.verificationNote ?? null,
    },
    sender: shapeUser(send.sender),
    recipient: shapeUser(send.recipient),
    liveRoomId: send.liveRoomId ?? null,
    createdAt: send.createdAt,
  };
}

@Injectable()
export class GiftsService {
  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly realtime?: RealtimeGateway,
    @Optional() private readonly economy?: EconomyService,
  ) {}

  async catalog(category?: unknown, search?: unknown) {
    const selected = resolveCategory(category);
    const query = normalizeGiftSearch(search);
    const items: GiftCatalogItem[] = GIFT_CATALOG.filter(
      (gift) =>
        (!selected || gift.category === selected) && matchesGiftSearch(gift, query),
    );
    return {
      version: GIFT_CATALOG_VERSION,
      checkedAt: GIFT_CATALOG_CHECKED_AT,
      priceSourceNote: GIFT_CATALOG_SOURCE_NOTE,
      references: GIFT_CATALOG_REFERENCES,
      categories: GIFT_CATEGORIES,
      items,
      category: selected ?? 'all',
      query,
      sort: 'price_asc',
      total: GIFT_CATALOG.length,
      count: items.length,
      verifiedCount: items.filter((gift) => gift.verified).length,
      unverifiedCount: items.filter((gift) => !gift.verified).length,
    };
  }

  private async ensureWallet(userId: string) {
    const existing = await this.prisma.wallet.findUnique({ where: { userId } });
    if (existing) return existing;
    const user = await this.prisma.user.findUnique({ where: { id: userId }, select: { id: true } });
    if (!user) throw new NotFoundException('Wallet not found');
    return this.prisma.wallet.create({ data: { userId, balance: 0n } });
  }

  async balance(userId: string) {
    const wallet = await this.ensureWallet(userId);
    return { balance: Number(wallet.balance) };
  }

  async history(userId: string, query: { type?: unknown; take?: unknown; skip?: unknown }) {
    const type = typeof query?.type === 'string' ? query.type.toLowerCase() : 'all';
    if (!['all', 'sent', 'received'].includes(type)) {
      throw new BadRequestException('History type must be sent, received, or all');
    }
    const take = parseTake(query?.take);
    const skip = parseSkip(query?.skip);
    const where =
      type === 'sent'
        ? { senderId: userId }
        : type === 'received'
          ? { recipientId: userId }
          : { OR: [{ senderId: userId }, { recipientId: userId }] };

    const [items, total, sentCount, receivedCount, balance] = await Promise.all([
      this.prisma.giftSend.findMany({
        where,
        include: { sender: { select: USER_SELECT }, recipient: { select: USER_SELECT } },
        orderBy: { createdAt: 'desc' },
        take,
        skip,
      }),
      this.prisma.giftSend.count({ where }),
      this.prisma.giftSend.count({ where: { senderId: userId } }),
      this.prisma.giftSend.count({ where: { recipientId: userId } }),
      this.balance(userId),
    ]);

    return {
      type,
      take,
      skip,
      total,
      hasMore: skip + items.length < total,
      balance: balance.balance,
      counts: { sent: sentCount, received: receivedCount },
      items: items.map((item) => ({ ...shapeSend(item), direction: item.senderId === userId ? 'sent' : 'received' })),
    };
  }

  async received(userId: string, query: { take?: unknown; skip?: unknown }) {
    const take = parseTake(query?.take);
    const skip = parseSkip(query?.skip);
    const where = { recipientId: userId };
    const [items, total, balance] = await Promise.all([
      this.prisma.giftSend.findMany({
        where,
        include: { sender: { select: USER_SELECT }, recipient: { select: USER_SELECT } },
        orderBy: { createdAt: 'desc' },
        take,
        skip,
      }),
      this.prisma.giftSend.count({ where }),
      this.balance(userId),
    ]);
    return {
      take,
      skip,
      total,
      hasMore: skip + items.length < total,
      balance: balance.balance,
      items: items.map((item) => shapeSend(item)),
    };
  }

  async sendGift(
    senderId: string,
    body: { recipientId?: unknown; giftCode?: unknown; liveRoomId?: unknown },
  ) {
    const recipientId = typeof body?.recipientId === 'string' ? body.recipientId.trim() : '';
    if (!recipientId) throw new BadRequestException('Recipient is required');
    if (recipientId === senderId) throw new BadRequestException('You cannot send a gift to yourself');
    const gift = resolveGift(body?.giftCode);

    let liveRoomId: string | null = null;
    if (body?.liveRoomId !== undefined && body?.liveRoomId !== null && body?.liveRoomId !== '') {
      if (typeof body.liveRoomId !== 'string') throw new BadRequestException('Invalid live room');
      liveRoomId = body.liveRoomId.trim();
      if (!liveRoomId) throw new BadRequestException('Invalid live room');
    }

    const economy = this.economy;
    const recipient = await this.prisma.user.findUnique({
      where: { id: recipientId },
      select: {
        id: true,
        status: true,
        username: true,
        fullName: true,
        profile: { select: { displayName: true, avatarUrl: true } },
        ...(economy ? { gender: true } : {}),
      },
    });
    if (!recipient || recipient.status !== 'ACTIVE') {
      throw new NotFoundException('Recipient not found');
    }

    // Man -> Woman gifts pay diamonds (at the admin-configured earn share).
    // Every other pair keeps the original coin-credit behaviour.
    let earningSettings: Awaited<ReturnType<EconomyService['giftEarningContext']>> = null;
    if (economy) {
      const senderRow = await this.prisma.user.findUnique({
        where: { id: senderId },
        select: { gender: true },
      });
      earningSettings = await economy.giftEarningContext((senderRow as any)?.gender, (recipient as any).gender);
    }

    if (liveRoomId) {
      const room = await this.prisma.liveRoom.findUnique({
        where: { id: liveRoomId },
        select: { id: true, status: true, hostId: true },
      });
      if (!room) throw new NotFoundException('Live room not found');
      if (room.status !== 'LIVE') throw new BadRequestException('This live room has ended');
      if (room.hostId !== recipient.id) {
        throw new BadRequestException('Live gifts must be sent to the room host');
      }
    }

    const result = await this.prisma.$transaction(async (tx) => {
      let senderWallet = await tx.wallet.findUnique({ where: { userId: senderId } });
      if (!senderWallet) {
        senderWallet = await tx.wallet.create({ data: { userId: senderId, balance: 0n } });
      }
      let recipientWallet: any = null;
      if (!earningSettings) {
        recipientWallet = await tx.wallet.findUnique({ where: { userId: recipient.id } });
        if (!recipientWallet) {
          recipientWallet = await tx.wallet.create({ data: { userId: recipient.id, balance: 0n } });
        }
      }

      const price = BigInt(gift.priceCoins);
      if (senderWallet.balance < price) {
        throw new ConflictException('Insufficient coins for this gift');
      }

      const senderBalanceAfter = senderWallet.balance - price;
      const recipientBalanceAfter = recipientWallet ? recipientWallet.balance + price : null;

      await tx.wallet.update({ where: { id: senderWallet.id }, data: { balance: senderBalanceAfter } });
      if (recipientWallet && recipientBalanceAfter !== null) {
        await tx.wallet.update({ where: { id: recipientWallet.id }, data: { balance: recipientBalanceAfter } });
      }

      const send = await tx.giftSend.create({
        data: {
          senderId,
          recipientId: recipient.id,
          giftCode: gift.code,
          giftName: gift.name,
          category: gift.category,
          emoji: gift.emoji,
          priceCoins: gift.priceCoins,
          animated: gift.animated,
          liveRoomId,
        },
        include: { sender: { select: USER_SELECT }, recipient: { select: USER_SELECT } },
      });

      await tx.ledgerEntry.create({
        data: {
          walletId: senderWallet.id,
          actorId: senderId,
          type: 'GIFT_SENT',
          amount: -price,
          balanceAfter: senderBalanceAfter,
          providerRef: send.id,
          idempotencyKey: `gift:${send.id}:sent`,
        },
      });

      let diamondsCredited = 0;
      let recipientDiamondBalance: number | null = null;
      if (earningSettings) {
        const earned = await economy!.creditGiftEarningInTx(tx as any, {
          giftSendId: send.id,
          senderId,
          recipientId: recipient.id,
          priceCoins: gift.priceCoins,
          earnBps: earningSettings.diamondEarnBps,
          giftName: gift.name,
        });
        diamondsCredited = earned.diamondsCredited;
        recipientDiamondBalance = earned.recipientDiamondBalance;
      } else if (recipientWallet && recipientBalanceAfter !== null) {
        await tx.ledgerEntry.create({
          data: {
            walletId: recipientWallet.id,
            actorId: senderId,
            type: 'GIFT_RECEIVED',
            amount: price,
            balanceAfter: recipientBalanceAfter,
            providerRef: send.id,
            idempotencyKey: `gift:${send.id}:received`,
          },
        });
      }

      return {
        send,
        senderBalanceAfter,
        recipientBalanceAfter,
        diamondsCredited,
        recipientDiamondBalance,
      };
    });

    const senderProfile = await this.prisma.user.findUnique({ where: { id: senderId }, select: USER_SELECT });
    const shaped = shapeSend({ ...result.send, sender: senderProfile, recipient });
    if (economy) {
      economy.notifyCoinBalance(senderId, Number(result.senderBalanceAfter));
      if (result.recipientDiamondBalance !== null) {
        economy.notifyDiamondBalance(recipient.id, result.recipientDiamondBalance);
      }
    }
    if (liveRoomId) {
      this.realtime?.emitToLiveRoom(liveRoomId, 'live:gift', {
        roomId: liveRoomId,
        sendId: shaped.id,
        gift: shaped.gift,
        sender: shaped.sender,
        recipient: shaped.recipient,
        createdAt: shaped.createdAt,
      });
    }
    return {
      ok: true,
      message: `${gift.name} sent to ${shaped.recipient?.displayName || recipient.username}.`,
      balance: Number(result.senderBalanceAfter),
      gift,
      send: shaped,
      diamondsCredited: result.diamondsCredited,
    };
  }
}
