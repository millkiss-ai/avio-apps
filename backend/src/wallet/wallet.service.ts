import { ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class WalletService {
  constructor(private readonly prisma: PrismaService) {}

  async balance(userId: string) {
    const wallet = await this.prisma.wallet.findUnique({ where: { userId } });
    if (!wallet) throw new NotFoundException('Wallet not found');
    return { balance: wallet.balance.toString() };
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
      if (duplicate) return { balance: duplicate.balanceAfter.toString(), alreadyApplied: true };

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
      return { balance: balanceAfter.toString(), alreadyApplied: false };
    });
  }
}
