import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  Injectable,
  NotFoundException,
  OnModuleInit,
  Optional,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { randomBytes, randomUUID } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import { RealtimeGateway } from '../realtime/realtime.gateway';
import {
  COIN_PACKAGES,
  COIN_STORE_NOTE,
  CoinPackage,
  publicCoinPackage,
  formatUsdPrice,
} from '../wallet/wallet.constants';
import {
  DEFAULT_COIN_PACKAGE_SEEDS,
  DEFAULT_ECONOMY_SETTINGS,
  ECONOMY_RESEARCH_NOTE,
  ECONOMY_SETTINGS_ID,
  EconomySettingsValues,
  KYC_ID_TYPES,
  PAYOUT_METHODS,
  WITHDRAWAL_STATUSES,
  calculateWithdrawalMath,
  diamondsForCoins,
  formatUsdCents,
  insufficientCoins,
  isEligiblePaidPair,
  isUniqueConstraintError,
  normalizeGender,
  parsePayoutMethods,
} from './economy.constants';

type Tx = Prisma.TransactionClient | PrismaService | any;

export type CoinDebitResult =
  | { ok: true; balanceAfter: number; walletId: string }
  | { ok: false; balance: number };

export type CallBillingSummary = {
  billable: boolean;
  minutesBilled: number;
  coinsCharged: number;
  diamondsCredited: number;
  insufficient: boolean;
  ratePerMinute: number | null;
  earnBps: number | null;
};

const DIAMOND_USER_SELECT = {
  id: true,
  username: true,
  fullName: true,
  profile: { select: { displayName: true, avatarUrl: true } },
} as const;

function parsePaging(query: { take?: unknown; skip?: unknown }, fallbackTake = 30) {
  const rawTake = Number(query?.take);
  const rawSkip = Number(query?.skip);
  const take = Number.isFinite(rawTake) ? Math.max(1, Math.min(Math.floor(rawTake), 100)) : fallbackTake;
  const skip = Number.isFinite(rawSkip) ? Math.max(0, Math.floor(rawSkip)) : 0;
  return { take, skip };
}

function shapeDiamondTransactionEntry(entry: any, counterparty?: any) {
  const amount = Number(entry.amount);
  return {
    id: entry.id,
    source: 'diamond_ledger',
    type: entry.type,
    direction: amount >= 0 ? 'credit' : 'debit',
    amount,
    balanceAfter: Number(entry.balanceAfter),
    pendingAfter: Number(entry.pendingAfter ?? 0),
    sourceType: entry.sourceType ?? null,
    sourceId: entry.sourceId ?? null,
    description: entry.description ?? null,
    reference: entry.sourceId ?? entry.id,
    createdAt: entry.createdAt,
    counterparty: counterparty
      ? {
          id: counterparty.id,
          username: counterparty.username,
          displayName: counterparty.profile?.displayName || counterparty.fullName || counterparty.username,
          avatarUrl: counterparty.profile?.avatarUrl ?? null,
        }
      : null,
  };
}

