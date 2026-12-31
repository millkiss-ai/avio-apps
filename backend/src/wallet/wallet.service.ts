import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { randomBytes } from 'crypto';
import { EconomyService } from '../economy/economy.service';
import { PrismaService } from '../prisma/prisma.service';
import { PaymentGatewaysService, StripeEvent } from './payment-gateways.service';
import {
  CALL_CHARGES_ENABLED,
  COIN_CURRENCY,
  COIN_PACKAGES,
  COIN_STORE_NOTE,
  CoinPackage,
  LAUNCH_COUNTRIES,
  PAYMENT_METHODS_NOTE,
  TRANSACTION_TYPES,
  UNPAID_PURCHASE_STATUSES,
  WALLET_REWARDS,
  WalletRewardDefinition,
  findCoinPackage,
  findWalletReward,
  formatUsdPrice,
  parseRewardProviderRef,
  publicCoinPackage,
  rewardNextAvailableAt,
  rewardPeriodKey,
  rewardProviderRef,
} from './wallet.constants';

const USER_SELECT = {
  id: true,
  username: true,
  fullName: true,
  profile: { select: { displayName: true, avatarUrl: true } },
} as const;

type WalletUser = Prisma.UserGetPayload<{ select: typeof USER_SELECT }>;

function shapeUser(user: WalletUser | null | undefined) {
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

function normalizeTransactionType(value: unknown): string {
  const raw = typeof value === 'string' ? value.trim().toUpperCase() : '';
  if (!raw) return 'ALL';
  if (!(TRANSACTION_TYPES as readonly string[]).includes(raw)) {
    throw new BadRequestException(
      `Transaction type must be one of ${TRANSACTION_TYPES.join(', ')}`,
    );
  }
  return raw;
}

function isUniqueConstraintError(error: unknown): boolean {
  return !!error && typeof error === 'object' && (error as { code?: unknown }).code === 'P2002';
}

function createPurchaseReference(now: Date = new Date()): string {
  const time = now.getTime().toString(36).toUpperCase();
  const random = randomBytes(4).toString('hex').toUpperCase();
  return `PL-${time}-${random}`;
}

function errorMessage(error: unknown): string {
  const anyError = error as any;
  const response = anyError?.getResponse?.();
  if (typeof response === 'string') return response;
  if (response && typeof response === 'object') {
    if (Array.isArray(response.message)) return response.message.join(', ');
    if (typeof response.message === 'string') return response.message;
  }
  if (typeof anyError?.message === 'string') return anyError.message;
  return 'Unknown error';
}

function shapePurchase(purchase: any, options: { includeCheckoutUrl?: boolean } = {}) {
  return {
    id: purchase.id,
    packageId: purchase.packageId,
    packageName: purchase.packageName,
    coins: purchase.coins,
    bonusCoins: purchase.bonusCoins,
    totalCoins: purchase.totalCoins,
    priceCents: purchase.priceCents,
    priceLabel: formatUsdPrice(purchase.priceCents),
    currency: purchase.currency,
    provider: purchase.provider,
    status: purchase.status,
    reference: purchase.reference,
    failureReason: purchase.failureReason ?? null,
    createdAt: purchase.createdAt,
    updatedAt: purchase.updatedAt,
    paidAt: purchase.paidAt ?? null,
    refundedAt: purchase.refundedAt ?? null,
    ...(options.includeCheckoutUrl && purchase.status === 'PENDING' && purchase.checkoutUrl
      ? { checkoutUrl: purchase.checkoutUrl }
      : {}),
  };
}

@Injectable()
export class WalletService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly gateways: PaymentGatewaysService,
    @Optional() private readonly economy?: EconomyService,
  ) {}

  // ---------------------------------------------------------------------------
  // Wallet & store
  // ---------------------------------------------------------------------------

  /**
   * Live coin packages come from the admin-configured table when the economy
   * module is present. Without it (isolated legacy unit tests) the historical
   * constant packages are used.
   */
  private async storePackages(): Promise<CoinPackage[]> {
    if (this.economy) {
      return this.economy.listStorePackages();
    }
    return COIN_PACKAGES.map((pkg) => ({ ...pkg }));
  }

  /** Billing feature flags + live rates exposed on wallet/store/dashboard payloads. */
  private featuresSnapshot(): Record<string, unknown> {
    if (!this.economy) return { callChargesEnabled: CALL_CHARGES_ENABLED };
    const s = this.economy.cachedSettings();
    return {
      callChargesEnabled: s.billingEnabled && s.callBillingEnabled,
      chatChargesEnabled: s.billingEnabled && s.chatBillingEnabled,
      chatRateCoins: s.chatRateCoins,
      voiceRateCoinsPerMinute: s.voiceRateCoinsPerMinute,
      videoRateCoinsPerMinute: s.videoRateCoinsPerMinute,
      diamondEarnBps: s.diamondEarnBps,
    };
  }

  private async ensureWallet(userId: string, client: any = this.prisma) {
    const existing = await client.wallet.findUnique({ where: { userId } });
    if (existing) return existing;
    const user = await client.user.findUnique({ where: { id: userId }, select: { id: true } });
    if (!user) throw new NotFoundException('Wallet not found');
    return client.wallet.create({ data: { userId, balance: 0n } });
  }

  async balance(userId: string) {
    const wallet = await this.ensureWallet(userId);
    return { balance: Number(wallet.balance) };
  }

  async packages() {
    const packages = await this.storePackages();
    return {
      packages: packages.map(publicCoinPackage),
      currency: COIN_CURRENCY,
      note: COIN_STORE_NOTE,
      launchCountries: LAUNCH_COUNTRIES,
      features: this.featuresSnapshot(),
    };
  }

  async paymentMethods() {
    return {
      ...this.gateways.paymentMethods(),
      features: this.featuresSnapshot(),
    };
  }

  async store(userId: string) {
    const wallet = await this.ensureWallet(userId);
    const methods = this.gateways.paymentMethods();
    const packages = await this.storePackages();
    return {
      balance: Number(wallet.balance),
      packages: packages.map(publicCoinPackage),
      currency: COIN_CURRENCY,
      note: COIN_STORE_NOTE,
      paymentMethodsNote: PAYMENT_METHODS_NOTE,
      methods: methods.methods,
      launchCountries: methods.launchCountries,
      features: this.featuresSnapshot(),
    };
  }

  async dashboard(userId: string) {
    const wallet = await this.ensureWallet(userId);
    const [rewards, recent] = await Promise.all([
      this.rewardItems(wallet),
      this.transactionsPage(wallet, { type: 'ALL', take: 5, skip: 0 }),
    ]);
    return {
      balance: Number(wallet.balance),
      walletUpdatedAt: wallet.updatedAt ?? null,
      rewards,
      recentTransactions: recent.items,
      recentTotal: recent.total,
      features: this.featuresSnapshot(),
    };
  }

  // ---------------------------------------------------------------------------
  // Rewards (real, ledger-backed)
  // ---------------------------------------------------------------------------

  private async rewardItems(wallet: any, now: Date = new Date()) {
    const entries = await this.prisma.ledgerEntry.findMany({
      where: { walletId: wallet.id, type: 'REWARD' },
      orderBy: { createdAt: 'desc' },
      take: 50,
    });
    const items = WALLET_REWARDS.map((definition) => {
      const period = rewardPeriodKey(definition.cadence, now);
      const currentRef = rewardProviderRef(definition.id, period);
      const current = entries.find((entry: any) => entry.providerRef === currentRef);
      const last = entries.find(
        (entry: any) =>
          typeof entry.providerRef === 'string' &&
          entry.providerRef.startsWith(`reward:${definition.id}:`),
      );
      const claimed = !!current;
      return {
        id: definition.id,
        title: definition.title,
        description: definition.description,
        coins: definition.coins,
        cadence: definition.cadence,
        period,
        status: claimed ? 'claimed' : 'available',
        claimed,
        claimable: !claimed,
        claimedAt: current?.createdAt ?? null,
        lastClaimedAt: last?.createdAt ?? null,
        nextAvailableAt: claimed ? rewardNextAvailableAt(definition.cadence, now) : null,
      };
    });
    return {
      items,
      availableCount: items.filter((item) => item.claimable).length,
      availableCoins: items
        .filter((item) => item.claimable)
        .reduce((sum, item) => sum + item.coins, 0),
    };
  }

  private shapeClaimedReward(
    definition: WalletRewardDefinition,
    balance: number,
    alreadyClaimed: boolean,
    entry: any,
    now: Date,
  ) {
    const period = rewardPeriodKey(definition.cadence, now);
    return {
      rewardId: definition.id,
      claimed: !alreadyClaimed,
      alreadyClaimed,
      coins: alreadyClaimed ? 0 : definition.coins,
      balance,
      reward: {
        id: definition.id,
        title: definition.title,
        description: definition.description,
        coins: definition.coins,
        cadence: definition.cadence,
        period,
        status: 'claimed',
        claimed: true,
        claimable: false,
        claimedAt: entry?.createdAt ?? now,
        lastClaimedAt: entry?.createdAt ?? now,
        nextAvailableAt: rewardNextAvailableAt(definition.cadence, now),
      },
    };
  }

  async claimReward(userId: string, rewardId: unknown) {
    const definition = findWalletReward(rewardId);
    if (!definition) throw new BadRequestException('Unknown wallet reward');
    const now = new Date();
    const period = rewardPeriodKey(definition.cadence, now);
    const providerRef = rewardProviderRef(definition.id, period);

    const wallet = await this.ensureWallet(userId);
    const existing = await this.prisma.ledgerEntry.findUnique({
      where: { idempotencyKey: providerRef },
    });
    if (existing) {
      return this.shapeClaimedReward(definition, Number(wallet.balance), true, existing, now);
    }

    try {
      const result = await this.prisma.$transaction(async (tx: any) => {
        const duplicate = await tx.ledgerEntry.findUnique({
          where: { idempotencyKey: providerRef },
        });
        if (duplicate) {
          const current = await tx.wallet.findUnique({ where: { userId } });
          return { alreadyClaimed: true, wallet: current ?? wallet, entry: duplicate };
        }
        const currentWallet = await this.ensureWallet(userId, tx);
        const balanceAfter = currentWallet.balance + BigInt(definition.coins);
        await tx.wallet.update({
          where: { id: currentWallet.id },
          data: { balance: balanceAfter },
        });
        const entry = await tx.ledgerEntry.create({
          data: {
            walletId: currentWallet.id,
            actorId: userId,
            type: 'REWARD',
            amount: BigInt(definition.coins),
            balanceAfter,
            providerRef,
            idempotencyKey: providerRef,
          },
        });
        return {
          alreadyClaimed: false,
          wallet: { ...currentWallet, balance: balanceAfter },
          entry,
        };
      });
      return this.shapeClaimedReward(
        definition,
        Number(result.wallet.balance),
        result.alreadyClaimed,
        result.entry,
        now,
      );
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const current = await this.ensureWallet(userId);
        const entry = await this.prisma.ledgerEntry.findUnique({
          where: { idempotencyKey: providerRef },
        });
        return this.shapeClaimedReward(definition, Number(current.balance), true, entry, now);
      }
      throw error;
    }
  }

  // ---------------------------------------------------------------------------
  // Transactions (Page 41): ledger entries + unpaid coin purchases
  // ---------------------------------------------------------------------------

  async transactions(userId: string, query: { type?: unknown; take?: unknown; skip?: unknown }) {
    const wallet = await this.ensureWallet(userId);
    return this.transactionsPage(wallet, query ?? {});
  }

  private async transactionsPage(wallet: any, query: { type?: unknown; take?: unknown; skip?: unknown }) {
    const type = normalizeTransactionType(query?.type);
    const take = parseTake(query?.take);
    const skip = parseSkip(query?.skip);
    const fetchLimit = skip + take;

    const ledgerWhere: any = { walletId: wallet.id };
    if (type !== 'ALL') {
      ledgerWhere.type = type === 'COIN_PURCHASE' ? 'COIN_PURCHASE' : type;
    }
    const includeUnpaid = type === 'ALL' || type === 'COIN_PURCHASE';
    const unpaidWhere: any = {
      userId: wallet.userId,
      status: { in: [...UNPAID_PURCHASE_STATUSES] },
    };

    const [entries, ledgerCount, unpaidPurchases, unpaidCount] = await Promise.all([
      this.prisma.ledgerEntry.findMany({
        where: ledgerWhere,
        include: { actor: { select: USER_SELECT } },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: fetchLimit,
        skip: 0,
      }),
      this.prisma.ledgerEntry.count({ where: ledgerWhere }),
      includeUnpaid
        ? this.prisma.coinPurchase.findMany({
            where: unpaidWhere,
            orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
            take: fetchLimit,
          })
        : Promise.resolve([]),
      includeUnpaid ? this.prisma.coinPurchase.count({ where: unpaidWhere }) : Promise.resolve(0),
    ]);

    const giftIds = entries
      .filter((entry: any) => entry.type === 'GIFT_SENT' || entry.type === 'GIFT_RECEIVED')
      .map((entry: any) => entry.providerRef)
      .filter((value: unknown): value is string => typeof value === 'string' && value.length > 0);
    const purchaseRefs = entries
      .filter(
        (entry: any) =>
          (entry.type === 'COIN_PURCHASE' || entry.type === 'REFUND') &&
          typeof entry.providerRef === 'string' &&
          entry.providerRef.length > 0,
      )
      .map((entry: any) => entry.providerRef as string);

    const [sends, purchases] = await Promise.all([
      giftIds.length
        ? this.prisma.giftSend.findMany({
            where: { id: { in: giftIds } },
            include: {
              sender: { select: USER_SELECT },
              recipient: { select: USER_SELECT },
            },
          })
        : Promise.resolve([]),
      purchaseRefs.length
        ? this.prisma.coinPurchase.findMany({
            where: { userId: wallet.userId, reference: { in: purchaseRefs } },
          })
        : Promise.resolve([]),
    ]);
    const sendById = new Map<string, any>(sends.map((send: any) => [send.id, send]));
    const purchaseByRef = new Map<string, any>(
      purchases.map((purchase: any) => [purchase.reference, purchase]),
    );

    const ledgerItems = entries.map((entry: any) => {
      const send = entry.providerRef ? sendById.get(entry.providerRef) : null;
      const purchase = entry.providerRef ? purchaseByRef.get(entry.providerRef) : null;
      const isGift = entry.type === 'GIFT_SENT' || entry.type === 'GIFT_RECEIVED';
      const isSent = entry.type === 'GIFT_SENT';
      const counterparty = isGift
        ? send
          ? shapeUser(isSent ? send.recipient : send.sender)
          : isSent
            ? null
            : shapeUser(entry.actor)
        : null;
      const rewardInfo =
        entry.type === 'REWARD' ? parseRewardProviderRef(entry.providerRef) : null;
      const rewardDefinition = rewardInfo ? findWalletReward(rewardInfo.id) : null;
      const purchaseStatus =
        purchase && (entry.type === 'COIN_PURCHASE' || entry.type === 'REFUND')
          ? purchase.status
          : null;
      const amount = Number(entry.amount);
      return {
        id: entry.id,
        source: 'ledger',
        type: entry.type,
        direction: amount >= 0 ? 'credit' : 'debit',
        amount,
        balanceAfter: Number(entry.balanceAfter),
        createdAt: entry.createdAt,
        providerRef: entry.providerRef ?? null,
        reference: purchase?.reference ?? entry.providerRef ?? entry.id,
        status: purchaseStatus ?? 'COMPLETED',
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
        purchase: purchase ? shapePurchase(purchase) : null,
        reward:
          entry.type === 'REWARD'
            ? {
                id: rewardInfo?.id ?? 'reward',
                title: rewardDefinition?.title ?? 'Coin reward',
                coins: amount,
                period: rewardInfo?.period ?? null,
              }
            : null,
        provider: purchase?.provider ?? null,
      };
    });

    const unpaidItems = unpaidPurchases.map((purchase: any) => ({
      id: `purchase:${purchase.id}`,
      source: 'purchase',
      type: 'COIN_PURCHASE',
      direction: 'credit',
      amount: purchase.totalCoins,
      balanceAfter: null,
      createdAt: purchase.createdAt,
      providerRef: null,
      reference: purchase.reference,
      status: purchase.status,
      counterparty: null,
      gift: null,
      purchase: shapePurchase(purchase, { includeCheckoutUrl: true }),
      reward: null,
      provider: purchase.provider,
    }));

    const combined = [...ledgerItems, ...unpaidItems].sort((a, b) => {
      const delta = new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime();
      if (delta !== 0) return delta;
      return String(b.id).localeCompare(String(a.id));
    });
    const items = combined.slice(skip, skip + take);
    const total = ledgerCount + unpaidCount;

    return {
      balance: Number(wallet.balance),
      type,
      take,
      skip,
      total,
      hasMore: skip + items.length < total,
      filters: [...TRANSACTION_TYPES],
      features: this.featuresSnapshot(),
      items,
    };
  }

  // ---------------------------------------------------------------------------
  // Coin purchases (Pages 40 & 42)
  // ---------------------------------------------------------------------------

  private async requirePackage(packageId: unknown): Promise<CoinPackage> {
    if (this.economy) {
      const id = typeof packageId === 'string' ? packageId.trim().toLowerCase() : '';
      const packages = await this.economy.listStorePackages();
      const found = packages.find((pkg) => pkg.id === id);
      if (!found) throw new BadRequestException('Unknown or inactive coin package');
      return found;
    }
    const pkg = findCoinPackage(packageId);
    if (!pkg) throw new BadRequestException('Unknown coin package');
    return pkg;
  }

  private async duplicatePurchaseResult(userId: string, existing: any) {
    if (existing.userId !== userId) {
      throw new ConflictException('This store purchase belongs to another account');
    }
    const wallet = await this.ensureWallet(userId);
    return {
      purchase: shapePurchase(existing),
      balance: Number(wallet.balance),
      alreadyProcessed: true,
    };
  }

  private async recordDirectPurchase(
    userId: string,
    pkg: CoinPackage,
    provider: 'GOOGLE_PLAY' | 'APP_STORE',
    providerRef: string,
  ) {
    try {
      const result = await this.prisma.$transaction(async (tx: any) => {
        const duplicate = await tx.coinPurchase.findUnique({ where: { providerRef } });
        if (duplicate) {
          if (duplicate.userId !== userId) {
            throw new ConflictException('This store purchase belongs to another account');
          }
          const wallet = await this.ensureWallet(userId, tx);
          return {
            purchase: duplicate,
            balance: Number(wallet.balance),
            alreadyProcessed: true,
          };
        }
        const wallet = await this.ensureWallet(userId, tx);
        const now = new Date();
        const balanceAfter = wallet.balance + BigInt(pkg.totalCoins);
        const purchase = await tx.coinPurchase.create({
          data: {
            userId,
            packageId: pkg.id,
            packageName: pkg.name,
            coins: pkg.coins,
            bonusCoins: pkg.bonusCoins,
            totalCoins: pkg.totalCoins,
            priceCents: pkg.priceCents,
            currency: pkg.currency,
            provider,
            status: 'PAID',
            reference: createPurchaseReference(now),
            providerRef,
            paidAt: now,
          },
        });
        await tx.wallet.update({
          where: { id: wallet.id },
          data: { balance: balanceAfter },
        });
        await tx.ledgerEntry.create({
          data: {
            walletId: wallet.id,
            actorId: userId,
            type: 'COIN_PURCHASE',
            amount: BigInt(pkg.totalCoins),
            balanceAfter,
            providerRef: purchase.reference,
            idempotencyKey: `purchase:${purchase.id}:paid`,
          },
        });
        return { purchase, balance: Number(balanceAfter), alreadyProcessed: false };
      });
      return {
        purchase: shapePurchase(result.purchase),
        balance: result.balance,
        alreadyProcessed: result.alreadyProcessed,
      };
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const existing = await this.prisma.coinPurchase.findUnique({ where: { providerRef } });
        if (existing) return this.duplicatePurchaseResult(userId, existing);
      }
      throw error;
    }
  }

  async createPurchase(userId: string, body: any) {
    const pkg = await this.requirePackage(body?.packageId);
    const provider = typeof body?.provider === 'string' ? body.provider.trim().toUpperCase() : '';
    if (provider === 'GOOGLE_PLAY') {
      return this.completeGooglePlayPurchase(userId, body);
    }
    if (provider === 'APP_STORE') {
      return this.completeAppStorePurchase(userId, body);
    }
    if (provider !== 'WEB_GATEWAY') {
      throw new BadRequestException('Provider must be WEB_GATEWAY, GOOGLE_PLAY, or APP_STORE');
    }

    // Fail fast with a real 503 before creating an order when Stripe is not configured.
    this.gateways.assertStripeReady();
    const wallet = await this.ensureWallet(userId);
    const now = new Date();
    const reference = createPurchaseReference(now);
    let purchase = await this.prisma.coinPurchase.create({
      data: {
        userId,
        packageId: pkg.id,
        packageName: pkg.name,
        coins: pkg.coins,
        bonusCoins: pkg.bonusCoins,
        totalCoins: pkg.totalCoins,
        priceCents: pkg.priceCents,
        currency: pkg.currency,
        provider: 'WEB_GATEWAY',
        status: 'PENDING',
        reference,
      },
    });
    try {
      const webBase = (process.env.WEB_APP_URL?.trim() || 'http://localhost:8080').replace(/\/+$/, '');
      const session = await this.gateways.createStripeCheckoutSession(purchase, {
        successUrl: `${webBase}/?wallet_checkout=success&purchase=${encodeURIComponent(reference)}`,
        cancelUrl: `${webBase}/?wallet_checkout=cancelled&purchase=${encodeURIComponent(reference)}`,
      });
      purchase = await this.prisma.coinPurchase.update({
        where: { id: purchase.id },
        data: { providerRef: session.id, checkoutUrl: session.url },
      });
      return {
        purchase: shapePurchase(purchase, { includeCheckoutUrl: true }),
        checkoutUrl: session.url,
        balance: Number(wallet.balance),
        alreadyProcessed: false,
      };
    } catch (error) {
      await this.prisma.coinPurchase
        .update({
          where: { id: purchase.id },
          data: { status: 'FAILED', failureReason: errorMessage(error).slice(0, 500) },
        })
        .catch(() => undefined);
      throw error;
    }
  }

  async completeGooglePlayPurchase(userId: string, body: any) {
    const pkg = await this.requirePackage(body?.packageId);
    const purchaseToken =
      typeof body?.purchaseToken === 'string' ? body.purchaseToken.trim() : '';
    if (!purchaseToken) {
      throw new BadRequestException('Google Play purchase token is required');
    }
    const productId =
      typeof body?.productId === 'string' && body.productId.trim()
        ? body.productId.trim()
        : pkg.productId;
    if (productId !== pkg.productId) {
      throw new BadRequestException('Google Play product id does not match the selected coin package');
    }
    this.gateways.assertGooglePlayReady();
    const providerRef = `google:${purchaseToken}`;
    const existing = await this.prisma.coinPurchase.findUnique({ where: { providerRef } });
    if (existing) return this.duplicatePurchaseResult(userId, existing);
    const verified = await this.gateways.verifyAndConsumeGooglePlayPurchase(pkg, purchaseToken);
    return this.recordDirectPurchase(
      userId,
      pkg,
      'GOOGLE_PLAY',
      verified.providerRef || providerRef,
    );
  }

  async completeAppStorePurchase(userId: string, body: any) {
    const pkg = await this.requirePackage(body?.packageId);
    this.gateways.assertAppleReady();
    const transactionId = this.gateways.resolveAppleTransactionId(
      body?.transactionId,
      body?.receipt,
    );
    const existing = await this.prisma.coinPurchase.findUnique({
      where: { providerRef: `apple:${transactionId}` },
    });
    if (existing) return this.duplicatePurchaseResult(userId, existing);
    const verified = await this.gateways.verifyAppleTransaction(pkg, transactionId);
    return this.recordDirectPurchase(userId, pkg, 'APP_STORE', verified.providerRef);
  }

  async getPurchase(userId: string, idOrReference: string) {
    const key = typeof idOrReference === 'string' ? idOrReference.trim() : '';
    if (!key) throw new BadRequestException('Purchase id is required');
    const purchase = await this.prisma.coinPurchase.findFirst({
      where: { userId, OR: [{ id: key }, { reference: key }] },
    });
    if (!purchase) throw new NotFoundException('Purchase not found');
    const wallet = await this.ensureWallet(userId);
    return {
      purchase: shapePurchase(purchase, { includeCheckoutUrl: true }),
      balance: Number(wallet.balance),
    };
  }

  // ---------------------------------------------------------------------------
  // Stripe webhook fulfillment (web purchases)
  // ---------------------------------------------------------------------------

  private async findStripePurchase(object: Record<string, any>): Promise<any | null> {
    const purchaseId =
      typeof object?.metadata?.purchaseId === 'string' ? object.metadata.purchaseId.trim() : '';
    if (purchaseId) {
      const byId = await this.prisma.coinPurchase.findUnique({ where: { id: purchaseId } });
      if (byId) return byId;
    }
    const reference =
      typeof object?.metadata?.reference === 'string'
        ? object.metadata.reference.trim()
        : typeof object?.client_reference_id === 'string'
          ? object.client_reference_id.trim()
          : '';
    if (reference) {
      const byReference = await this.prisma.coinPurchase.findFirst({ where: { reference } });
      if (byReference) return byReference;
    }
    if (typeof object?.id === 'string' && object.id.startsWith('cs_')) {
      return this.prisma.coinPurchase.findUnique({ where: { providerRef: object.id } });
    }
    return null;
  }

  private async markPurchasePaid(purchaseId: string) {
    try {
      return await this.prisma.$transaction(async (tx: any) => {
        const purchase = await tx.coinPurchase.findUnique({ where: { id: purchaseId } });
        if (!purchase) throw new NotFoundException('Purchase not found');
        if (purchase.status === 'PAID' || purchase.status === 'REFUNDED') {
          const wallet = await this.ensureWallet(purchase.userId, tx);
          return {
            purchaseId: purchase.id,
            reference: purchase.reference,
            status: purchase.status,
            alreadyProcessed: true,
            balance: Number(wallet.balance),
            creditedCoins: 0,
          };
        }
        const wallet = await this.ensureWallet(purchase.userId, tx);
        const now = new Date();
        const balanceAfter = wallet.balance + BigInt(purchase.totalCoins);
        await tx.wallet.update({
          where: { id: wallet.id },
          data: { balance: balanceAfter },
        });
        const entry = await tx.ledgerEntry.create({
          data: {
            walletId: wallet.id,
            actorId: purchase.userId,
            type: 'COIN_PURCHASE',
            amount: BigInt(purchase.totalCoins),
            balanceAfter,
            providerRef: purchase.reference,
            idempotencyKey: `purchase:${purchase.id}:paid`,
          },
        });
        const updated = await tx.coinPurchase.update({
          where: { id: purchase.id },
          data: { status: 'PAID', paidAt: now, failureReason: null },
        });
        return {
          purchaseId: updated.id,
          reference: updated.reference,
          status: updated.status,
          alreadyProcessed: false,
          balance: Number(balanceAfter),
          creditedCoins: updated.totalCoins,
          ledgerEntryId: entry.id,
        };
      });
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const purchase = await this.prisma.coinPurchase.findUnique({ where: { id: purchaseId } });
        const wallet = purchase ? await this.ensureWallet(purchase.userId) : null;
        return {
          purchaseId,
          reference: purchase?.reference ?? null,
          status: purchase?.status ?? 'PAID',
          alreadyProcessed: true,
          balance: wallet ? Number(wallet.balance) : 0,
          creditedCoins: 0,
        };
      }
      throw error;
    }
  }

  private async deactivateStripeSession(
    purchase: any,
    status: 'FAILED' | 'CANCELLED',
    reason: string,
  ) {
    if (purchase.status === 'PAID' || purchase.status === 'REFUNDED') {
      return {
        handled: true,
        alreadyProcessed: true,
        purchaseId: purchase.id,
        reference: purchase.reference,
        status: purchase.status,
      };
    }
    if (purchase.status !== 'PENDING') {
      return {
        handled: true,
        alreadyProcessed: true,
        purchaseId: purchase.id,
        reference: purchase.reference,
        status: purchase.status,
      };
    }
    const updated = await this.prisma.coinPurchase.update({
      where: { id: purchase.id },
      data: { status, failureReason: reason },
    });
    return {
      handled: true,
      alreadyProcessed: false,
      purchaseId: updated.id,
      reference: updated.reference,
      status: updated.status,
    };
  }

  private async refundPurchase(purchaseId: string) {
    try {
      return await this.prisma.$transaction(async (tx: any) => {
        const purchase = await tx.coinPurchase.findUnique({ where: { id: purchaseId } });
        if (!purchase) throw new NotFoundException('Purchase not found');
        if (purchase.status === 'REFUNDED') {
          const wallet = await this.ensureWallet(purchase.userId, tx);
          return {
            purchaseId: purchase.id,
            reference: purchase.reference,
            status: 'REFUNDED',
            alreadyProcessed: true,
            balance: Number(wallet.balance),
            reversedCoins: 0,
          };
        }
        const wallet = await this.ensureWallet(purchase.userId, tx);
        const now = new Date();
        const balanceAfter = wallet.balance - BigInt(purchase.totalCoins);
        await tx.wallet.update({
          where: { id: wallet.id },
          data: { balance: balanceAfter },
        });
        await tx.ledgerEntry.create({
          data: {
            walletId: wallet.id,
            actorId: purchase.userId,
            type: 'REFUND',
            amount: -BigInt(purchase.totalCoins),
            balanceAfter,
            providerRef: purchase.reference,
            idempotencyKey: `purchase:${purchase.id}:refund`,
          },
        });
        const updated = await tx.coinPurchase.update({
          where: { id: purchase.id },
          data: { status: 'REFUNDED', refundedAt: now },
        });
        return {
          purchaseId: updated.id,
          reference: updated.reference,
          status: 'REFUNDED',
          alreadyProcessed: false,
          balance: Number(balanceAfter),
          reversedCoins: updated.totalCoins,
        };
      });
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const purchase = await this.prisma.coinPurchase.findUnique({ where: { id: purchaseId } });
        const wallet = purchase ? await this.ensureWallet(purchase.userId) : null;
        return {
          purchaseId,
          reference: purchase?.reference ?? null,
          status: 'REFUNDED',
          alreadyProcessed: true,
          balance: wallet ? Number(wallet.balance) : 0,
          reversedCoins: 0,
        };
      }
      throw error;
    }
  }

  async handleStripeWebhook(rawBody: Buffer, signature: string) {
    const event: StripeEvent = this.gateways.verifyStripeWebhook(rawBody, signature);
    const base = { received: true, eventId: event.id ?? null, type: event.type };
    const object = event.data?.object ?? {};

    if (
      event.type === 'checkout.session.completed' ||
      event.type === 'checkout.session.async_payment_succeeded'
    ) {
      if (object.payment_status !== 'paid') {
        return { ...base, handled: false, reason: 'Checkout session is not paid yet.' };
      }
      const purchase = await this.findStripePurchase(object);
      if (!purchase) return { ...base, handled: false, reason: 'Unknown purchase.' };
      if (purchase.provider !== 'WEB_GATEWAY') {
        throw new BadRequestException('Stripe session does not belong to a web purchase.');
      }
      if (purchase.userId && purchase.providerRef && object.id && purchase.providerRef !== object.id) {
        throw new BadRequestException('Stripe session id does not match this purchase.');
      }
      if (typeof object.amount_total === 'number' && object.amount_total !== purchase.priceCents) {
        throw new BadRequestException('Stripe amount does not match the coin package price.');
      }
      if (
        typeof object.currency === 'string' &&
        object.currency.toLowerCase() !== String(purchase.currency).toLowerCase()
      ) {
        throw new BadRequestException('Stripe currency does not match the coin package currency.');
      }
      const result = await this.markPurchasePaid(purchase.id);
      return { ...base, handled: true, ...result };
    }

    if (event.type === 'checkout.session.async_payment_failed') {
      const purchase = await this.findStripePurchase(object);
      if (!purchase) return { ...base, handled: false, reason: 'Unknown purchase.' };
      const result = await this.deactivateStripeSession(
        purchase,
        'FAILED',
        'Stripe reported that the payment failed.',
      );
      return { ...base, ...result };
    }

    if (event.type === 'checkout.session.expired') {
      const purchase = await this.findStripePurchase(object);
      if (!purchase) return { ...base, handled: false, reason: 'Unknown purchase.' };
      const result = await this.deactivateStripeSession(
        purchase,
        'CANCELLED',
        'Stripe Checkout session expired before payment.',
      );
      return { ...base, ...result };
    }

    if (event.type === 'charge.refunded') {
      if (object.refunded !== true) {
        return {
          ...base,
          handled: false,
          reason: 'Partial refunds are not supported by the coin wallet.',
        };
      }
      const purchase = await this.findStripePurchase(object);
      if (!purchase) return { ...base, handled: false, reason: 'Unknown purchase.' };
      if (purchase.status === 'REFUNDED') {
        const wallet = await this.ensureWallet(purchase.userId);
        return {
          ...base,
          handled: true,
          alreadyProcessed: true,
          purchaseId: purchase.id,
          reference: purchase.reference,
          status: 'REFUNDED',
          balance: Number(wallet.balance),
          reversedCoins: 0,
        };
      }
      if (purchase.status !== 'PAID') {
        return { ...base, handled: false, reason: 'Only paid purchases can be refunded.' };
      }
      const result = await this.refundPurchase(purchase.id);
      return { ...base, handled: true, ...result };
    }

    return { ...base, handled: false, reason: 'Event type is not handled.' };
  }

  // ---------------------------------------------------------------------------
  // Legacy generic provider webhook (kept for backwards compatibility)
  // ---------------------------------------------------------------------------

  async creditVerifiedPurchase(body: {
    userId: string;
    amount: number;
    providerRef: string;
    idempotencyKey: string;
  }) {
    if (!Number.isSafeInteger(body.amount) || body.amount <= 0) {
      throw new ConflictException('Invalid coin amount');
    }

    return this.prisma.$transaction(async (tx: any) => {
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


