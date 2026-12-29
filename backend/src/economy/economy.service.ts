import { Injectable, BadRequestException, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class EconomyService {
  constructor(private readonly prisma: PrismaService) {}

  async listCoinPackages() {
    return this.prisma.coinPackage.findMany({ where: { active: true }, orderBy: { coins: 'asc' } });
  }

  async getDiamondBalance(userId: string) {
    let w = await this.prisma.diamondWallet.findUnique({ where: { userId } });
    if (!w) w = await this.prisma.diamondWallet.create({ data: { userId, balance: 0n } });
    return { balance: Number(w.balance) };
  }

  async requestWithdrawal(userId: string, body: { amountDiamonds: number; method: string; details?: string }) {
    const amount = Number(body?.amountDiamonds);
    if (!amount || amount < 5000) throw new BadRequestException('Minimum withdrawal is 5000 diamonds');
    const w = await this.prisma.diamondWallet.findUnique({ where: { userId } });
    if (!w || w.balance < BigInt(amount)) throw new BadRequestException('Insufficient diamond balance');
    const usdCents = Math.floor(amount / 5000); // 5000 diamonds = $1
    const req = await this.prisma.withdrawalRequest.create({
      data: { userId, amountDiamonds: amount, amountUsdCents: usdCents * 100, method: body.method, details: body.details },
    });
    return req;
  }

  async listWithdrawals(userId?: string) {
    const where: any = userId ? { userId } : {};
    return this.prisma.withdrawalRequest.findMany({ where, orderBy: { createdAt: 'desc' }, take: 50 });
  }

  async reviewWithdrawal(id: string, status: string, reviewerId: string) {
    const req = await this.prisma.withdrawalRequest.findUnique({ where: { id } });
    if (!req) throw new NotFoundException('Not found');
    if (status === 'APPROVED') {
      await this.prisma.diamondWallet.update({ where: { userId: req.userId }, data: { balance: { decrement: BigInt(req.amountDiamonds) } } });
    }
    return this.prisma.withdrawalRequest.update({ where: { id }, data: { status, reviewedAt: new Date(), reviewerId } });
  }

  async getRates() {
    return this.prisma.earningRate.findMany();
  }

  async upsertRate(key: string, coinsPerUnit: number, diamondsPerUnit: number) {
    return this.prisma.earningRate.upsert({ where: { key }, update: { coinsPerUnit, diamondsPerUnit }, create: { key, coinsPerUnit, diamondsPerUnit } });
  }

  async createCoinPackage(name: string, coins: number, priceCents: number, bonusCoins = 0) {
    return this.prisma.coinPackage.create({ data: { name, coins, priceCents, bonusCoins } });
  }
}