@Injectable()
export class EconomyService implements OnModuleInit {
  private settingsCache: EconomySettingsValues | null = null;

  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly realtime?: RealtimeGateway,
  ) {}

  async onModuleInit() {
    await this.getSettings().catch(() => undefined);
  }

  /** Synchronous snapshot for legacy sync endpoints (defaults until first load). */
  cachedSettings(): EconomySettingsValues {
    return this.settingsCache ? { ...this.settingsCache, payoutMethods: [...this.settingsCache.payoutMethods] } : { ...DEFAULT_ECONOMY_SETTINGS, payoutMethods: [...DEFAULT_ECONOMY_SETTINGS.payoutMethods] };
  }

  // ---------------------------------------------------------------------------
  // Settings
  // ---------------------------------------------------------------------------

  private rowToSettings(row: any): EconomySettingsValues {
    const settings: EconomySettingsValues = {
      billingEnabled: row?.billingEnabled ?? DEFAULT_ECONOMY_SETTINGS.billingEnabled,
      chatBillingEnabled: row?.chatBillingEnabled ?? DEFAULT_ECONOMY_SETTINGS.chatBillingEnabled,
      callBillingEnabled: row?.callBillingEnabled ?? DEFAULT_ECONOMY_SETTINGS.callBillingEnabled,
      giftEarningEnabled: row?.giftEarningEnabled ?? DEFAULT_ECONOMY_SETTINGS.giftEarningEnabled,
      chatRateCoins: row?.chatRateCoins ?? DEFAULT_ECONOMY_SETTINGS.chatRateCoins,
      voiceRateCoinsPerMinute: row?.voiceRateCoinsPerMinute ?? DEFAULT_ECONOMY_SETTINGS.voiceRateCoinsPerMinute,
      videoRateCoinsPerMinute: row?.videoRateCoinsPerMinute ?? DEFAULT_ECONOMY_SETTINGS.videoRateCoinsPerMinute,
      diamondEarnBps: row?.diamondEarnBps ?? DEFAULT_ECONOMY_SETTINGS.diamondEarnBps,
      withdrawalsEnabled: row?.withdrawalsEnabled ?? DEFAULT_ECONOMY_SETTINGS.withdrawalsEnabled,
      requireKyc: row?.requireKyc ?? DEFAULT_ECONOMY_SETTINGS.requireKyc,
      diamondsPerUsd: row?.diamondsPerUsd ?? DEFAULT_ECONOMY_SETTINGS.diamondsPerUsd,
      minWithdrawalDiamonds: row?.minWithdrawalDiamonds ?? DEFAULT_ECONOMY_SETTINGS.minWithdrawalDiamonds,
      withdrawalFeeBps: row?.withdrawalFeeBps ?? DEFAULT_ECONOMY_SETTINGS.withdrawalFeeBps,
      payoutMethods: Array.isArray(row?.payoutMethods) && row.payoutMethods.length
        ? row.payoutMethods.filter((id: unknown) => typeof id === 'string')
        : [...DEFAULT_ECONOMY_SETTINGS.payoutMethods],
      payoutNote: typeof row?.payoutNote === 'string' ? row.payoutNote : DEFAULT_ECONOMY_SETTINGS.payoutNote,
    };
    this.settingsCache = settings;
    return settings;
  }

  /** Loads the singleton settings row, creating it with defaults on first use. */
  async getSettings(): Promise<EconomySettingsValues> {
    const delegate = (this.prisma as any).economySettings;
    if (!delegate?.findUnique) return { ...DEFAULT_ECONOMY_SETTINGS };
    let row = await delegate.findUnique({ where: { id: ECONOMY_SETTINGS_ID } }).catch(() => null);
    if (!row) {
      row = await delegate
        .upsert({
          where: { id: ECONOMY_SETTINGS_ID },
          update: {},
          create: { id: ECONOMY_SETTINGS_ID, ...DEFAULT_ECONOMY_SETTINGS },
        })
        .catch(() => null);
    }
    return this.rowToSettings(row ?? DEFAULT_ECONOMY_SETTINGS);
  }

  async adminGetSettings() {
    const settings = await this.getSettings();
    let row: any = null;
    try {
      row = await (this.prisma as any).economySettings?.findUnique({ where: { id: ECONOMY_SETTINGS_ID } });
    } catch {
      row = null;
    }
    return {
      settings,
      updatedAt: row?.updatedAt ?? null,
      updatedById: row?.updatedById ?? null,
      payoutMethodOptions: PAYOUT_METHODS,
      researchNote: ECONOMY_RESEARCH_NOTE,
    };
  }

  private requireInt(value: unknown, field: string, min: number, max: number): number {
    const n = typeof value === 'number' ? value : Number(value);
    if (!Number.isInteger(n) || n < min || n > max) {
      throw new BadRequestException(`${field} must be a whole number between ${min} and ${max}`);
    }
    return n;
  }

  private requireBool(value: unknown, field: string): boolean {
    if (typeof value !== 'boolean') throw new BadRequestException(`${field} must be true or false`);
    return value;
  }

  /** Admin: validates and persists every economy setting. */
  async updateSettings(input: any, adminId: string) {
    const body = input ?? {};
    const patch: Partial<EconomySettingsValues> = {};
    const boolFields: Array<[keyof EconomySettingsValues, string]> = [
      ['billingEnabled', 'billingEnabled'],
      ['chatBillingEnabled', 'chatBillingEnabled'],
      ['callBillingEnabled', 'callBillingEnabled'],
      ['giftEarningEnabled', 'giftEarningEnabled'],
      ['withdrawalsEnabled', 'withdrawalsEnabled'],
      ['requireKyc', 'requireKyc'],
    ];
    for (const [key, label] of boolFields) {
      if (body[key] !== undefined) (patch as any)[key] = this.requireBool(body[key], label);
    }
    const intFields: Array<[keyof EconomySettingsValues, string, number, number]> = [
      ['chatRateCoins', 'chatRateCoins', 1, 1_000_000],
      ['voiceRateCoinsPerMinute', 'voiceRateCoinsPerMinute', 1, 10_000_000],
      ['videoRateCoinsPerMinute', 'videoRateCoinsPerMinute', 1, 10_000_000],
      ['diamondEarnBps', 'diamondEarnBps', 0, 10000],
      ['diamondsPerUsd', 'diamondsPerUsd', 1, 1_000_000_000],
      ['minWithdrawalDiamonds', 'minWithdrawalDiamonds', 1, 1_000_000_000],
      ['withdrawalFeeBps', 'withdrawalFeeBps', 0, 10000],
    ];
    for (const [key, label, min, max] of intFields) {
      if (body[key] !== undefined) (patch as any)[key] = this.requireInt(body[key], label, min, max);
    }
    if (body.payoutMethods !== undefined) {
      const methods = parsePayoutMethods(body.payoutMethods);
      if (!methods || methods.length === 0) {
        throw new BadRequestException(
          `payoutMethods must be a non-empty list of: ${PAYOUT_METHODS.map((m) => m.id).join(', ')}`,
        );
      }
      patch.payoutMethods = methods;
    }
    if (body.payoutNote !== undefined) {
      if (typeof body.payoutNote !== 'string') throw new BadRequestException('payoutNote must be text');
      const note = body.payoutNote.trim();
      if (note.length > 500) throw new BadRequestException('payoutNote cannot be longer than 500 characters');
      patch.payoutNote = note;
    }
    if (Object.keys(patch).length === 0) {
      throw new BadRequestException('No economy settings were provided');
    }

    await this.getSettings(); // makes sure the row exists
    const delegate = (this.prisma as any).economySettings;
    if (!delegate?.update) throw new BadRequestException('Economy settings storage is unavailable');
    const updated = await delegate.update({
      where: { id: ECONOMY_SETTINGS_ID },
      data: { ...patch, updatedById: adminId },
    });
    await this.audit(adminId, 'ECONOMY_SETTINGS_UPDATED', 'EconomySettings', ECONOMY_SETTINGS_ID, patch);
    return { settings: this.rowToSettings(updated), updatedAt: updated.updatedAt ?? null };
  }

  /** Public rates + what the signed-in viewer is allowed to do. */
  async publicRates(userId?: string) {
    const settings = await this.getSettings();
    let viewer: any = null;
    if (userId) {
      const user = await this.prisma.user.findUnique({
        where: { id: userId },
        select: { id: true, gender: true, role: true, status: true },
      });
      const isWoman = normalizeGender(user?.gender) === 'woman';
      viewer = {
        isWoman,
        isAdmin: (user as any)?.role === 'ADMIN',
        canEarnDiamonds: isWoman,
        canWithdrawDiamonds: isWoman && settings.withdrawalsEnabled,
      };
    }
    return {
      billingEnabled: settings.billingEnabled,
      chatBillingEnabled: settings.billingEnabled && settings.chatBillingEnabled,
      callBillingEnabled: settings.billingEnabled && settings.callBillingEnabled,
      giftEarningEnabled: settings.billingEnabled && settings.giftEarningEnabled,
      chatRateCoins: settings.chatRateCoins,
      voiceRateCoinsPerMinute: settings.voiceRateCoinsPerMinute,
      videoRateCoinsPerMinute: settings.videoRateCoinsPerMinute,
      diamondEarnBps: settings.diamondEarnBps,
      diamondEarnPercent: settings.diamondEarnBps / 100,
      withdrawalsEnabled: settings.withdrawalsEnabled,
      requireKyc: settings.requireKyc,
      diamondsPerUsd: settings.diamondsPerUsd,
      minWithdrawalDiamonds: settings.minWithdrawalDiamonds,
      minWithdrawalUsdCents: calculateWithdrawalMath({
        diamonds: settings.minWithdrawalDiamonds,
        diamondsPerUsd: settings.diamondsPerUsd,
        feeBps: 0,
      }).grossUsdCents,
      withdrawalFeeBps: settings.withdrawalFeeBps,
      payoutMethods: PAYOUT_METHODS.filter((method) => settings.payoutMethods.includes(method.id)),
      payoutNote: settings.payoutNote,
      researchNote: ECONOMY_RESEARCH_NOTE,
      viewer,
    };
  }

  private async audit(
    adminId: string,
    action: string,
    targetType: string,
    targetId: string | null,
    details?: unknown,
  ) {
    try {
      const delegate = (this.prisma as any).economyAuditLog;
      if (!delegate?.create) return;
      await delegate.create({
        data: {
          adminId,
          action,
          targetType,
          targetId,
          details: (details ?? undefined) as any,
        },
      });
    } catch {
      // Audit failures must never hide a completed admin action.
    }
  }

  // ---------------------------------------------------------------------------
  // Coin packages (admin-configurable, DB-backed)
  // ---------------------------------------------------------------------------

  private packageRowToPublic(row: any) {
    return {
      id: row.id,
      name: row.name,
      coins: row.coins,
      bonusCoins: row.bonusCoins ?? 0,
      totalCoins: row.coins + (row.bonusCoins ?? 0),
      priceCents: row.priceCents,
      priceLabel: formatUsdPrice(row.priceCents),
      currency: row.currency ?? 'USD',
      productId: row.productId,
      description: row.description ?? '',
      popular: !!row.popular,
      active: row.active !== false,
      sortOrder: row.sortOrder ?? 0,
    };
  }

  /** Seeds the default packages once when the table is empty. */
  async ensureCoinPackagesSeeded() {
    const delegate = (this.prisma as any).coinPackageConfig;
    if (!delegate?.count) return false;
    const count = await delegate.count();
    if (count > 0) return true;
    for (const seed of DEFAULT_COIN_PACKAGE_SEEDS) {
      await delegate.upsert({ where: { id: seed.id }, update: {}, create: seed }).catch(() => undefined);
    }
    return true;
  }

  private fallbackLegacyPackages(): CoinPackage[] {
    return COIN_PACKAGES.map((pkg) => ({ ...pkg }));
  }

  /** Active store packages for the wallet/store endpoints and purchases. */
  async listStorePackages(): Promise<CoinPackage[]> {
    const delegate = (this.prisma as any).coinPackageConfig;
    if (!delegate?.findMany) return this.fallbackLegacyPackages();
    let rows = await delegate.findMany({
      where: { active: true },
      orderBy: [{ sortOrder: 'asc' }, { priceCents: 'asc' }],
    });
    if (!rows.length) {
      await this.ensureCoinPackagesSeeded();
      rows = await delegate.findMany({
        where: { active: true },
        orderBy: [{ sortOrder: 'asc' }, { priceCents: 'asc' }],
      });
    }
    return rows.map((row: any) => {
      const shaped = this.packageRowToPublic(row);
      return {
        id: shaped.id,
        name: shaped.name,
        coins: shaped.coins,
        bonusCoins: shaped.bonusCoins,
        totalCoins: shaped.totalCoins,
        priceCents: shaped.priceCents,
        currency: shaped.currency,
        productId: shaped.productId,
        description: shaped.description,
        popular: shaped.popular,
      } as CoinPackage;
    });
  }

  async publicPackages() {
    const packages = await this.listStorePackages();
    return {
      packages: packages.map(publicCoinPackage),
      currency: 'USD',
      note: COIN_STORE_NOTE,
      source: (this.prisma as any).coinPackageConfig ? 'admin' : 'defaults',
    };
  }

  async adminListPackages() {
    const delegate = (this.prisma as any).coinPackageConfig;
    if (!delegate?.findMany) {
      return this.fallbackLegacyPackages().map((pkg) => ({ ...this.packageRowToPublic(pkg), active: true, sortOrder: 0 }));
    }
    await this.ensureCoinPackagesSeeded();
    const rows = await delegate.findMany({ orderBy: [{ sortOrder: 'asc' }, { priceCents: 'asc' }] });
    return rows.map((row: any) => this.packageRowToPublic(row));
  }

  private validatePackageInput(input: any, existing?: any) {
    const body = input ?? {};
    const idRaw = existing?.id ?? body.id;
    if (typeof idRaw !== 'string' || !/^[a-z0-9_]{2,40}$/.test(idRaw.trim().toLowerCase())) {
      throw new BadRequestException('Package id must be 2-40 lowercase letters, numbers or underscores');
    }
    const name = typeof body.name === 'string' ? body.name.trim() : existing?.name;
    if (!name || name.length > 60) throw new BadRequestException('Package name is required (max 60 characters)');
    const coins = this.requireInt(body.coins !== undefined ? body.coins : existing?.coins, 'coins', 1, 1_000_000_000);
    const bonusRaw = body.bonusCoins !== undefined ? body.bonusCoins : existing?.bonusCoins ?? 0;
    const bonusCoins = this.requireInt(bonusRaw, 'bonusCoins', 0, 1_000_000_000);
    const priceCents = this.requireInt(body.priceCents !== undefined ? body.priceCents : existing?.priceCents, 'priceCents', 1, 10_000_000);
    if (priceCents % 1 !== 0) throw new BadRequestException('priceCents must be a whole number of cents');
    const productIdRaw = body.productId !== undefined ? body.productId : existing?.productId ?? `pulse_coins_${idRaw.trim().toLowerCase()}`;
    if (typeof productIdRaw !== 'string' || !/^[A-Za-z0-9_.-]{3,80}$/.test(productIdRaw.trim())) {
      throw new BadRequestException('productId must be 3-80 letters, numbers, dots, dashes or underscores');
    }
    const description = typeof body.description === 'string' ? body.description.trim() : existing?.description ?? '';
    if (description.length > 240) throw new BadRequestException('description cannot be longer than 240 characters');
    const popular = body.popular !== undefined ? this.requireBool(body.popular, 'popular') : !!existing?.popular;
    const active = body.active !== undefined ? this.requireBool(body.active, 'active') : existing ? existing.active !== false : true;
    const sortOrder = body.sortOrder !== undefined ? this.requireInt(body.sortOrder, 'sortOrder', 0, 100000) : existing?.sortOrder ?? 0;
    return {
      id: idRaw.trim().toLowerCase(),
      name,
      coins,
      bonusCoins,
      priceCents,
      currency: 'USD',
      productId: productIdRaw.trim(),
      description,
      popular,
      active,
      sortOrder,
    };
  }

  async adminCreatePackage(input: any, adminId: string) {
    const delegate = (this.prisma as any).coinPackageConfig;
    if (!delegate?.create) throw new BadRequestException('Coin package storage is unavailable');
    await this.ensureCoinPackagesSeeded();
    const data = this.validatePackageInput(input);
    const existing = await delegate.findUnique({ where: { id: data.id } });
    if (existing) throw new ConflictException('A coin package with that id already exists');
    const productClash = await delegate.findUnique({ where: { productId: data.productId } });
    if (productClash) throw new ConflictException('Another coin package already uses that product id');
    const created = await delegate.create({ data });
    await this.audit(adminId, 'COIN_PACKAGE_CREATED', 'CoinPackageConfig', created.id, data);
    return { package: this.packageRowToPublic(created) };
  }

  async adminUpdatePackage(id: string, input: any, adminId: string) {
    const delegate = (this.prisma as any).coinPackageConfig;
    if (!delegate?.findUnique) throw new BadRequestException('Coin package storage is unavailable');
    const existing = await delegate.findUnique({ where: { id: String(id).trim().toLowerCase() } });
    if (!existing) throw new NotFoundException('Coin package not found');
    const data = this.validatePackageInput(input, existing);
    if (data.productId !== existing.productId) {
      const clash = await delegate.findUnique({ where: { productId: data.productId } });
      if (clash && clash.id !== existing.id) throw new ConflictException('Another coin package already uses that product id');
    }
    const { id: _id, ...update } = data;
    const updated = await delegate.update({ where: { id: existing.id }, data: update });
    await this.audit(adminId, 'COIN_PACKAGE_UPDATED', 'CoinPackageConfig', existing.id, update);
    return { package: this.packageRowToPublic(updated) };
  }

  /** Packages are deactivated (never deleted) so old purchases keep their history. */
  async adminDeactivatePackage(id: string, adminId: string) {
    const delegate = (this.prisma as any).coinPackageConfig;
    const existing = await delegate?.findUnique?.({ where: { id: String(id).trim().toLowerCase() } });
    if (!existing) throw new NotFoundException('Coin package not found');
    const activeCount = await delegate.count({ where: { active: true } });
    if (existing.active && activeCount <= 1) {
      throw new BadRequestException('At least one active coin package is required');
    }
    const updated = await delegate.update({ where: { id: existing.id }, data: { active: false } });
    await this.audit(adminId, 'COIN_PACKAGE_DEACTIVATED', 'CoinPackageConfig', existing.id, null);
    return { package: this.packageRowToPublic(updated) };
  }

  // ---------------------------------------------------------------------------
  // Coin debit (shared by chat, calls and gifts)
  // ---------------------------------------------------------------------------

  private async debitCoinsInTx(
    tx: Tx,
    params: {
      userId: string;
      coins: number;
      type: 'CHAT_CHARGE' | 'CALL_CHARGE';
      idempotencyKey: string;
      providerRef: string;
      actorId?: string;
    },
  ): Promise<CoinDebitResult> {
    const coins = Math.floor(params.coins);
    if (coins <= 0) return { ok: false, balance: 0 };
    const price = BigInt(coins);
    const wallet = await tx.wallet.findUnique({ where: { userId: params.userId } });
    if (!wallet || wallet.balance < price) {
      return { ok: false, balance: Number(wallet?.balance ?? 0) };
    }
    // Conditional decrement: two concurrent charges can never overdraw.
    const updated = await tx.wallet.updateMany({
      where: { id: wallet.id, balance: { gte: price } },
      data: { balance: { decrement: price } },
    });
    if (!updated || updated.count !== 1) {
      const fresh = await tx.wallet.findUnique({ where: { id: wallet.id } });
      return { ok: false, balance: Number(fresh?.balance ?? 0) };
    }
    const fresh = await tx.wallet.findUnique({ where: { id: wallet.id } });
    const balanceAfter = fresh?.balance ?? wallet.balance - price;
    await tx.ledgerEntry.create({
      data: {
        walletId: wallet.id,
        actorId: params.actorId ?? params.userId,
        type: params.type as any,
        amount: -price,
        balanceAfter,
        providerRef: params.providerRef,
        idempotencyKey: params.idempotencyKey,
      },
    });
    return { ok: true, balanceAfter: Number(balanceAfter), walletId: wallet.id };
  }

  // ---------------------------------------------------------------------------
  // Diamond wallet
  // ---------------------------------------------------------------------------

  async ensureDiamondWallet(userId: string, client: Tx = this.prisma) {
    const delegate = (client as any).diamondWallet;
    if (!delegate?.findUnique) throw new BadRequestException('Diamond wallet storage is unavailable');
    const existing = await delegate.findUnique({ where: { userId } });
    if (existing) return existing;
    const user = await client.user.findUnique({ where: { id: userId }, select: { id: true } });
    if (!user) throw new NotFoundException('User not found');
    try {
      return await delegate.create({ data: { userId, balance: 0n, pending: 0n, lifetimeEarned: 0n, lifetimeWithdrawn: 0n } });
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const raced = await delegate.findUnique({ where: { userId } });
        if (raced) return raced;
      }
      throw error;
    }
  }

  private async creditDiamondsInTx(
    tx: Tx,
    params: {
      userId: string;
      diamonds: number;
      type: 'EARNING' | 'GIFT_EARNING';
      sourceType: string;
      sourceId: string;
      counterpartyId?: string | null;
      description: string;
      idempotencyKey: string;
    },
  ) {
    const wallet = await this.ensureDiamondWallet(params.userId, tx);
    const amount = BigInt(Math.floor(params.diamonds));
    const balanceAfter = wallet.balance + amount;
    const pendingAfter = wallet.pending ?? 0n;
    await tx.diamondWallet.update({
      where: { id: wallet.id },
      data: {
        balance: balanceAfter,
        lifetimeEarned: (wallet.lifetimeEarned ?? 0n) + amount,
      },
    });
    const entry = await tx.diamondLedgerEntry.create({
      data: {
        diamondWalletId: wallet.id,
        userId: params.userId,
        type: params.type,
        amount,
        balanceAfter,
        pendingAfter,
        sourceType: params.sourceType,
        sourceId: params.sourceId,
        counterpartyId: params.counterpartyId ?? null,
        description: params.description,
        idempotencyKey: params.idempotencyKey,
      },
    });
    return { entry, balanceAfter: Number(balanceAfter), walletId: wallet.id };
  }

  async getDiamondWallet(userId: string) {
    const wallet = await this.ensureDiamondWallet(userId);
    return {
      balance: Number(wallet.balance),
      pending: Number(wallet.pending ?? 0n),
      available: Number(wallet.balance),
      lifetimeEarned: Number(wallet.lifetimeEarned ?? 0n),
      lifetimeWithdrawn: Number(wallet.lifetimeWithdrawn ?? 0n),
      updatedAt: wallet.updatedAt ?? null,
    };
  }

  async diamondTransactions(userId: string, query: { type?: unknown; take?: unknown; skip?: unknown } = {}) {
    const { take, skip } = parsePaging(query ?? {});
    const rawType = typeof query?.type === 'string' ? query.type.trim().toUpperCase() : 'ALL';
    const allowed = ['ALL', 'EARNING', 'GIFT_EARNING', 'WITHDRAWAL', 'WITHDRAWAL_REFUND', 'ADJUSTMENT'];
    if (!allowed.includes(rawType)) {
      throw new BadRequestException(`Diamond transaction type must be one of ${allowed.join(', ')}`);
    }
    const wallet = await this.ensureDiamondWallet(userId);
    const where: any = { userId };
    if (rawType !== 'ALL') where.type = rawType;
    const [rows, total] = await Promise.all([
      this.prisma.diamondLedgerEntry.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take,
        skip,
      }),
      this.prisma.diamondLedgerEntry.count({ where }),
    ]);
    const counterpartyIds = [...new Set(rows.map((row: any) => row.counterpartyId).filter(Boolean))] as string[];
    const counterparties = counterpartyIds.length
      ? await this.prisma.user.findMany({ where: { id: { in: counterpartyIds } }, select: DIAMOND_USER_SELECT })
      : [];
    const byId = new Map<string, any>(counterparties.map((user: any) => [user.id, user]));
    return {
      wallet: {
        balance: Number(wallet.balance),
        pending: Number(wallet.pending ?? 0n),
        lifetimeEarned: Number(wallet.lifetimeEarned ?? 0n),
        lifetimeWithdrawn: Number(wallet.lifetimeWithdrawn ?? 0n),
      },
      type: rawType,
      take,
      skip,
      total,
      hasMore: skip + rows.length < total,
      filters: allowed,
      items: rows.map((row: any) => shapeDiamondTransactionEntry(row, row.counterpartyId ? byId.get(row.counterpartyId) : null)),
    };
  }

  /** Diamond balance + conversion + eligibility + recent history for the Earnings screen. */
  async diamondDashboard(userId: string) {
    const settings = await this.getSettings();
    const user = await this.prisma.user.findUnique({ where: { id: userId }, select: { id: true, gender: true } });
    const wallet = await this.getDiamondWallet(userId);
    const isWoman = normalizeGender(user?.gender) === 'woman';
    const minUsd = calculateWithdrawalMath({
      diamonds: settings.minWithdrawalDiamonds,
      diamondsPerUsd: settings.diamondsPerUsd,
      feeBps: 0,
    }).grossUsdCents;
    const [recent, withdrawals, kycRow] = await Promise.all([
      this.prisma.diamondLedgerEntry.findMany({
        where: { userId },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: 8,
      }),
      (this.prisma as any).withdrawalRequest?.findMany?.({
        where: { userId },
        orderBy: [{ createdAt: 'desc' }],
        take: 5,
      }) ?? [],
      (this.prisma as any).kycProfile?.findUnique?.({ where: { userId } }) ?? null,
    ]);
    const counterpartyIds = [...new Set(recent.map((row: any) => row.counterpartyId).filter(Boolean))] as string[];
    const counterparties = counterpartyIds.length
      ? await this.prisma.user.findMany({ where: { id: { in: counterpartyIds } }, select: DIAMOND_USER_SELECT })
      : [];
    const byId = new Map<string, any>(counterparties.map((c: any) => [c.id, c]));
    const kyc = kycRow
      ? {
          legalName: kycRow.legalName,
          idType: kycRow.idType,
          status: kycRow.status,
          note: kycRow.note ?? null,
          submittedAt: kycRow.submittedAt,
          reviewedAt: kycRow.reviewedAt ?? null,
        }
      : null;
    return {
      wallet,
      conversion: {
        diamondsPerUsd: settings.diamondsPerUsd,
        minWithdrawalDiamonds: settings.minWithdrawalDiamonds,
        minWithdrawalUsdCents: minUsd,
        minWithdrawalUsdLabel: formatUsdCents(minUsd),
        withdrawalFeeBps: settings.withdrawalFeeBps,
        balanceUsdCents: calculateWithdrawalMath({
          diamonds: wallet.balance,
          diamondsPerUsd: settings.diamondsPerUsd,
          feeBps: settings.withdrawalFeeBps,
        }).payoutUsdCents,
        summary: `${settings.diamondsPerUsd.toLocaleString('en-US')} diamonds = $1.00 Â· minimum withdrawal ${settings.minWithdrawalDiamonds.toLocaleString('en-US')} diamonds`,
      },
      eligibility: {
        isWoman,
        canEarn: isWoman,
        canWithdraw: isWoman && settings.withdrawalsEnabled,
      },
      rules: {
        withdrawalsEnabled: settings.withdrawalsEnabled,
        requireKyc: settings.requireKyc,
        payoutMethods: PAYOUT_METHODS.filter((method) => settings.payoutMethods.includes(method.id)),
        payoutNote: settings.payoutNote,
        chatRateCoins: settings.chatRateCoins,
        voiceRateCoinsPerMinute: settings.voiceRateCoinsPerMinute,
        videoRateCoinsPerMinute: settings.videoRateCoinsPerMinute,
        diamondEarnBps: settings.diamondEarnBps,
        diamondEarnPercent: settings.diamondEarnBps / 100,
        billingEnabled: settings.billingEnabled,
      },
      kyc,
      withdrawals: (withdrawals as any[]).map((row) => this.shapeWithdrawal(row, { mask: true })),
      recentTransactions: recent.map((row: any) =>
        shapeDiamondTransactionEntry(row, row.counterpartyId ? byId.get(row.counterpartyId) : null),
      ),
    };
  }

  async shapeWithdrawalRow(row: any, options: { mask?: boolean } = {}) {
    return this.shapeWithdrawal(row, options);
  }

  private shapeWithdrawal(row: any, options: { mask?: boolean } = {}) {
    return {
      id: row.id,
      reference: row.reference,
      status: row.status,
      diamonds: row.diamonds,
      feeDiamonds: row.feeDiamonds ?? 0,
      netDiamonds: row.netDiamonds,
      diamondsPerUsd: row.diamondsPerUsd,
      feeBps: row.feeBps ?? 0,
      payoutUsdCents: row.payoutUsdCents,
      payoutUsdLabel: formatUsdCents(row.payoutUsdCents),
      currency: row.currency ?? 'USD',
      method: row.method,
      methodLabel: PAYOUT_METHODS.find((m) => m.id === row.method)?.label ?? row.method,
      accountName: row.accountName,
      accountNumber: options.mask ? this.maskAccount(row.accountNumber) : row.accountNumber,
      bankName: row.bankName ?? null,
      note: row.note ?? null,
      adminNote: row.adminNote ?? null,
      payoutReference: row.payoutReference ?? null,
      submittedAt: row.submittedAt ?? row.createdAt,
      reviewedAt: row.reviewedAt ?? null,
      paidAt: row.paidAt ?? null,
      createdAt: row.createdAt,
    };
  }

  private maskAccount(value: unknown): string {
    const raw = typeof value === 'string' ? value.trim() : '';
    if (!raw) return '';
    if (raw.includes('@')) {
      const [name, domain] = raw.split('@');
      return `${name.slice(0, 2)}${'*'.repeat(Math.max(2, name.length - 2))}@${domain}`;
    }
    if (raw.length <= 4) return '*'.repeat(raw.length);
    return `${'*'.repeat(Math.min(6, raw.length - 4))}${raw.slice(-4)}`;
  }

  // ---------------------------------------------------------------------------
  // Chat billing (Man -> Woman private messages)
  // ---------------------------------------------------------------------------

  async chatBillingContext(senderId: string, recipientId: string) {
    const settings = await this.getSettings();
    if (!settings.billingEnabled || !settings.chatBillingEnabled || settings.chatRateCoins <= 0) return null;
    const [sender, recipient] = await Promise.all([
      this.prisma.user.findUnique({ where: { id: senderId }, select: { gender: true } }),
      this.prisma.user.findUnique({ where: { id: recipientId }, select: { gender: true } }),
    ]);
    if (!isEligiblePaidPair(sender?.gender, recipient?.gender)) return null;
    return {
      rateCoins: settings.chatRateCoins,
      earnBps: settings.diamondEarnBps,
      senderGender: sender?.gender ?? null,
      recipientGender: recipient?.gender ?? null,
    };
  }

  /**
   * Debits the male sender and credits the woman's diamond wallet inside the
   * caller's message transaction. Throws 402 when the sender lacks coins, which
   * rolls the message back so a failed charge never creates a free message.
   */
  async chargeChatMessageInTx(
    tx: Tx,
    params: {
      messageId: string;
      senderId: string;
      recipientId: string;
      senderGender: unknown;
      recipientGender: unknown;
    },
  ) {
    const settings = await this.getSettings();
    if (!settings.billingEnabled || !settings.chatBillingEnabled || settings.chatRateCoins <= 0) return null;
    if (!isEligiblePaidPair(params.senderGender, params.recipientGender)) return null;
    const coins = settings.chatRateCoins;
    const diamonds = diamondsForCoins(coins, settings.diamondEarnBps);
    const debit = await this.debitCoinsInTx(tx, {
      userId: params.senderId,
      coins,
      type: 'CHAT_CHARGE',
      idempotencyKey: `chat:${params.messageId}:charge`,
      providerRef: params.messageId,
    });
    if (!debit.ok) {
      throw new HttpException(insufficientCoins(coins, debit.balance, 'send this message'), 402);
    }
    let recipientDiamondBalance: number | null = null;
    if (diamonds > 0) {
      const credit = await this.creditDiamondsInTx(tx, {
        userId: params.recipientId,
        diamonds,
        type: 'EARNING',
        sourceType: 'CHAT',
        sourceId: params.messageId,
        counterpartyId: params.senderId,
        description: `Private chat message (${coins} coins)`,
        idempotencyKey: `chat:${params.messageId}:earn`,
      });
      recipientDiamondBalance = credit.balanceAfter;
    }
    return {
      chargedCoins: coins,
      diamondsCredited: diamonds,
      coinBalance: debit.balanceAfter,
      recipientDiamondBalance,
    };
  }

  /** Emits balance updates after the owning transaction commits. */
  notifyCoinBalance(userId: string, balance: number) {
    this.realtime?.emitToUser(userId, 'wallet:updated', { balance });
  }

  notifyDiamondBalance(userId: string, balance: number) {
    this.realtime?.emitToUser(userId, 'diamonds:updated', { balance });
  }

  // ---------------------------------------------------------------------------
  // Call billing (per started minute, Man caller -> Woman callee)
  // ---------------------------------------------------------------------------

  async callRateFor(callerGender: unknown, calleeGender: unknown, kind: string) {
    const settings = await this.getSettings();
    if (!settings.billingEnabled || !settings.callBillingEnabled) return null;
    if (!isEligiblePaidPair(callerGender, calleeGender)) return null;
    const normalizedKind: 'VIDEO' | 'VOICE' =
      String(kind ?? '').toUpperCase() === 'VIDEO' ? 'VIDEO' : 'VOICE';
    const rate = normalizedKind === 'VIDEO' ? settings.videoRateCoinsPerMinute : settings.voiceRateCoinsPerMinute;
    if (rate <= 0) return null;
    return { ratePerMinute: rate, earnBps: settings.diamondEarnBps, kind: normalizedKind };
  }

  /** Fails fast (402) before a man's call even rings if he cannot pay minute 1. */
  async assertCallerCanPay(callerId: string, kind: string, callerGender: unknown, calleeGender: unknown) {
    const ctx = await this.callRateFor(callerGender, calleeGender, kind);
    if (!ctx) return null;
    const wallet = await this.prisma.wallet.findUnique({ where: { userId: callerId } });
    const balance = Number(wallet?.balance ?? 0);
    if (balance < ctx.ratePerMinute) {
      const label = ctx.kind === 'VIDEO' ? 'video' : 'voice';
      throw new HttpException(
        insufficientCoins(ctx.ratePerMinute, balance, `start this ${label} call (${ctx.ratePerMinute} coins per minute)`),
        402,
      );
    }
    return ctx;
  }

  /**
   * Ensures minutes 1..targetMinutes are billed for an answered call. Safe to
   * call repeatedly (live ticker, accept and hang-up) because each minute has
   * a unique billing row and a unique ledger idempotency key.
   */
  async billCallUpTo(call: any, targetMinutes: number): Promise<CallBillingSummary> {
    const empty: CallBillingSummary = {
      billable: false,
      minutesBilled: 0,
      coinsCharged: 0,
      diamondsCredited: 0,
      insufficient: false,
      ratePerMinute: null,
      earnBps: null,
    };
    const ctx = await this.callRateFor(call?.caller?.gender, call?.callee?.gender, call?.kind);
    const existing: any[] = (await this.prisma.callBilling.findMany({ where: { callId: call.id } })) ?? [];
    const totals = () => {
      let coins = 0;
      let diamonds = 0;
      let minutes = 0;
      for (const row of existing) {
        coins += row.coinsCharged;
        diamonds += row.diamondsCredited;
        minutes += 1;
      }
      return { coins, diamonds, minutes };
    };
    if (!ctx) {
      const t = totals();
      return { ...empty, minutesBilled: t.minutes, coinsCharged: t.coins, diamondsCredited: t.diamonds };
    }
    const summary: CallBillingSummary = {
      billable: true,
      minutesBilled: 0,
      coinsCharged: 0,
      diamondsCredited: 0,
      insufficient: false,
      ratePerMinute: ctx.ratePerMinute,
      earnBps: ctx.earnBps,
    };
    const target = Math.max(0, Math.floor(targetMinutes));
    const billed = new Set(existing.map((row) => row.minuteIndex));
    for (let minuteIndex = 1; minuteIndex <= target; minuteIndex += 1) {
      if (billed.has(minuteIndex)) continue;
      const result = await this.billCallMinute({
        call,
        minuteIndex,
        ratePerMinute: ctx.ratePerMinute,
        earnBps: ctx.earnBps,
        kind: ctx.kind,
      });
      if (result === 'INSUFFICIENT') {
        summary.insufficient = true;
        break;
      }
      if (result) existing.push({ ...result, __fresh: true });
    }
    const t = totals();
    summary.minutesBilled = t.minutes;
    summary.coinsCharged = t.coins;
    summary.diamondsCredited = t.diamonds;
    const addedCoins = existing.filter((row) => row.__fresh).reduce((sum, row) => sum + row.coinsCharged, 0);
    if (addedCoins > 0 || summary.insufficient) {
      const [callerWallet, calleeDiamond] = await Promise.all([
        this.prisma.wallet.findUnique({ where: { userId: call.callerId } }).catch(() => null),
        this.prisma.diamondWallet.findUnique({ where: { userId: call.calleeId } }).catch(() => null),
      ]);
      if (callerWallet) this.notifyCoinBalance(call.callerId, Number(callerWallet.balance));
      if (calleeDiamond) this.notifyDiamondBalance(call.calleeId, Number(calleeDiamond.balance));
    }
    return summary;
  }

  private async billCallMinute(params: {
    call: any;
    minuteIndex: number;
    ratePerMinute: number;
    earnBps: number;
    kind: 'VOICE' | 'VIDEO';
  }): Promise<any | 'INSUFFICIENT' | null> {
    const { call, minuteIndex, ratePerMinute, earnBps, kind } = params;
    const diamonds = diamondsForCoins(ratePerMinute, earnBps);
    try {
      return await this.prisma.$transaction(async (tx: any) => {
        const duplicate = await tx.callBilling.findUnique({
          where: { callId_minuteIndex: { callId: call.id, minuteIndex } },
        });
        if (duplicate) return duplicate;
        const debit = await this.debitCoinsInTx(tx, {
          userId: call.callerId,
          coins: ratePerMinute,
          type: 'CALL_CHARGE',
          idempotencyKey: `call:${call.id}:minute:${minuteIndex}:charge`,
          providerRef: call.id,
        });
        if (!debit.ok) return 'INSUFFICIENT' as const;
        const row = await tx.callBilling.create({
          data: {
            callId: call.id,
            minuteIndex,
            callerId: call.callerId,
            calleeId: call.calleeId,
            kind,
            coinsCharged: ratePerMinute,
            diamondsCredited: diamonds,
            earnBps,
          },
        });
        if (diamonds > 0) {
          await this.creditDiamondsInTx(tx, {
            userId: call.calleeId,
            diamonds,
            type: 'EARNING',
            sourceType: kind === 'VIDEO' ? 'VIDEO_CALL' : 'VOICE_CALL',
            sourceId: call.id,
            counterpartyId: call.callerId,
            description: `${kind === 'VIDEO' ? 'Video' : 'Voice'} call minute ${minuteIndex} (${ratePerMinute} coins)`,
            idempotencyKey: `call:${call.id}:minute:${minuteIndex}:earn`,
          });
        }
        return row;
      });
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const row = await this.prisma.callBilling.findUnique({
          where: { callId_minuteIndex: { callId: call.id, minuteIndex } },
        });
        return row ?? null;
      }
      throw error;
    }
  }

  // ---------------------------------------------------------------------------
  // Gift earning (Man sends a gift to a Woman -> she earns diamonds)
  // ---------------------------------------------------------------------------

  /**
   * Returns the settings when a gift from this pair should pay diamonds into
   * the woman's diamond wallet instead of crediting coins to her coin wallet.
   */
  async giftEarningContext(senderGender: unknown, recipientGender: unknown): Promise<EconomySettingsValues | null> {
    if (!isEligiblePaidPair(senderGender, recipientGender)) return null;
    const settings = await this.getSettings();
    if (!settings.billingEnabled || !settings.giftEarningEnabled) return null;
    return settings;
  }

  async creditGiftEarningInTx(
    tx: Tx,
    params: {
      giftSendId: string;
      senderId: string;
      recipientId: string;
      priceCoins: number;
      earnBps: number;
      giftName?: string;
    },
  ) {
    const diamonds = diamondsForCoins(params.priceCoins, params.earnBps);
    if (diamonds <= 0) return { diamondsCredited: 0, recipientDiamondBalance: null };
    const credit = await this.creditDiamondsInTx(tx, {
      userId: params.recipientId,
      diamonds,
      type: 'GIFT_EARNING',
      sourceType: 'GIFT',
      sourceId: params.giftSendId,
      counterpartyId: params.senderId,
      description: `Gift received${params.giftName ? `: ${params.giftName}` : ''} (${params.priceCoins} coins)`,
      idempotencyKey: `gift:${params.giftSendId}:earn`,
    });
    return { diamondsCredited: diamonds, recipientDiamondBalance: credit.balanceAfter };
  }

  // ---------------------------------------------------------------------------
  // Identity verification (KYC) for women who want to cash out
  // ---------------------------------------------------------------------------

  private async requireWomanAccount(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, gender: true, status: true, username: true },
    });
    if (!user) throw new NotFoundException('Account not found');
    if (normalizeGender(user.gender) !== 'woman') {
      throw new ForbiddenException(
        'Diamond earnings and withdrawals are available to women accounts only',
      );
    }
    return user;
  }

  private shapeKyc(row: any, options: { mask?: boolean } = {}) {
    if (!row) return null;
    return {
      id: row.id,
      legalName: row.legalName,
      country: row.country ?? null,
      phone: row.phone ?? null,
      idType: row.idType,
      idNumber: options.mask ? this.maskAccount(row.idNumber) : row.idNumber,
      status: row.status,
      note: row.note ?? null,
      submittedAt: row.submittedAt,
      reviewedAt: row.reviewedAt ?? null,
    };
  }

  async getKyc(userId: string) {
    const row = await this.prisma.kycProfile.findUnique({ where: { userId } });
    return { kyc: this.shapeKyc(row, { mask: true }) };
  }

  async submitKyc(userId: string, input: any) {
    await this.requireWomanAccount(userId);
    const body = input ?? {};
    const legalName = typeof body.legalName === 'string' ? body.legalName.trim() : '';
    if (legalName.length < 2 || legalName.length > 120) {
      throw new BadRequestException('Enter the full legal name shown on your ID (2-120 characters)');
    }
    const idType = typeof body.idType === 'string' ? body.idType.trim().toUpperCase() : '';
    if (!(KYC_ID_TYPES as readonly string[]).includes(idType)) {
      throw new BadRequestException(`ID type must be one of ${KYC_ID_TYPES.join(', ')}`);
    }
    const idNumber = typeof body.idNumber === 'string' ? body.idNumber.trim() : '';
    if (idNumber.length < 4 || idNumber.length > 60) {
      throw new BadRequestException('Enter a valid ID number (4-60 characters)');
    }
    const country =
      typeof body.country === 'string' && body.country.trim()
        ? body.country.trim().toUpperCase().slice(0, 2)
        : null;
    const phone =
      typeof body.phone === 'string' && body.phone.trim() ? body.phone.trim().slice(0, 40) : null;

    const existing = await this.prisma.kycProfile.findUnique({ where: { userId } });
    if (existing?.status === 'VERIFIED') {
      throw new ConflictException('Your identity is already verified');
    }
    const now = new Date();
    const row = await this.prisma.kycProfile.upsert({
      where: { userId },
      create: {
        userId,
        legalName,
        country,
        phone,
        idType,
        idNumber,
        status: 'PENDING',
        submittedAt: now,
      },
      update: {
        legalName,
        country,
        phone,
        idType,
        idNumber,
        status: 'PENDING',
        note: null,
        reviewedAt: null,
        reviewedById: null,
        submittedAt: now,
      },
    });
    return { kyc: this.shapeKyc(row, { mask: true }), submitted: true };
  }

  // ---------------------------------------------------------------------------
  // Withdrawal requests (women cash out diamonds)
  // ---------------------------------------------------------------------------

  async getMyKycStatus(userId: string): Promise<'NONE' | 'PENDING' | 'VERIFIED' | 'REJECTED'> {
    const row = await this.prisma.kycProfile.findUnique({
      where: { userId },
      select: { status: true },
    });
    const status = String(row?.status ?? 'NONE');
    return status === 'PENDING' || status === 'VERIFIED' || status === 'REJECTED' ? status : 'NONE';
  }

  private async generateWithdrawalReference(tx: Tx): Promise<string> {
    const date = new Date().toISOString().slice(0, 10).replace(/-/g, '');
    for (let attempt = 0; attempt < 5; attempt += 1) {
      const candidate = `PW-${date}-${randomBytes(3).toString('hex').toUpperCase()}`;
      const clash = await tx.withdrawalRequest.findUnique({
        where: { reference: candidate },
        select: { id: true },
      });
      if (!clash) return candidate;
    }
    return `PW-${date}-${randomBytes(6).toString('hex').toUpperCase()}`;
  }

  async submitWithdrawal(userId: string, input: any) {
    await this.requireWomanAccount(userId);
    const body = input ?? {};
    const rawKey = typeof body.idempotencyKey === 'string' ? body.idempotencyKey.trim() : '';
    if (rawKey.length < 8 || rawKey.length > 120) {
      throw new BadRequestException('idempotencyKey is required (8-120 characters) so retries never double-pay');
    }
    const scopedKey = `withdrawal:req:${userId}:${rawKey}`;
    const existing = await this.prisma.withdrawalRequest.findUnique({ where: { idempotencyKey: scopedKey } });
    if (existing) {
      if (existing.userId !== userId) {
        throw new ConflictException('This withdrawal request belongs to another account');
      }
      return {
        request: this.shapeWithdrawal(existing, { mask: true }),
        wallet: await this.getDiamondWallet(userId),
        alreadyProcessed: true,
      };
    }

    const settings = await this.getSettings();
    if (!settings.withdrawalsEnabled) {
      throw new ForbiddenException('Withdrawals are temporarily paused. Please try again later.');
    }
    if (settings.requireKyc) {
      const kycStatus = await this.getMyKycStatus(userId);
      if (kycStatus !== 'VERIFIED') {
        const message =
          kycStatus === 'PENDING'
            ? 'Your identity verification is still pending review. You can withdraw once an admin verifies it.'
            : kycStatus === 'REJECTED'
              ? 'Your previous identity verification was rejected. Submit your ID again before withdrawing.'
              : 'Verify your identity before requesting a withdrawal.';
        throw new ForbiddenException(message);
      }
    }

    const method = typeof body.method === 'string' ? body.method.trim().toLowerCase() : '';
    const methodDef = PAYOUT_METHODS.find((item) => item.id === method);
    if (!methodDef || !settings.payoutMethods.includes(method)) {
      throw new BadRequestException(
        `Choose a supported payout method: ${settings.payoutMethods.join(', ') || 'none configured'}`,
      );
    }
    const accountName = typeof body.accountName === 'string' ? body.accountName.trim() : '';
    if (accountName.length < 2 || accountName.length > 120) {
      throw new BadRequestException('Account holder name is required (2-120 characters)');
    }
    const accountNumber = typeof body.accountNumber === 'string' ? body.accountNumber.trim() : '';
    if (accountNumber.length < 3 || accountNumber.length > 120) {
      throw new BadRequestException(`${methodDef.accountLabel} is required (3-120 characters)`);
    }
    const bankNameRaw = typeof body.bankName === 'string' ? body.bankName.trim() : '';
    if (method === 'bank_transfer' && bankNameRaw.length < 2) {
      throw new BadRequestException('Bank name is required for bank transfers');
    }
    if (bankNameRaw.length > 120) throw new BadRequestException('Bank name is too long');
    const note = typeof body.note === 'string' ? body.note.trim() : '';
    if (note.length > 240) throw new BadRequestException('Note cannot be longer than 240 characters');

    const wallet = await this.ensureDiamondWallet(userId);
    const available = Number(wallet.balance);
    const rawDiamonds =
      body.diamonds === undefined || body.diamonds === null || body.diamonds === ''
        ? available
        : body.diamonds;
    const diamonds = this.requireInt(rawDiamonds, 'diamonds', 1, 2_000_000_000);
    if (diamonds < settings.minWithdrawalDiamonds) {
      throw new BadRequestException(
        `The minimum withdrawal is ${settings.minWithdrawalDiamonds.toLocaleString('en-US')} diamonds. You requested ${diamonds.toLocaleString('en-US')}.`,
      );
    }
    if (diamonds > available) {
      throw new BadRequestException(
        `You only have ${available.toLocaleString('en-US')} diamonds available to withdraw.`,
      );
    }
    const math = calculateWithdrawalMath({
      diamonds,
      diamondsPerUsd: settings.diamondsPerUsd,
      feeBps: settings.withdrawalFeeBps,
    });
    if (math.payoutUsdCents < 1) {
      throw new BadRequestException('This withdrawal amount converts to less than $0.01 and cannot be paid out');
    }
    if (math.payoutUsdCents > 2_000_000_000) {
      throw new BadRequestException('This withdrawal amount is too large for a single request');
    }

    try {
      const outcome = await this.prisma.$transaction(async (tx: any) => {
        const raced = await tx.withdrawalRequest.findUnique({ where: { idempotencyKey: scopedKey } });
        if (raced) return { row: raced, fresh: false, wallet: null };
        const walletRow = await tx.diamondWallet.findUnique({ where: { userId } });
        if (!walletRow || walletRow.balance < BigInt(diamonds)) {
          throw new BadRequestException('Insufficient diamond balance for this withdrawal');
        }
        const reserved = await tx.diamondWallet.updateMany({
          where: { id: walletRow.id, balance: { gte: BigInt(diamonds) } },
          data: {
            balance: { decrement: BigInt(diamonds) },
            pending: { increment: BigInt(diamonds) },
          },
        });
        if (!reserved || reserved.count !== 1) {
          throw new BadRequestException('Insufficient diamond balance for this withdrawal');
        }
        const freshWallet = await tx.diamondWallet.findUnique({ where: { id: walletRow.id } });
        const reference = await this.generateWithdrawalReference(tx);
        const request = await tx.withdrawalRequest.create({
          data: {
            reference,
            userId,
            diamonds,
            feeDiamonds: math.feeDiamonds,
            netDiamonds: math.netDiamonds,
            diamondsPerUsd: math.diamondsPerUsd,
            feeBps: math.feeBps,
            payoutUsdCents: math.payoutUsdCents,
            currency: 'USD',
            method,
            accountName,
            accountNumber,
            bankName: bankNameRaw || null,
            note: note || null,
            status: 'PENDING',
            idempotencyKey: scopedKey,
          },
        });
        await tx.diamondLedgerEntry.create({
          data: {
            diamondWalletId: walletRow.id,
            userId,
            type: 'WITHDRAWAL',
            amount: -BigInt(diamonds),
            balanceAfter: freshWallet.balance,
            pendingAfter: freshWallet.pending,
            sourceType: 'WITHDRAWAL',
            sourceId: request.id,
            description: `Withdrawal ${reference} reserved (${math.payoutUsdCents} USD cents after fee)`,
            idempotencyKey: `withdrawal:${request.id}:hold`,
          },
        });
        return { row: request, fresh: true, wallet: freshWallet };
      });

      const walletSnapshot = await this.getDiamondWallet(userId);
      const shaped = this.shapeWithdrawal(outcome.row ?? outcome, { mask: true });
      if ((outcome as any).fresh) {
        this.notifyDiamondBalance(userId, walletSnapshot.balance);
        this.realtime?.emitToUser(userId, 'withdrawal:updated', { withdrawal: shaped });
      }
      return { request: shaped, wallet: walletSnapshot, alreadyProcessed: !(outcome as any).fresh };
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const dup = await this.prisma.withdrawalRequest.findUnique({ where: { idempotencyKey: scopedKey } });
        if (dup && dup.userId === userId) {
          return {
            request: this.shapeWithdrawal(dup, { mask: true }),
            wallet: await this.getDiamondWallet(userId),
            alreadyProcessed: true,
          };
        }
      }
      throw error;
    }
  }

  async listMyWithdrawals(userId: string, query: { take?: unknown; skip?: unknown } = {}) {
    const { take, skip } = parsePaging(query ?? {}, 20);
    const where = { userId };
    const [rows, total, wallet] = await Promise.all([
      this.prisma.withdrawalRequest.findMany({ where, orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], take, skip }),
      this.prisma.withdrawalRequest.count({ where }),
      this.getDiamondWallet(userId),
    ]);
    return {
      wallet,
      take,
      skip,
      total,
      hasMore: skip + rows.length < total,
      items: rows.map((row: any) => this.shapeWithdrawal(row, { mask: true })),
    };
  }

  async cancelWithdrawal(userId: string, withdrawalId: string) {
    const id = typeof withdrawalId === 'string' ? withdrawalId.trim() : '';
    if (!id) throw new BadRequestException('Withdrawal id is required');
    const result = await this.prisma.$transaction(async (tx: any) => {
      const request = await tx.withdrawalRequest.findUnique({ where: { id } });
      if (!request || request.userId !== userId) throw new NotFoundException('Withdrawal request not found');
      if (request.status === 'CANCELLED') return { request, fresh: false };
      if (request.status !== 'PENDING') {
        throw new ConflictException(
          `Only pending withdrawal requests can be cancelled (this one is ${request.status})`,
        );
      }
      const claimed = await tx.withdrawalRequest.updateMany({
        where: { id, userId, status: 'PENDING' },
        data: { status: 'CANCELLED', reviewedAt: new Date(), adminNote: 'Cancelled by user' },
      });
      if (!claimed || claimed.count !== 1) {
        throw new ConflictException('This withdrawal request was just processed by an admin. Refresh to see its status.');
      }
      const wallet = await tx.diamondWallet.findUnique({ where: { userId } });
      if (!wallet) throw new NotFoundException('Diamond wallet not found');
      const amount = BigInt(request.diamonds);
      await tx.diamondWallet.update({
        where: { id: wallet.id },
        data: { balance: { increment: amount }, pending: { decrement: amount } },
      });
      const fresh = await tx.diamondWallet.findUnique({ where: { id: wallet.id } });
      await tx.diamondLedgerEntry.create({
        data: {
          diamondWalletId: wallet.id,
          userId,
          type: 'WITHDRAWAL_REFUND',
          amount,
          balanceAfter: fresh.balance,
          pendingAfter: fresh.pending,
          sourceType: 'WITHDRAWAL',
          sourceId: request.id,
          description: `Withdrawal ${request.reference} cancelled â€” diamonds returned`,
          idempotencyKey: `withdrawal:${request.id}:refund`,
        },
      });
      const updated = await tx.withdrawalRequest.findUnique({ where: { id } });
      return { request: updated, fresh: true };
    });
    const walletSnapshot = await this.getDiamondWallet(userId);
    const shaped = this.shapeWithdrawal(result.request, { mask: true });
    if (result.fresh) {
      this.notifyDiamondBalance(userId, walletSnapshot.balance);
      this.realtime?.emitToUser(userId, 'withdrawal:updated', { withdrawal: shaped });
    }
    return { request: shaped, wallet: walletSnapshot, alreadyProcessed: !result.fresh };
  }

  // ---------------------------------------------------------------------------
  // Admin: withdrawals, KYC, overview, user lookup, audit
  // ---------------------------------------------------------------------------

  async adminListWithdrawals(
    query: { status?: unknown; take?: unknown; skip?: unknown; search?: unknown } = {},
  ) {
    const { take, skip } = parsePaging(query ?? {}, 30);
    const rawStatus = typeof query.status === 'string' ? query.status.trim().toUpperCase() : 'ALL';
    if (rawStatus !== 'ALL' && !(WITHDRAWAL_STATUSES as readonly string[]).includes(rawStatus)) {
      throw new BadRequestException(`status must be one of ALL, ${WITHDRAWAL_STATUSES.join(', ')}`);
    }
    const search = typeof query.search === 'string' ? query.search.trim() : '';
    const where: any = {};
    if (rawStatus !== 'ALL') where.status = rawStatus;
    if (search) {
      where.OR = [
        { reference: { contains: search, mode: 'insensitive' } },
        { accountName: { contains: search, mode: 'insensitive' } },
        { user: { username: { contains: search, mode: 'insensitive' } } },
        { user: { email: { contains: search, mode: 'insensitive' } } },
      ];
    }
    const [rows, total, grouped] = await Promise.all([
      this.prisma.withdrawalRequest.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take,
        skip,
        include: {
          user: {
            select: {
              id: true,
              username: true,
              email: true,
              fullName: true,
              country: true,
              profile: { select: { displayName: true, avatarUrl: true } },
            },
          },
        },
      }),
      this.prisma.withdrawalRequest.count({ where }),
      this.prisma.withdrawalRequest.groupBy({
        by: ['status'],
        where,
        _count: { _all: true },
        _sum: { diamonds: true, payoutUsdCents: true },
      }),
    ]);
    const userIds = [...new Set(rows.map((row: any) => row.userId))] as string[];
    const kycRows = userIds.length
      ? await this.prisma.kycProfile.findMany({ where: { userId: { in: userIds } } })
      : [];
    const kycByUser = new Map<string, any>(kycRows.map((row: any) => [row.userId, row]));
    const counts: Record<string, { count: number; diamonds: number; payoutUsdCents: number }> = {};
    for (const status of WITHDRAWAL_STATUSES) counts[status] = { count: 0, diamonds: 0, payoutUsdCents: 0 };
    for (const group of grouped as any[]) {
      counts[group.status] = {
        count: group._count?._all ?? 0,
        diamonds: Number(group._sum?.diamonds ?? 0),
        payoutUsdCents: Number(group._sum?.payoutUsdCents ?? 0),
      };
    }
    return {
      status: rawStatus,
      statuses: ['ALL', ...WITHDRAWAL_STATUSES],
      search,
      take,
      skip,
      total,
      hasMore: skip + rows.length < total,
      counts,
      items: rows.map((row: any) => ({
        ...this.shapeWithdrawal(row, { mask: false }),
        user: {
          id: row.user?.id,
          username: row.user?.username,
          email: row.user?.email ?? null,
          fullName: row.user?.fullName ?? null,
          country: row.user?.country ?? null,
          displayName: row.user?.profile?.displayName || row.user?.fullName || row.user?.username,
          avatarUrl: row.user?.profile?.avatarUrl ?? null,
        },
        kyc: this.shapeKyc(kycByUser.get(row.userId), { mask: false }),
      })),
    };
  }

  private adminNoteOf(input: any, required = false): string | null {
    const raw = input?.adminNote;
    if (raw === undefined || raw === null) {
      if (required) throw new BadRequestException('adminNote is required');
      return null;
    }
    if (typeof raw !== 'string') throw new BadRequestException('adminNote must be text');
    const note = raw.trim();
    if (required && note.length < 2) throw new BadRequestException('adminNote is required');
    if (note.length > 300) throw new BadRequestException('adminNote cannot be longer than 300 characters');
    return note || null;
  }

  async adminApproveWithdrawal(withdrawalId: string, adminId: string, input: any) {
    const id = String(withdrawalId ?? '').trim();
    if (!id) throw new BadRequestException('Withdrawal id is required');
    const adminNote = this.adminNoteOf(input);
    const result = await this.prisma.$transaction(async (tx: any) => {
      const request = await tx.withdrawalRequest.findUnique({ where: { id } });
      if (!request) throw new NotFoundException('Withdrawal request not found');
      if (request.status === 'APPROVED') return { request, fresh: false };
      if (request.status !== 'PENDING') {
        throw new ConflictException(`Only pending requests can be approved (this one is ${request.status})`);
      }
      const claimed = await tx.withdrawalRequest.updateMany({
        where: { id, status: 'PENDING' },
        data: {
          status: 'APPROVED',
          processedById: adminId,
          reviewedAt: new Date(),
          ...(adminNote !== null ? { adminNote } : {}),
        },
      });
      if (!claimed || claimed.count !== 1) throw new ConflictException('This request was just updated. Refresh and try again.');
      const updated = await tx.withdrawalRequest.findUnique({ where: { id } });
      return { request: updated, fresh: true };
    });
    if (result.fresh) {
      await this.audit(adminId, 'WITHDRAWAL_APPROVED', 'WithdrawalRequest', id, {
        reference: result.request.reference,
        adminNote,
      });
      this.emitWithdrawalUpdate(result.request);
    }
    return { request: this.shapeWithdrawal(result.request, { mask: false }), alreadyProcessed: !result.fresh };
  }

  async adminMarkWithdrawalPaid(withdrawalId: string, adminId: string, input: any) {
    const id = String(withdrawalId ?? '').trim();
    if (!id) throw new BadRequestException('Withdrawal id is required');
    const payoutReference =
      typeof input?.payoutReference === 'string' ? input.payoutReference.trim() : '';
    if (payoutReference.length < 2 || payoutReference.length > 120) {
      throw new BadRequestException('Enter the real payout reference / transaction id (2-120 characters)');
    }
    const adminNote = this.adminNoteOf(input);
    const result = await this.prisma.$transaction(async (tx: any) => {
      const request = await tx.withdrawalRequest.findUnique({ where: { id } });
      if (!request) throw new NotFoundException('Withdrawal request not found');
      if (request.status === 'PAID') return { request, fresh: false };
      if (request.status !== 'APPROVED') {
        throw new ConflictException(
          `Approve the request before marking it paid (this one is ${request.status})`,
        );
      }
      const claimed = await tx.withdrawalRequest.updateMany({
        where: { id, status: 'APPROVED' },
        data: {
          status: 'PAID',
          paidAt: new Date(),
          payoutReference,
          processedById: adminId,
          ...(adminNote !== null ? { adminNote } : {}),
        },
      });
      if (!claimed || claimed.count !== 1) throw new ConflictException('This request was just updated. Refresh and try again.');
      const amount = BigInt(request.diamonds);
      await tx.diamondWallet.updateMany({
        where: { userId: request.userId, pending: { gte: amount } },
        data: { pending: { decrement: amount }, lifetimeWithdrawn: { increment: amount } },
      });
      const updated = await tx.withdrawalRequest.findUnique({ where: { id } });
      return { request: updated, fresh: true };
    });
    if (result.fresh) {
      await this.audit(adminId, 'WITHDRAWAL_PAID', 'WithdrawalRequest', id, {
        reference: result.request.reference,
        payoutReference,
        payoutUsdCents: result.request.payoutUsdCents,
      });
      this.emitWithdrawalUpdate(result.request);
    }
    return { request: this.shapeWithdrawal(result.request, { mask: false }), alreadyProcessed: !result.fresh };
  }

  async adminRejectWithdrawal(withdrawalId: string, adminId: string, input: any) {
    const id = String(withdrawalId ?? '').trim();
    if (!id) throw new BadRequestException('Withdrawal id is required');
    const adminNote = this.adminNoteOf(input, true);
    try {
      const result = await this.prisma.$transaction(async (tx: any) => {
        const request = await tx.withdrawalRequest.findUnique({ where: { id } });
        if (!request) throw new NotFoundException('Withdrawal request not found');
        if (request.status === 'REJECTED') return { request, fresh: false };
        if (request.status !== 'PENDING' && request.status !== 'APPROVED') {
          throw new ConflictException(`This request cannot be rejected (it is ${request.status})`);
        }
        const claimed = await tx.withdrawalRequest.updateMany({
          where: { id, status: { in: ['PENDING', 'APPROVED'] } },
          data: {
            status: 'REJECTED',
            adminNote,
            processedById: adminId,
            reviewedAt: new Date(),
          },
        });
        if (!claimed || claimed.count !== 1) throw new ConflictException('This request was just updated. Refresh and try again.');
        const wallet = await tx.diamondWallet.findUnique({ where: { userId: request.userId } });
        if (!wallet) throw new NotFoundException('Diamond wallet not found');
        const amount = BigInt(request.diamonds);
        await tx.diamondWallet.update({
          where: { id: wallet.id },
          data: { balance: { increment: amount }, pending: { decrement: amount } },
        });
        const fresh = await tx.diamondWallet.findUnique({ where: { id: wallet.id } });
        await tx.diamondLedgerEntry.create({
          data: {
            diamondWalletId: wallet.id,
            userId: request.userId,
            type: 'WITHDRAWAL_REFUND',
            amount,
            balanceAfter: fresh.balance,
            pendingAfter: fresh.pending,
            sourceType: 'WITHDRAWAL',
            sourceId: request.id,
            description: `Withdrawal ${request.reference} rejected â€” diamonds returned`,
            idempotencyKey: `withdrawal:${request.id}:refund`,
          },
        });
        const updated = await tx.withdrawalRequest.findUnique({ where: { id } });
        return { request: updated, fresh: true, walletId: wallet.id, walletUserId: request.userId };
      });
      if (result.fresh) {
        await this.audit(adminId, 'WITHDRAWAL_REJECTED', 'WithdrawalRequest', id, {
          reference: result.request.reference,
          adminNote,
        });
        const wallet = await this.prisma.diamondWallet.findUnique({ where: { id: (result as any).walletId } }).catch(() => null);
        if (wallet) this.notifyDiamondBalance((result as any).walletUserId, Number(wallet.balance));
        this.emitWithdrawalUpdate(result.request);
      }
      return { request: this.shapeWithdrawal(result.request, { mask: false }), alreadyProcessed: !result.fresh };
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const current = await this.prisma.withdrawalRequest.findUnique({ where: { id } });
        if (current?.status === 'REJECTED') {
          return { request: this.shapeWithdrawal(current, { mask: false }), alreadyProcessed: true };
        }
      }
      throw error;
    }
  }

  private emitWithdrawalUpdate(request: any) {
    try {
      this.realtime?.emitToUser(request.userId, 'withdrawal:updated', {
        withdrawal: this.shapeWithdrawal(request, { mask: true }),
      });
    } catch {
      // Realtime delivery is best-effort; the database is already updated.
    }
  }

  async adminListKyc(query: { status?: unknown; take?: unknown; skip?: unknown } = {}) {
    const { take, skip } = parsePaging(query ?? {}, 30);
    const rawStatus = typeof query.status === 'string' ? query.status.trim().toUpperCase() : 'ALL';
    const allowed = ['ALL', 'PENDING', 'VERIFIED', 'REJECTED'];
    if (!allowed.includes(rawStatus)) throw new BadRequestException(`status must be one of ${allowed.join(', ')}`);
    const where: any = rawStatus === 'ALL' ? {} : { status: rawStatus };
    const [rows, total, grouped] = await Promise.all([
      this.prisma.kycProfile.findMany({
        where,
        orderBy: [{ submittedAt: 'desc' }],
        take,
        skip,
        include: {
          user: {
            select: {
              id: true,
              username: true,
              email: true,
              fullName: true,
              country: true,
              profile: { select: { displayName: true, avatarUrl: true } },
            },
          },
        },
      }),
      this.prisma.kycProfile.count({ where }),
      this.prisma.kycProfile.groupBy({ by: ['status'], _count: { _all: true } }),
    ]);
    const counts: Record<string, number> = { PENDING: 0, VERIFIED: 0, REJECTED: 0 };
    for (const group of grouped as any[]) counts[group.status] = group._count?._all ?? 0;
    return {
      status: rawStatus,
      statuses: allowed,
      take,
      skip,
      total,
      hasMore: skip + rows.length < total,
      counts,
      items: rows.map((row: any) => ({
        ...this.shapeKyc(row, { mask: false }),
        user: {
          id: row.user?.id,
          username: row.user?.username,
          email: row.user?.email ?? null,
          fullName: row.user?.fullName ?? null,
          country: row.user?.country ?? null,
          displayName: row.user?.profile?.displayName || row.user?.fullName || row.user?.username,
        },
      })),
    };
  }

  async adminReviewKyc(kycId: string, adminId: string, input: any) {
    const id = String(kycId ?? '').trim();
    if (!id) throw new BadRequestException('KYC id is required');
    const status = typeof input?.status === 'string' ? input.status.trim().toUpperCase() : '';
    if (status !== 'VERIFIED' && status !== 'REJECTED') {
      throw new BadRequestException('status must be VERIFIED or REJECTED');
    }
    const noteRaw = typeof input?.note === 'string' ? input.note.trim() : '';
    if (status === 'REJECTED' && noteRaw.length < 2) {
      throw new BadRequestException('Explain why the verification was rejected (note is required)');
    }
    if (noteRaw.length > 300) throw new BadRequestException('note cannot be longer than 300 characters');
    const existing = await this.prisma.kycProfile.findUnique({ where: { id } });
    if (!existing) throw new NotFoundException('Verification submission not found');
    if (existing.status === 'VERIFIED' && status === 'VERIFIED') {
      return { kyc: this.shapeKyc(existing, { mask: false }), alreadyProcessed: true };
    }
    const claimed = await this.prisma.kycProfile.updateMany({
      where: { id, status: { in: ['PENDING', 'REJECTED'] } },
      data: {
        status,
        note: noteRaw || null,
        reviewedAt: new Date(),
        reviewedById: adminId,
      },
    });
    if (!claimed || claimed.count !== 1) {
      throw new ConflictException('This verification has already been approved and cannot be changed here');
    }
    const updated = await this.prisma.kycProfile.findUnique({ where: { id } });
    await this.audit(adminId, `KYC_${status}`, 'KycProfile', id, { userId: existing.userId, note: noteRaw || null });
    return { kyc: this.shapeKyc(updated, { mask: false }), alreadyProcessed: false };
  }

  async adminStats() {
    const [
      totalUsers,
      women,
      coinSum,
      diamondAgg,
      pendingKyc,
      paidPurchases,
      spendAgg,
      withdrawalGroups,
    ] = await Promise.all([
      this.prisma.user.count(),
      this.prisma.user.count({ where: { gender: { equals: 'woman', mode: 'insensitive' } } }),
      this.prisma.wallet.aggregate({ _sum: { balance: true } }),
      this.prisma.diamondWallet.aggregate({
        _sum: { balance: true, pending: true, lifetimeEarned: true, lifetimeWithdrawn: true },
      }),
      this.prisma.kycProfile.count({ where: { status: 'PENDING' } }),
      this.prisma.coinPurchase.aggregate({
        where: { status: 'PAID' },
        _sum: { priceCents: true, totalCoins: true },
        _count: { _all: true },
      }),
      this.prisma.ledgerEntry.aggregate({
        where: { type: { in: ['CHAT_CHARGE', 'CALL_CHARGE', 'GIFT_SENT'] } },
        _sum: { amount: true },
      }),
      this.prisma.withdrawalRequest.groupBy({
        by: ['status'],
        _count: { _all: true },
        _sum: { diamonds: true, payoutUsdCents: true },
      }),
    ]);
    const withdrawals: Record<string, { count: number; diamonds: number; payoutUsdCents: number }> = {};
    for (const status of WITHDRAWAL_STATUSES) withdrawals[status] = { count: 0, diamonds: 0, payoutUsdCents: 0 };
    for (const group of withdrawalGroups as any[]) {
      withdrawals[group.status] = {
        count: group._count?._all ?? 0,
        diamonds: Number(group._sum?.diamonds ?? 0),
        payoutUsdCents: Number(group._sum?.payoutUsdCents ?? 0),
      };
    }
    const coinsSpent = Math.abs(Number(spendAgg?._sum?.amount ?? 0));
    const safeCount = async (delegate: any, args: any) => {
      try {
        return delegate?.count ? Number(await delegate.count(args)) : 0;
      } catch {
        return 0;
      }
    };
    const [openReports, openSupportTickets, suspendedUsers, bannedUsers, activeLiveRooms, totalPosts] =
      await Promise.all([
        safeCount((this.prisma as any).report, { where: { status: 'OPEN' } }),
        safeCount((this.prisma as any).supportTicket, { where: { status: 'OPEN' } }),
        safeCount((this.prisma as any).user, { where: { status: 'SUSPENDED' } }),
        safeCount((this.prisma as any).user, { where: { status: 'BANNED' } }),
        safeCount((this.prisma as any).liveRoom, { where: { status: 'LIVE' } }),
        safeCount((this.prisma as any).post, {}),
      ]);
    return {
      users: { total: totalUsers, women },
      moderation: { openReports, openSupportTickets, suspendedUsers, bannedUsers },
      live: { activeRooms: activeLiveRooms },
      posts: { total: totalPosts },
      coins: {
        circulating: Number(coinSum?._sum?.balance ?? 0),
        spentOnChatCallsGifts: coinsSpent,
      },
      diamonds: {
        circulating: Number(diamondAgg?._sum?.balance ?? 0),
        pending: Number(diamondAgg?._sum?.pending ?? 0),
        lifetimeEarned: Number(diamondAgg?._sum?.lifetimeEarned ?? 0),
        lifetimeWithdrawn: Number(diamondAgg?._sum?.lifetimeWithdrawn ?? 0),
      },
      revenue: {
        paidCoinPurchases: paidPurchases?._count?._all ?? 0,
        paidCoinRevenueCents: Number(paidPurchases?._sum?.priceCents ?? 0),
        paidCoinsSold: Number(paidPurchases?._sum?.totalCoins ?? 0),
      },
      withdrawals,
      kyc: { pending: pendingKyc },
      generatedAt: new Date().toISOString(),
    };
  }

  async adminUsers(query: { q?: unknown; take?: unknown; role?: unknown; status?: unknown } = {}) {
    const rawTake = Number(query?.take);
    const take = Number.isFinite(rawTake) ? Math.max(1, Math.min(Math.floor(rawTake), 50)) : 25;
    const q = typeof query?.q === 'string' ? query.q.trim() : '';
    const roleFilter = typeof query?.role === 'string' ? query.role.trim().toUpperCase() : '';
    const statusFilter = typeof query?.status === 'string' ? query.status.trim().toUpperCase() : '';
    const where: any = q
      ? {
          OR: [
            { username: { contains: q, mode: 'insensitive' } },
            { email: { contains: q, mode: 'insensitive' } },
            { fullName: { contains: q, mode: 'insensitive' } },
          ],
        }
      : {};
    if (roleFilter === 'ADMIN' || roleFilter === 'USER') where.role = roleFilter;
    if (statusFilter === 'ACTIVE' || statusFilter === 'SUSPENDED' || statusFilter === 'BANNED') {
      where.status = statusFilter;
    }
    const rows = await this.prisma.user.findMany({
      where,
      orderBy: [{ createdAt: 'desc' }],
      take,
      select: {
        id: true,
        username: true,
        email: true,
        fullName: true,
        role: true,
        status: true,
        gender: true,
        country: true,
        createdAt: true,
        lastActiveAt: true,
        profile: { select: { displayName: true, avatarUrl: true } },
        wallet: { select: { balance: true } },
        diamondWallet: { select: { balance: true, pending: true, lifetimeEarned: true, lifetimeWithdrawn: true } },
        kycProfile: { select: { status: true } },
        _count: { select: { withdrawalRequests: true } },
      },
    });
    return {
      q,
      role: roleFilter || null,
      status: statusFilter || null,
      take,
      count: rows.length,
      items: rows.map((row: any) => ({
        id: row.id,
        username: row.username,
        email: row.email ?? null,
        fullName: row.fullName ?? null,
        displayName: row.profile?.displayName || row.fullName || row.username,
        avatarUrl: row.profile?.avatarUrl ?? null,
        role: row.role,
        status: row.status,
        gender: row.gender ?? null,
        country: row.country ?? null,
        createdAt: row.createdAt,
        lastActiveAt: row.lastActiveAt ?? null,
        coinBalance: Number(row.wallet?.balance ?? 0),
        diamondBalance: Number(row.diamondWallet?.balance ?? 0),
        diamondPending: Number(row.diamondWallet?.pending ?? 0),
        lifetimeEarned: Number(row.diamondWallet?.lifetimeEarned ?? 0),
        lifetimeWithdrawn: Number(row.diamondWallet?.lifetimeWithdrawn ?? 0),
        kycStatus: row.kycProfile?.status ?? null,
        withdrawals: row._count?.withdrawalRequests ?? 0,
      })),
    };
  }

  async adminAuditLogs(query: { take?: unknown } = {}) {
    const rawTake = Number(query?.take);
    const take = Number.isFinite(rawTake) ? Math.max(1, Math.min(Math.floor(rawTake), 100)) : 40;
    const rows = await this.prisma.economyAuditLog.findMany({
      orderBy: [{ createdAt: 'desc' }],
      take,
      include: {
        admin: {
          select: { id: true, username: true, profile: { select: { displayName: true } } },
        },
      },
    });
    return {
      take,
      items: rows.map((row: any) => ({
        id: row.id,
        action: row.action,
        targetType: row.targetType,
        targetId: row.targetId ?? null,
        details: row.details ?? null,
        createdAt: row.createdAt,
        admin: {
          id: row.admin?.id,
          username: row.admin?.username,
          displayName: row.admin?.profile?.displayName || row.admin?.username,
        },
      })),
    };
  }

  // ---------------------------------------------------------------------------
  // Admin operations: user management, moderation, support, ledger, analytics
  // ---------------------------------------------------------------------------

  private adminUserIdSelect() {
    return { id: true, username: true, email: true, profile: { select: { displayName: true, avatarUrl: true } } };
  }

  private shapeAdminUserRef(user: any) {
    if (!user) return null;
    return {
      id: user.id,
      username: user.username,
      displayName: user.profile?.displayName || user.fullName || user.username,
      avatarUrl: user.profile?.avatarUrl ?? null,
    };
  }

  /** Admin: full profile, balances, KYC, recent ledger entries and withdrawals of one user. */
  async adminUserDetail(userId: string) {
    const prisma = this.prisma as any;
    const user = await prisma.user.findUnique({
      where: { id: userId },
      select: {
        id: true,
        username: true,
        email: true,
        phone: true,
        fullName: true,
        role: true,
        status: true,
        gender: true,
        country: true,
        language: true,
        dateOfBirth: true,
        emailVerified: true,
        phoneVerified: true,
        twoFactorEnabled: true,
        createdAt: true,
        lastActiveAt: true,
        profile: { select: { displayName: true, avatarUrl: true, biography: true, location: true, isVerified: true } },
        wallet: { select: { balance: true } },
        diamondWallet: { select: { balance: true, pending: true, lifetimeEarned: true, lifetimeWithdrawn: true } },
        kycProfile: {
          select: {
            id: true,
            legalName: true,
            idType: true,
            idNumber: true,
            status: true,
            note: true,
            submittedAt: true,
            reviewedAt: true,
          },
        },
        _count: { select: { withdrawalRequests: true, posts: true, receivedReports: true, sentReports: true, coinPurchases: true } },
      },
    });
    if (!user) throw new NotFoundException('User not found');

    const [coinEntries, diamondEntries, withdrawals] = await Promise.all([
      prisma.ledgerEntry.findMany({
        where: { wallet: { userId } },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: 15,
        include: { actor: { select: { id: true, username: true, profile: { select: { displayName: true } } } } },
      }),
      prisma.diamondLedgerEntry.findMany({
        where: { userId },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: 15,
      }),
      prisma.withdrawalRequest.findMany({
        where: { userId },
        orderBy: [{ createdAt: 'desc' }],
        take: 10,
        select: {
          id: true,
          reference: true,
          diamonds: true,
          netDiamonds: true,
          payoutUsdCents: true,
          currency: true,
          method: true,
          status: true,
          payoutReference: true,
          adminNote: true,
          submittedAt: true,
          paidAt: true,
          createdAt: true,
        },
      }),
    ]);

    return {
      user: {
        id: user.id,
        username: user.username,
        email: user.email ?? null,
        phone: user.phone ?? null,
        fullName: user.fullName ?? null,
        displayName: user.profile?.displayName || user.fullName || user.username,
        avatarUrl: user.profile?.avatarUrl ?? null,
        biography: user.profile?.biography ?? null,
        location: user.profile?.location ?? null,
        profileVerified: !!user.profile?.isVerified,
        role: user.role,
        status: user.status,
        gender: user.gender ?? null,
        country: user.country ?? null,
        language: user.language ?? null,
        dateOfBirth: user.dateOfBirth ?? null,
        emailVerified: !!user.emailVerified,
        phoneVerified: !!user.phoneVerified,
        twoFactorEnabled: !!user.twoFactorEnabled,
        createdAt: user.createdAt,
        lastActiveAt: user.lastActiveAt ?? null,
        coinBalance: Number(user.wallet?.balance ?? 0),
        diamondBalance: Number(user.diamondWallet?.balance ?? 0),
        diamondPending: Number(user.diamondWallet?.pending ?? 0),
        lifetimeEarned: Number(user.diamondWallet?.lifetimeEarned ?? 0),
        lifetimeWithdrawn: Number(user.diamondWallet?.lifetimeWithdrawn ?? 0),
        kycStatus: user.kycProfile?.status ?? null,
        withdrawals: user._count?.withdrawalRequests ?? 0,
        posts: user._count?.posts ?? 0,
        reportsReceived: user._count?.receivedReports ?? 0,
        reportsSent: user._count?.sentReports ?? 0,
        purchases: user._count?.coinPurchases ?? 0,
      },
      kyc: user.kycProfile
        ? {
            id: user.kycProfile.id,
            legalName: user.kycProfile.legalName,
            idType: user.kycProfile.idType,
            idNumber: user.kycProfile.idNumber,
            status: user.kycProfile.status,
            note: user.kycProfile.note ?? null,
            submittedAt: user.kycProfile.submittedAt,
            reviewedAt: user.kycProfile.reviewedAt ?? null,
          }
        : null,
      recentCoinTransactions: (coinEntries ?? []).map((entry: any) => ({
        id: entry.id,
        type: entry.type,
        amount: Number(entry.amount),
        balanceAfter: Number(entry.balanceAfter),
        createdAt: entry.createdAt,
        reference: entry.providerRef ?? entry.id,
        actor: entry.actor
          ? {
              id: entry.actor.id,
              username: entry.actor.username,
              displayName: entry.actor.profile?.displayName || entry.actor.username,
            }
          : null,
      })),
      recentDiamondTransactions: (diamondEntries ?? []).map((entry: any) => shapeDiamondTransactionEntry(entry)),
      withdrawals: (withdrawals ?? []).map((w: any) => ({
        id: w.id,
        reference: w.reference,
        diamonds: w.diamonds,
        netDiamonds: w.netDiamonds,
        payoutUsdCents: w.payoutUsdCents,
        payoutUsdLabel: formatUsdCents(w.payoutUsdCents),
        currency: w.currency ?? 'USD',
        method: w.method,
        status: w.status,
        payoutReference: w.payoutReference ?? null,
        adminNote: w.adminNote ?? null,
        submittedAt: w.submittedAt,
        paidAt: w.paidAt ?? null,
        createdAt: w.createdAt ?? w.submittedAt,
      })),
    };
  }

  /** Admin: manually credit or debit coins/diamonds with a required reason and audit trail. */
  async adminAdjustUserBalance(userId: string, adminId: string, input: any) {
    const prisma = this.prisma as any;
    const body = input && typeof input === 'object' ? input : {};
    const currency = String(body.currency ?? '').trim().toUpperCase();
    if (!['COINS', 'DIAMONDS'].includes(currency)) {
      throw new BadRequestException('currency must be COINS or DIAMONDS');
    }
    const amount = Number(body.amount);
    if (!Number.isFinite(amount) || !Number.isInteger(amount) || amount === 0) {
      throw new BadRequestException('amount must be a non-zero whole number');
    }
    if (Math.abs(amount) > 100_000_000) {
      throw new BadRequestException('amount must be between -100,000,000 and 100,000,000');
    }
    const reason = typeof body.reason === 'string' ? body.reason.trim() : '';
    if (reason.length < 2) throw new BadRequestException('A reason is required for manual balance adjustments');
    if (reason.length > 300) throw new BadRequestException('reason cannot be longer than 300 characters');

    const user = await prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, username: true, status: true },
    });
    if (!user) throw new NotFoundException('User not found');
    if (user.status === 'DELETED') throw new BadRequestException('Cannot adjust a deleted account');

    const key = `admin-adjust:${currency.toLowerCase()}:${randomUUID()}`;
    const result = await prisma.$transaction(async (tx: any) => {
      if (currency === 'COINS') {
        let wallet = await tx.wallet.findUnique({ where: { userId } });
        if (!wallet) wallet = await tx.wallet.create({ data: { userId, balance: 0n } });
        const before = Number(wallet.balance ?? 0n);
        const after = before + amount;
        if (after < 0) {
          throw new BadRequestException(`Insufficient coin balance (${before} coins) for this deduction`);
        }
        await tx.wallet.update({ where: { id: wallet.id }, data: { balance: BigInt(after) } });
        const ledger = await tx.ledgerEntry.create({
          data: {
            walletId: wallet.id,
            actorId: adminId,
            type: 'ADJUSTMENT',
            amount: BigInt(amount),
            balanceAfter: BigInt(after),
            providerRef: `admin:${adminId}`,
            idempotencyKey: key,
          },
        });
        return { balanceBefore: before, balanceAfter: after, ledgerId: ledger.id };
      }
      const wallet = await this.ensureDiamondWallet(userId, tx);
      const before = Number(wallet.balance ?? 0n);
      const after = before + amount;
      if (after < 0) {
        throw new BadRequestException(`Insufficient diamond balance (${before} diamonds) for this deduction`);
      }
      const pendingAfter = Number(wallet.pending ?? 0n);
      await tx.diamondWallet.update({ where: { id: wallet.id }, data: { balance: BigInt(after) } });
      const entry = await tx.diamondLedgerEntry.create({
        data: {
          diamondWalletId: wallet.id,
          userId,
          type: 'ADJUSTMENT',
          amount: BigInt(amount),
          balanceAfter: BigInt(after),
          pendingAfter: BigInt(pendingAfter),
          sourceType: 'ADMIN',
          sourceId: adminId,
          description: reason,
          idempotencyKey: key,
        },
      });
      return { balanceBefore: before, balanceAfter: after, ledgerId: entry.id };
    });

    await this.audit(adminId, currency === 'COINS' ? 'COINS_ADJUSTED' : 'DIAMONDS_ADJUSTED', 'User', userId, {
      amount,
      reason,
      balanceBefore: result.balanceBefore,
      balanceAfter: result.balanceAfter,
      ledgerId: result.ledgerId,
    });
    if (currency === 'COINS') this.notifyCoinBalance(userId, result.balanceAfter);
    else this.notifyDiamondBalance(userId, result.balanceAfter);

    const [walletRow, diamondRow] = await Promise.all([
      prisma.wallet.findUnique({ where: { userId }, select: { balance: true } }),
      prisma.diamondWallet.findUnique({ where: { userId }, select: { balance: true, pending: true } }),
    ]);
    return {
      adjustment: {
        id: result.ledgerId,
        currency,
        amount,
        reason,
        balanceBefore: result.balanceBefore,
        balanceAfter: result.balanceAfter,
      },
      user: {
        id: user.id,
        username: user.username,
        coinBalance: Number(walletRow?.balance ?? 0),
        diamondBalance: Number(diamondRow?.balance ?? 0),
        diamondPending: Number(diamondRow?.pending ?? 0),
      },
    };
  }

  /** Admin: suspend, ban or reactivate a user account. */
  async adminUpdateUserStatus(userId: string, adminId: string, input: any) {
    const prisma = this.prisma as any;
    const body = input && typeof input === 'object' ? input : {};
    const status = String(body.status ?? '').trim().toUpperCase();
    const allowed = ['ACTIVE', 'SUSPENDED', 'BANNED'];
    if (!allowed.includes(status)) throw new BadRequestException(`status must be one of ${allowed.join(', ')}`);
    if (userId === adminId) {
      throw new BadRequestException('You cannot change the status of your own admin account');
    }
    const reason = typeof body.reason === 'string' ? body.reason.trim() : '';
    if (status !== 'ACTIVE' && reason.length < 2) {
      throw new BadRequestException('A reason is required to suspend or ban an account');
    }
    if (reason.length > 300) throw new BadRequestException('reason cannot be longer than 300 characters');

    const user = await prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, username: true, status: true },
    });
    if (!user) throw new NotFoundException('User not found');
    if (user.status === 'DELETED') throw new BadRequestException('Deleted accounts cannot be changed');
    if (user.status === status) {
      return { alreadyProcessed: true, user: { id: user.id, username: user.username, status } };
    }

    const updated = await prisma.user.update({
      where: { id: userId },
      data: { status },
      select: { id: true, username: true, status: true },
    });
    if (status !== 'ACTIVE' && prisma.refreshToken?.deleteMany) {
      await prisma.refreshToken.deleteMany({ where: { userId } }).catch(() => undefined);
    }
    await this.audit(adminId, 'USER_STATUS_UPDATED', 'User', userId, {
      from: user.status,
      to: status,
      reason: reason || null,
    });
    return { alreadyProcessed: false, user: updated, previousStatus: user.status };
  }

  /** Admin: promote a user to admin or demote an admin (never the last active admin). */
  async adminUpdateUserRole(userId: string, adminId: string, input: any) {
    const prisma = this.prisma as any;
    const body = input && typeof input === 'object' ? input : {};
    const role = String(body.role ?? '').trim().toUpperCase();
    if (!['USER', 'ADMIN'].includes(role)) throw new BadRequestException('role must be USER or ADMIN');
    if (userId === adminId) throw new BadRequestException('You cannot change your own admin role');

    const user = await prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, username: true, role: true, status: true },
    });
    if (!user) throw new NotFoundException('User not found');
    if (user.status === 'DELETED') throw new BadRequestException('Deleted accounts cannot be changed');
    if (user.role === role) {
      return { alreadyProcessed: true, user: { id: user.id, username: user.username, role } };
    }
    if (role === 'USER' && user.role === 'ADMIN') {
      const remaining = await prisma.user.count({
        where: { role: 'ADMIN', status: 'ACTIVE', id: { not: userId } },
      });
      if (!remaining) throw new BadRequestException('At least one active admin is required');
    }
    const updated = await prisma.user.update({
      where: { id: userId },
      data: { role },
      select: { id: true, username: true, role: true },
    });
    await this.audit(adminId, 'USER_ROLE_UPDATED', 'User', userId, { from: user.role, to: role });
    return { alreadyProcessed: false, user: updated, previousRole: user.role };
  }

  /** Admin: moderation queue of user/post/message reports. */
  async adminListReports(query: { status?: unknown; take?: unknown; skip?: unknown } = {}) {
    const prisma = this.prisma as any;
    const rawStatus = typeof query?.status === 'string' ? query.status.trim().toUpperCase() : 'OPEN';
    const status = ['OPEN', 'RESOLVED', 'DISMISSED', 'ALL'].includes(rawStatus) ? rawStatus : 'OPEN';
    const { take, skip } = parsePaging(query ?? {}, 30);
    const where = status === 'ALL' ? {} : { status };
    const [rows, total, grouped] = await Promise.all([
      prisma.report.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take,
        skip,
        include: {
          reporter: { select: this.adminUserIdSelect() },
          reportedUser: {
            select: {
              id: true,
              username: true,
              status: true,
              profile: { select: { displayName: true, avatarUrl: true } },
            },
          },
          post: { select: { id: true, text: true, createdAt: true, authorId: true } },
        },
      }),
      prisma.report.count({ where }),
      prisma.report.groupBy({ by: ['status'], _count: { _all: true } }),
    ]);
    const counts: Record<string, number> = { OPEN: 0, RESOLVED: 0, DISMISSED: 0 };
    for (const group of grouped ?? []) counts[group.status] = group._count?._all ?? 0;
    counts.ALL = counts.OPEN + counts.RESOLVED + counts.DISMISSED;
    return {
      status,
      take,
      skip,
      total,
      hasMore: skip + rows.length < total,
      counts,
      statuses: ['ALL', 'OPEN', 'RESOLVED', 'DISMISSED'],
      items: rows.map((row: any) => ({
        id: row.id,
        reason: row.reason,
        details: row.details ?? null,
        status: row.status,
        createdAt: row.createdAt,
        conversationId: row.conversationId ?? null,
        messageId: row.messageId ?? null,
        postId: row.postId ?? null,
        reporter: row.reporter
          ? {
              id: row.reporter.id,
              username: row.reporter.username,
              displayName: row.reporter.profile?.displayName || row.reporter.username,
              avatarUrl: row.reporter.profile?.avatarUrl ?? null,
            }
          : null,
        reportedUser: row.reportedUser
          ? {
              id: row.reportedUser.id,
              username: row.reportedUser.username,
              displayName: row.reportedUser.profile?.displayName || row.reportedUser.username,
              avatarUrl: row.reportedUser.profile?.avatarUrl ?? null,
              status: row.reportedUser.status,
            }
          : null,
        post: row.post
          ? {
              id: row.post.id,
              text: row.post.text,
              createdAt: row.post.createdAt,
              authorId: row.post.authorId,
            }
          : null,
      })),
    };
  }

  /** Admin: dismiss a report, warn, remove the reported post, or suspend/ban the user. */
  async adminResolveReport(reportId: string, adminId: string, input: any) {
    const prisma = this.prisma as any;
    const body = input && typeof input === 'object' ? input : {};
    const action = String(body.action ?? '').trim().toUpperCase();
    const actions = ['DISMISS', 'WARN', 'REMOVE_POST', 'SUSPEND_USER', 'BAN_USER'];
    if (!actions.includes(action)) throw new BadRequestException(`action must be one of ${actions.join(', ')}`);
    const note = typeof body.note === 'string' ? body.note.trim() : '';
    if (note.length > 300) throw new BadRequestException('note cannot be longer than 300 characters');

    const report = await prisma.report.findUnique({
      where: { id: reportId },
      include: { reportedUser: { select: { id: true, username: true, status: true } } },
    });
    if (!report) throw new NotFoundException('Report not found');
    if (report.status !== 'OPEN') {
      return { alreadyProcessed: true, action: null, report: { id: report.id, status: report.status } };
    }
    if ((action === 'SUSPEND_USER' || action === 'BAN_USER') && !report.reportedUser) {
      throw new BadRequestException('This report has no reported user');
    }
    if (
      (action === 'SUSPEND_USER' || action === 'BAN_USER') &&
      report.reportedUser?.id === adminId
    ) {
      throw new BadRequestException('You cannot action your own admin account');
    }
    if (action === 'REMOVE_POST' && !report.postId) {
      throw new BadRequestException('This report is not linked to a post');
    }

    if (action === 'REMOVE_POST') {
      const post = await prisma.post.findUnique({
        where: { id: report.postId },
        select: { id: true, authorId: true },
      });
      if (post) {
        // Deleting the post cascades its reports, so audit the outcome here.
        await prisma.post.delete({ where: { id: post.id } });
        await this.audit(adminId, 'REPORT_REMOVE_POST', 'Report', reportId, {
          note: note || null,
          postId: post.id,
          authorId: post.authorId,
          reportedUserId: report.reportedUser?.id ?? null,
          reason: report.reason,
        });
        return {
          alreadyProcessed: false,
          action,
          removedPostId: post.id,
          report: { id: report.id, status: 'RESOLVED' },
        };
      }
    }

    if (action === 'SUSPEND_USER' || action === 'BAN_USER') {
      const targetStatus = action === 'BAN_USER' ? 'BANNED' : 'SUSPENDED';
      if (report.reportedUser.status !== 'DELETED') {
        await prisma.user.update({
          where: { id: report.reportedUser.id },
          data: { status: targetStatus },
        });
        if (prisma.refreshToken?.deleteMany) {
          await prisma.refreshToken.deleteMany({ where: { userId: report.reportedUser.id } }).catch(() => undefined);
        }
      }
    }

    const finalStatus = action === 'DISMISS' ? 'DISMISSED' : 'RESOLVED';
    const updated = await prisma.report.update({ where: { id: reportId }, data: { status: finalStatus } });
    await this.audit(adminId, `REPORT_${action}`, 'Report', reportId, {
      note: note || null,
      reportedUserId: report.reportedUser?.id ?? null,
      postId: report.postId ?? null,
      reason: report.reason,
    });
    return {
      alreadyProcessed: false,
      action,
      report: { id: updated.id, status: updated.status },
    };
  }

  /** Admin: help & support ticket queue. */
  async adminListSupportTickets(query: { status?: unknown; take?: unknown; skip?: unknown } = {}) {
    const prisma = this.prisma as any;
    const rawStatus = typeof query?.status === 'string' ? query.status.trim().toUpperCase() : 'ALL';
    const statuses = ['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED'];
    const status = rawStatus === 'ALL' || statuses.includes(rawStatus) ? rawStatus : 'ALL';
    const { take, skip } = parsePaging(query ?? {}, 30);
    const where = status === 'ALL' ? {} : { status };
    const [rows, total, grouped] = await Promise.all([
      prisma.supportTicket.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take,
        skip,
        include: { user: { select: this.adminUserIdSelect() } },
      }),
      prisma.supportTicket.count({ where }),
      prisma.supportTicket.groupBy({ by: ['status'], _count: { _all: true } }),
    ]);
    const counts: Record<string, number> = { OPEN: 0, IN_PROGRESS: 0, RESOLVED: 0, CLOSED: 0 };
    for (const group of grouped ?? []) counts[group.status] = group._count?._all ?? 0;
    counts.ALL = counts.OPEN + counts.IN_PROGRESS + counts.RESOLVED + counts.CLOSED;
    return {
      status,
      take,
      skip,
      total,
      hasMore: skip + rows.length < total,
      counts,
      statuses: ['ALL', ...statuses],
      items: rows.map((row: any) => ({
        id: row.id,
        type: row.type,
        subject: row.subject,
        message: row.message,
        status: row.status,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
        user: row.user
          ? {
              id: row.user.id,
              username: row.user.username,
              email: row.user.email ?? null,
              displayName: row.user.profile?.displayName || row.user.username,
              avatarUrl: row.user.profile?.avatarUrl ?? null,
            }
          : null,
      })),
    };
  }

  /** Admin: move a support ticket through its workflow. */
  async adminUpdateSupportTicket(ticketId: string, adminId: string, input: any) {
    const prisma = this.prisma as any;
    const body = input && typeof input === 'object' ? input : {};
    const status = String(body.status ?? '').trim().toUpperCase();
    const allowed = ['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED'];
    if (!allowed.includes(status)) throw new BadRequestException(`status must be one of ${allowed.join(', ')}`);
    const ticket = await prisma.supportTicket.findUnique({
      where: { id: ticketId },
      select: { id: true, status: true, subject: true, userId: true },
    });
    if (!ticket) throw new NotFoundException('Support ticket not found');
    if (ticket.status === status) {
      return { alreadyProcessed: true, ticket: { id: ticket.id, status } };
    }
    const updated = await prisma.supportTicket.update({
      where: { id: ticketId },
      data: { status },
      select: { id: true, status: true, updatedAt: true },
    });
    await this.audit(adminId, 'SUPPORT_TICKET_UPDATED', 'SupportTicket', ticketId, {
      from: ticket.status,
      to: status,
      subject: ticket.subject,
      userId: ticket.userId,
    });
    return {
      alreadyProcessed: false,
      ticket: { id: updated.id, status: updated.status, updatedAt: updated.updatedAt ?? null },
      previousStatus: ticket.status,
    };
  }

  /** Admin: global coin or diamond ledger with type and user search. */
  async adminListTransactions(
    query: { currency?: unknown; type?: unknown; q?: unknown; take?: unknown; skip?: unknown } = {},
  ) {
    const prisma = this.prisma as any;
    const rawCurrency = typeof query?.currency === 'string' ? query.currency.trim().toUpperCase() : 'COINS';
    const currency = rawCurrency === 'DIAMONDS' ? 'DIAMONDS' : 'COINS';
    const { take, skip } = parsePaging(query ?? {}, 30);
    const q = typeof query?.q === 'string' ? query.q.trim() : '';

    if (currency === 'DIAMONDS') {
      const types = ['ALL', 'EARNING', 'GIFT_EARNING', 'WITHDRAWAL', 'WITHDRAWAL_REFUND', 'ADJUSTMENT'];
      const rawType = typeof query?.type === 'string' ? query.type.trim().toUpperCase() : 'ALL';
      const type = types.includes(rawType) ? rawType : 'ALL';
      const where: any = {};
      if (type !== 'ALL') where.type = type;
      if (q) {
        where.user = {
          OR: [
            { username: { contains: q, mode: 'insensitive' } },
            { email: { contains: q, mode: 'insensitive' } },
          ],
        };
      }
      const [rows, total] = await Promise.all([
        prisma.diamondLedgerEntry.findMany({
          where,
          orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
          take,
          skip,
          include: { user: { select: this.adminUserIdSelect() } },
        }),
        prisma.diamondLedgerEntry.count({ where }),
      ]);
      return {
        currency,
        type,
        types,
        q,
        take,
        skip,
        total,
        hasMore: skip + rows.length < total,
        items: rows.map((row: any) => ({
          id: row.id,
          currency: 'DIAMONDS',
          type: row.type,
          direction: Number(row.amount) >= 0 ? 'credit' : 'debit',
          amount: Number(row.amount),
          balanceAfter: Number(row.balanceAfter),
          pendingAfter: Number(row.pendingAfter ?? 0),
          createdAt: row.createdAt,
          reference: row.sourceId ?? row.id,
          description: row.description ?? null,
          sourceType: row.sourceType ?? null,
          actor: null,
          user: this.shapeAdminUserRef(row.user),
        })),
      };
    }

    const types = [
      'ALL',
      'COIN_PURCHASE',
      'GIFT_SENT',
      'GIFT_RECEIVED',
      'CALL_CHARGE',
      'CHAT_CHARGE',
      'REWARD',
      'REFUND',
      'WITHDRAWAL',
      'SUBSCRIPTION',
      'ADJUSTMENT',
    ];
    const rawType = typeof query?.type === 'string' ? query.type.trim().toUpperCase() : 'ALL';
    const type = types.includes(rawType) ? rawType : 'ALL';
    const where: any = {};
    if (type !== 'ALL') where.type = type;
    if (q) {
      where.wallet = {
        user: {
          OR: [
            { username: { contains: q, mode: 'insensitive' } },
            { email: { contains: q, mode: 'insensitive' } },
          ],
        },
      };
    }
    const [rows, total] = await Promise.all([
      prisma.ledgerEntry.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take,
        skip,
        include: {
          wallet: { select: { userId: true, user: { select: this.adminUserIdSelect() } } },
          actor: { select: { id: true, username: true, profile: { select: { displayName: true } } } },
        },
      }),
      prisma.ledgerEntry.count({ where }),
    ]);
    return {
      currency,
      type,
      types,
      q,
      take,
      skip,
      total,
      hasMore: skip + rows.length < total,
      items: rows.map((row: any) => ({
        id: row.id,
        currency: 'COINS',
        type: row.type,
        direction: Number(row.amount) >= 0 ? 'credit' : 'debit',
        amount: Number(row.amount),
        balanceAfter: Number(row.balanceAfter),
        pendingAfter: 0,
        createdAt: row.createdAt,
        reference: row.providerRef ?? row.id,
        description: null,
        sourceType: null,
        actor: row.actor
          ? {
              id: row.actor.id,
              username: row.actor.username,
              displayName: row.actor.profile?.displayName || row.actor.username,
            }
          : null,
        user: this.shapeAdminUserRef(row.wallet?.user),
      })),
    };
  }

  /** Admin: coin purchase history (real provider statuses only). */
  async adminListPurchases(query: { status?: unknown; take?: unknown; skip?: unknown } = {}) {
    const prisma = this.prisma as any;
    const rawStatus = typeof query?.status === 'string' ? query.status.trim().toUpperCase() : 'ALL';
    const statuses = ['ALL', 'PENDING', 'PAID', 'FAILED', 'CANCELLED', 'REFUNDED'];
    const status = statuses.includes(rawStatus) ? rawStatus : 'ALL';
    const { take, skip } = parsePaging(query ?? {}, 30);
    const where = status === 'ALL' ? {} : { status };
    const [rows, total] = await Promise.all([
      prisma.coinPurchase.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take,
        skip,
        include: { user: { select: this.adminUserIdSelect() } },
      }),
      prisma.coinPurchase.count({ where }),
    ]);
    return {
      status,
      take,
      skip,
      total,
      hasMore: skip + rows.length < total,
      items: rows.map((row: any) => ({
        id: row.id,
        reference: row.reference,
        packageId: row.packageId,
        packageName: row.packageName,
        coins: row.coins,
        bonusCoins: row.bonusCoins ?? 0,
        totalCoins: row.totalCoins,
        priceCents: row.priceCents,
        priceLabel: formatUsdCents(row.priceCents),
        currency: row.currency ?? 'USD',
        provider: row.provider,
        status: row.status,
        createdAt: row.createdAt,
        paidAt: row.paidAt ?? null,
        failureReason: row.failureReason ?? null,
        user: this.shapeAdminUserRef(row.user),
      })),
    };
  }

  /** Admin: daily revenue, spend, earnings, signups, payouts and reports for charts. */
  async adminAnalytics(query: { days?: unknown } = {}) {
    const prisma = this.prisma as any;
    const rawDays = Number(query?.days);
    const days = Number.isFinite(rawDays) ? Math.max(1, Math.min(Math.floor(rawDays), 90)) : 14;
    const since = new Date();
    since.setUTCHours(0, 0, 0, 0);
    since.setUTCDate(since.getUTCDate() - (days - 1));
    const dayKey = (value: any) => new Date(value).toISOString().slice(0, 10);
    const buckets = new Map<string, any>();
    for (let i = 0; i < days; i++) {
      const day = new Date(since);
      day.setUTCDate(since.getUTCDate() + i);
      buckets.set(dayKey(day), {
        date: dayKey(day),
        revenueCents: 0,
        purchases: 0,
        coinsSpent: 0,
        diamondsEarned: 0,
        newUsers: 0,
        newWomen: 0,
        payoutsCents: 0,
        payoutsDiamonds: 0,
        reports: 0,
      });
    }
    const safeRows = async (fn: () => Promise<any[]>): Promise<any[]> => {
      try {
        return (await fn()) ?? [];
      } catch {
        return [];
      }
    };
    const [spendRows, earnRows, purchaseRows, userRows, payoutRows, reportRows] = await Promise.all([
      safeRows(() =>
        prisma.ledgerEntry.findMany({
          where: { createdAt: { gte: since }, type: { in: ['CHAT_CHARGE', 'CALL_CHARGE', 'GIFT_SENT'] } },
          select: { createdAt: true, amount: true },
        }),
      ),
      safeRows(() =>
        prisma.diamondLedgerEntry.findMany({
          where: { createdAt: { gte: since }, type: { in: ['EARNING', 'GIFT_EARNING'] } },
          select: { createdAt: true, amount: true },
        }),
      ),
      safeRows(() =>
        prisma.coinPurchase.findMany({
          where: {
            status: 'PAID',
            OR: [{ paidAt: { gte: since } }, { paidAt: null, createdAt: { gte: since } }],
          },
          select: { paidAt: true, createdAt: true, priceCents: true },
        }),
      ),
      safeRows(() =>
        prisma.user.findMany({
          where: { createdAt: { gte: since } },
          select: { createdAt: true, gender: true },
        }),
      ),
      safeRows(() =>
        prisma.withdrawalRequest.findMany({
          where: {
            status: 'PAID',
            OR: [{ paidAt: { gte: since } }, { paidAt: null, reviewedAt: { gte: since } }],
          },
          select: { paidAt: true, reviewedAt: true, payoutUsdCents: true, diamonds: true },
        }),
      ),
      safeRows(() =>
        prisma.report.findMany({
          where: { createdAt: { gte: since } },
          select: { createdAt: true },
        }),
      ),
    ]);
    for (const row of spendRows) {
      const bucket = buckets.get(dayKey(row.createdAt));
      if (bucket) bucket.coinsSpent += Math.abs(Number(row.amount ?? 0));
    }
    for (const row of earnRows) {
      const bucket = buckets.get(dayKey(row.createdAt));
      if (bucket) bucket.diamondsEarned += Number(row.amount ?? 0);
    }
    for (const row of purchaseRows) {
      const bucket = buckets.get(dayKey(row.paidAt ?? row.createdAt));
      if (bucket) {
        bucket.revenueCents += Number(row.priceCents ?? 0);
        bucket.purchases += 1;
      }
    }
    for (const row of userRows) {
      const bucket = buckets.get(dayKey(row.createdAt));
      if (bucket) {
        bucket.newUsers += 1;
        if (normalizeGender(row.gender) === 'woman') bucket.newWomen += 1;
      }
    }
    for (const row of payoutRows) {
      const bucket = buckets.get(dayKey(row.paidAt ?? row.reviewedAt));
      if (bucket) {
        bucket.payoutsCents += Number(row.payoutUsdCents ?? 0);
        bucket.payoutsDiamonds += Number(row.diamonds ?? 0);
      }
    }
    for (const row of reportRows) {
      const bucket = buckets.get(dayKey(row.createdAt));
      if (bucket) bucket.reports += 1;
    }
    const list = Array.from(buckets.values());
    const totals = list.reduce(
      (acc, bucket) => {
        for (const key of [
          'revenueCents',
          'purchases',
          'coinsSpent',
          'diamondsEarned',
          'newUsers',
          'newWomen',
          'payoutsCents',
          'payoutsDiamonds',
          'reports',
        ]) {
          acc[key] += bucket[key];
        }
        return acc;
      },
      {
        revenueCents: 0,
        purchases: 0,
        coinsSpent: 0,
        diamondsEarned: 0,
        newUsers: 0,
        newWomen: 0,
        payoutsCents: 0,
        payoutsDiamonds: 0,
        reports: 0,
      },
    );
    return { days, since: since.toISOString(), generatedAt: new Date().toISOString(), buckets: list, totals };
  }

  /** Admin: send an in-app SYSTEM notification to active users (all, women or men). */
  async adminBroadcastNotification(adminId: string, input: any) {
    const prisma = this.prisma as any;
    const body = input && typeof input === 'object' ? input : {};
    const title = typeof body.title === 'string' ? body.title.trim() : '';
    const message = typeof body.body === 'string' ? body.body.trim() : '';
    const rawAudience = typeof body.audience === 'string' ? body.audience.trim().toUpperCase() : 'ALL';
    const audience = ['ALL', 'WOMEN', 'MEN'].includes(rawAudience) ? rawAudience : 'ALL';
    if (title.length < 2) throw new BadRequestException('title must be at least 2 characters');
    if (title.length > 120) throw new BadRequestException('title cannot be longer than 120 characters');
    if (message.length > 500) throw new BadRequestException('body cannot be longer than 500 characters');

    const where: any = { status: 'ACTIVE' };
    if (audience === 'WOMEN') where.gender = { equals: 'woman', mode: 'insensitive' };
    if (audience === 'MEN') where.gender = { equals: 'man', mode: 'insensitive' };
    const users = await prisma.user.findMany({ where, select: { id: true } });
    const ids = (users ?? []).map((u: any) => u.id).filter(Boolean);
    let sent = 0;
    for (let i = 0; i < ids.length; i += 500) {
      const chunk = ids.slice(i, i + 500);
      const result = await prisma.notification.createMany({
        data: chunk.map((userId: string) => ({ userId, type: 'SYSTEM', title, body: message || null })),
      });
      sent += Number(result?.count ?? chunk.length);
    }
    await this.audit(adminId, 'NOTIFICATION_BROADCAST', 'Notification', null, {
      title,
      body: message || null,
      audience,
      recipients: sent,
    });
    return { sent, audience, title };
  }
}

