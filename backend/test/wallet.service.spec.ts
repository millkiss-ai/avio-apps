import {
  BadGatewayException,
  BadRequestException,
  ConflictException,
  NotFoundException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { createHmac, generateKeyPairSync } from 'crypto';
import {
  CALL_CHARGES_ENABLED,
  COIN_PACKAGES,
  PAYMENT_METHODS,
  findCoinPackage,
  formatUsdPrice,
  isoWeekKey,
  publicCoinPackage,
  rewardNextAvailableAt,
  rewardPeriodKey,
} from '../src/wallet/wallet.constants';
import { PaymentGatewaysService } from '../src/wallet/payment-gateways.service';
import { WalletService } from '../src/wallet/wallet.service';

const ENV_KEYS = [
  'STRIPE_SECRET_KEY',
  'STRIPE_WEBHOOK_SECRET',
  'GOOGLE_PLAY_PACKAGE_NAME',
  'GOOGLE_PLAY_SERVICE_ACCOUNT_JSON',
  'APPLE_BUNDLE_ID',
  'APPLE_ISSUER_ID',
  'APPLE_KEY_ID',
  'APPLE_PRIVATE_KEY',
  'APPLE_IAP_ENVIRONMENT',
  'WEB_APP_URL',
] as const;

class UniqueError extends Error {
  code = 'P2002';
  constructor() {
    super('Unique constraint failed');
  }
}

function applyOrder(rows: any[], orderBy: any): any[] {
  const specs = Array.isArray(orderBy) ? orderBy : orderBy ? [orderBy] : [];
  return [...rows].sort((a, b) => {
    for (const spec of specs) {
      for (const [key, direction] of Object.entries(spec)) {
        const av = a[key] instanceof Date ? a[key].getTime() : a[key];
        const bv = b[key] instanceof Date ? b[key].getTime() : b[key];
        if (av === bv) continue;
        const cmp = av < bv ? -1 : 1;
        return direction === 'desc' ? -cmp : cmp;
      }
    }
    return 0;
  });
}

function matchesWhere(row: any, where: any): boolean {
  if (!where) return true;
  for (const [key, expected] of Object.entries(where)) {
    if (key === 'OR') {
      if (!(expected as any[]).some((part) => matchesWhere(row, part))) return false;
      continue;
    }
    if (key === 'AND') {
      if (!(expected as any[]).every((part) => matchesWhere(row, part))) return false;
      continue;
    }
    const actual = row[key];
    if (expected && typeof expected === 'object' && !(expected instanceof Date) && !(expected instanceof Array)) {
      const filter = expected as any;
      if ('in' in filter) {
        if (!filter.in.includes(actual)) return false;
        continue;
      }
      if ('not' in filter) {
        if (actual === filter.not) return false;
        continue;
      }
    }
    if (actual !== expected) return false;
  }
  return true;
}

function createMemoryPrisma() {
  const state = {
    users: new Map<string, any>(),
    wallets: new Map<string, any>(),
    ledgerEntries: [] as any[],
    purchases: [] as any[],
    gifts: [] as any[],
  };
  let seq = 1;
  let clock = Date.parse('2026-12-27T12:00:00.000Z');
  const nextId = (prefix: string) => `${prefix}_${seq++}`;
  const tick = () => new Date(clock++);

  const walletById = (id: string) => [...state.wallets.values()].find((w) => w.id === id) ?? null;
  const purchaseById = (id: string) => state.purchases.find((p) => p.id === id) ?? null;

  const prisma: any = {
    user: {
      findUnique: async ({ where }: any) => {
        if (where?.id) return state.users.get(where.id) ?? null;
        if (where?.username) {
          return [...state.users.values()].find((u) => u.username === where.username) ?? null;
        }
        return null;
      },
    },
    wallet: {
      findUnique: async ({ where }: any) => {
        if (where?.userId) return state.wallets.get(where.userId) ?? null;
        if (where?.id) return walletById(where.id);
        return null;
      },
      create: async ({ data }: any) => {
        if (state.wallets.has(data.userId)) throw new UniqueError();
        const wallet = {
          id: nextId('wallet'),
          userId: data.userId,
          balance: BigInt(data.balance ?? 0),
          updatedAt: tick(),
        };
        state.wallets.set(wallet.userId, wallet);
        return { ...wallet };
      },
      update: async ({ where, data }: any) => {
        const wallet = walletById(where.id);
        if (!wallet) throw new Error('Wallet not found');
        if (data.balance !== undefined) wallet.balance = BigInt(data.balance);
        wallet.updatedAt = tick();
        return { ...wallet };
      },
    },
    ledgerEntry: {
      findUnique: async ({ where }: any) => {
        let row: any = null;
        if (where?.idempotencyKey) {
          row = state.ledgerEntries.find((e) => e.idempotencyKey === where.idempotencyKey) ?? null;
        } else if (where?.id) {
          row = state.ledgerEntries.find((e) => e.id === where.id) ?? null;
        }
        return row ? { ...row } : null;
      },
      findMany: async ({ where, include, orderBy, take, skip }: any = {}) => {
        let rows = state.ledgerEntries.filter((row) => matchesWhere(row, where));
        rows = applyOrder(rows, orderBy);
        const start = skip ?? 0;
        const end = take ? start + take : undefined;
        return rows.slice(start, end).map((row) => ({
          ...row,
          ...(include?.actor ? { actor: state.users.get(row.actorId) ?? null } : {}),
        }));
      },
      count: async ({ where }: any = {}) =>
        state.ledgerEntries.filter((row) => matchesWhere(row, where)).length,
      create: async ({ data }: any) => {
        if (state.ledgerEntries.some((e) => e.idempotencyKey === data.idempotencyKey)) {
          throw new UniqueError();
        }
        const row = {
          id: nextId('ledger'),
          createdAt: tick(),
          actorId: null,
          providerRef: null,
          ...data,
          amount: BigInt(data.amount),
          balanceAfter: BigInt(data.balanceAfter),
        };
        state.ledgerEntries.push(row);
        return { ...row };
      },
    },
    coinPurchase: {
      findUnique: async ({ where }: any) => {
        let row: any = null;
        if (where?.id) row = purchaseById(where.id);
        else if (where?.providerRef !== undefined) {
          row = state.purchases.find((p) => p.providerRef === where.providerRef) ?? null;
        } else if (where?.reference !== undefined) {
          row = state.purchases.find((p) => p.reference === where.reference) ?? null;
        }
        return row ? { ...row } : null;
      },
      findFirst: async ({ where }: any) =>
        (() => {
          const row = state.purchases.find((p) => matchesWhere(p, where));
          return row ? { ...row } : null;
        })(),
      findMany: async ({ where, orderBy, take, skip }: any = {}) => {
        let rows = state.purchases.filter((row) => matchesWhere(row, where));
        rows = applyOrder(rows, orderBy);
        const start = skip ?? 0;
        const end = take ? start + take : undefined;
        return rows.slice(start, end).map((row) => ({ ...row }));
      },
      count: async ({ where }: any = {}) =>
        state.purchases.filter((row) => matchesWhere(row, where)).length,
      create: async ({ data }: any) => {
        if (state.purchases.some((p) => p.reference === data.reference)) throw new UniqueError();
        if (
          data.providerRef !== undefined &&
          data.providerRef !== null &&
          state.purchases.some((p) => p.providerRef === data.providerRef)
        ) {
          throw new UniqueError();
        }
        const now = tick();
        const row = {
          id: nextId('purchase'),
          bonusCoins: 0,
          currency: 'USD',
          status: 'PENDING',
          providerRef: null,
          checkoutUrl: null,
          failureReason: null,
          paidAt: null,
          refundedAt: null,
          ...data,
          createdAt: now,
          updatedAt: now,
        };
        state.purchases.push(row);
        return { ...row };
      },
      update: async ({ where, data }: any) => {
        const row = purchaseById(where.id);
        if (!row) throw new Error('Purchase not found');
        Object.assign(row, data, { updatedAt: tick() });
        return { ...row };
      },
    },
    giftSend: {
      findMany: async ({ where, include }: any = {}) => {
        const ids: string[] = where?.id?.in ?? [];
        return state.gifts
          .filter((gift) => ids.includes(gift.id))
          .map((gift) => ({
            ...gift,
            ...(include?.sender ? { sender: state.users.get(gift.senderId) ?? null } : {}),
            ...(include?.recipient ? { recipient: state.users.get(gift.recipientId) ?? null } : {}),
          }));
      },
    },
    $transaction: async (fn: any) => {
      const snapshot = structuredClone(state);
      try {
        return await fn(prisma);
      } catch (error) {
        for (const key of Object.keys(snapshot) as Array<keyof typeof state>) {
          (state as any)[key] = snapshot[key];
        }
        throw error;
      }
    },
  };

  const seedUser = (
    id: string,
    username: string,
    displayName: string,
    options: { balance?: number } = {},
  ) => {
    state.users.set(id, {
      id,
      username,
      fullName: displayName,
      profile: { displayName, avatarUrl: null },
    });
    if (options.balance !== undefined) {
      state.wallets.set(id, {
        id: `wallet_${id}`,
        userId: id,
        balance: BigInt(options.balance),
        updatedAt: tick(),
      });
    }
  };

  return { prisma, state, seedUser };
}

function createFakeGateways() {
  return {
    paymentMethods: jest.fn(() => ({
      methods: PAYMENT_METHODS.map((method) => ({
        ...method,
        configured: true,
        status: 'ready',
        reason: null,
        setupHint: null,
      })),
      launchCountries: [{ code: 'US', name: 'United States' }],
      note: 'Payment methods note',
    })),
    assertStripeReady: jest.fn(),
    assertGooglePlayReady: jest.fn(),
    assertAppleReady: jest.fn(),
    createStripeCheckoutSession: jest.fn(),
    verifyStripeWebhook: jest.fn(),
    verifyAndConsumeGooglePlayPurchase: jest.fn(),
    resolveAppleTransactionId: jest.fn((transactionId: unknown) => String(transactionId ?? 'tx-1')),
    verifyAppleTransaction: jest.fn(),
  };
}

function setupWallet(seed = true) {
  const memory = createMemoryPrisma();
  if (seed) {
    memory.seedUser('u1', 'nova', 'Nova', { balance: 250 });
    memory.seedUser('u2', 'kai', 'Kai', { balance: 100 });
  }
  const gateways = createFakeGateways();
  const service = new WalletService(memory.prisma, gateways as any);
  return { ...memory, gateways, service };
}

function stripeEvent(type: string, object: Record<string, any>, id = 'evt_1') {
  return { id, type, data: { object } };
}

describe('wallet constants and helpers', () => {
  it('defines four priced coin packages with exact coin quantities', () => {
    expect(COIN_PACKAGES.map((pkg) => pkg.id)).toEqual(['starter', 'standard', 'premium', 'vip']);
    expect(COIN_PACKAGES.map((pkg) => pkg.name)).toEqual([
      'Starter package',
      'Standard package',
      'Premium package',
      'VIP package',
    ]);
    expect(COIN_PACKAGES.map((pkg) => pkg.priceCents)).toEqual([99, 499, 999, 4999]);
    for (const pkg of COIN_PACKAGES) {
      expect(pkg.totalCoins).toBe(pkg.coins + pkg.bonusCoins);
      expect(pkg.coins).toBeGreaterThan(0);
      expect(pkg.productId).toMatch(/^pulse_coins_[a-z]+$/);
      expect(findCoinPackage(pkg.id.toUpperCase())).toBe(pkg);
      expect(publicCoinPackage(pkg).priceLabel).toBe(formatUsdPrice(pkg.priceCents));
    }
    expect(findCoinPackage('mega')).toBeNull();
    expect(findCoinPackage(42)).toBeNull();
    expect(formatUsdPrice(123456)).toBe('$1,234.56');
    expect(CALL_CHARGES_ENABLED).toBe(false);
  });

  it('computes UTC daily and ISO-week reward periods and next claim times', () => {
    const sunday = new Date('2026-12-27T12:00:00.000Z');
    expect(rewardPeriodKey('daily', sunday)).toBe('2026-12-27');
    expect(rewardPeriodKey('weekly', sunday)).toBe('2026-W52');
    expect(isoWeekKey(new Date('2026-12-31T23:59:59.000Z'))).toBe('2026-W53');
    expect(isoWeekKey(new Date('2027-01-01T00:00:00.000Z'))).toBe('2026-W53');
    expect(isoWeekKey(new Date('2027-01-04T00:00:00.000Z'))).toBe('2027-W01');
    expect(rewardNextAvailableAt('daily', sunday)).toBe('2026-12-28T00:00:00.000Z');
    expect(rewardNextAvailableAt('weekly', sunday)).toBe('2026-12-28T00:00:00.000Z');
    expect(rewardNextAvailableAt('weekly', new Date('2026-12-28T08:00:00.000Z'))).toBe(
      '2027-01-04T00:00:00.000Z',
    );
  });
});

describe('WalletService', () => {
  beforeEach(() => {
    jest.useFakeTimers().setSystemTime(new Date('2026-12-27T12:00:00.000Z'));
  });
  afterEach(() => {
    jest.useRealTimers();
  });

  it('returns the wallet dashboard with balance, real rewards and recent transactions', async () => {
    const { service, state } = setupWallet();
    state.ledgerEntries.push({
      id: 'legacy1',
      walletId: 'wallet_u1',
      actorId: 'u1',
      type: 'GIFT_RECEIVED',
      amount: 20n,
      balanceAfter: 250n,
      providerRef: null,
      idempotencyKey: 'gift:legacy:received',
      createdAt: new Date('2026-12-27T11:00:00.000Z'),
    });
    const result = await service.dashboard('u1');
    expect(result.balance).toBe(250);
    expect(result.rewards.availableCoins).toBe(60);
    expect(result.rewards.availableCount).toBe(2);
    expect(result.rewards.items.map((item: any) => item.id)).toEqual(['daily', 'weekly']);
    expect(result.rewards.items[0]).toMatchObject({
      status: 'available',
      claimable: true,
      coins: 10,
      nextAvailableAt: null,
    });
    expect(result.recentTransactions).toHaveLength(1);
    expect(result.recentTransactions[0]).toMatchObject({ type: 'GIFT_RECEIVED', amount: 20 });
    expect(result.features.callChargesEnabled).toBe(false);
  });

  it('creates a wallet on first access and returns the store catalog', async () => {
    const { service, state } = setupWallet(false);
    state.users.set('new', { id: 'new', username: 'new', fullName: 'New', profile: null });
    const store = await service.store('new');
    expect(store.balance).toBe(0);
    expect(store.packages).toHaveLength(4);
    expect(store.methods.map((m: any) => m.id)).toEqual(['google_play', 'app_store', 'web_gateway']);
    expect(state.wallets.get('new')?.balance).toBe(0n);
  });

  it('claims daily and weekly rewards once and credits the ledger', async () => {
    const { service, state } = setupWallet();
    const first = await service.claimReward('u1', 'daily');
    expect(first).toMatchObject({ rewardId: 'daily', claimed: true, alreadyClaimed: false, coins: 10, balance: 260 });
    expect(first.reward).toMatchObject({
      status: 'claimed',
      claimed: true,
      nextAvailableAt: '2026-12-28T00:00:00.000Z',
    });
    const rewardEntry = state.ledgerEntries.find((entry) => entry.type === 'REWARD');
    expect(rewardEntry).toMatchObject({
      type: 'REWARD',
      amount: 10n,
      balanceAfter: 260n,
      providerRef: 'reward:daily:2026-12-27',
      idempotencyKey: 'reward:daily:2026-12-27',
      actorId: 'u1',
    });

    const again = await service.claimReward('u1', 'daily');
    expect(again).toMatchObject({ claimed: false, alreadyClaimed: true, coins: 0, balance: 260 });
    expect(state.ledgerEntries.filter((entry) => entry.type === 'REWARD')).toHaveLength(1);
    expect(state.wallets.get('u1')?.balance).toBe(260n);

    const weekly = await service.claimReward('u1', 'weekly');
    expect(weekly).toMatchObject({ rewardId: 'weekly', claimed: true, coins: 50, balance: 310 });
    expect(weekly.reward.nextAvailableAt).toBe('2026-12-28T00:00:00.000Z');

    const dashboard = await service.dashboard('u1');
    expect(dashboard.rewards.availableCount).toBe(0);
    expect(dashboard.rewards.items.every((item: any) => item.status === 'claimed')).toBe(true);

    jest.setSystemTime(new Date('2026-12-28T00:05:00.000Z'));
    const nextDay = await service.dashboard('u1');
    expect(
      nextDay.rewards.items.find((item: any) => item.id === 'daily'),
    ).toMatchObject({ status: 'available', claimable: true });
    // Monday starts a new ISO week, so weekly becomes claimable while daily was not yet re-claimed.
    expect(
      nextDay.rewards.items.find((item: any) => item.id === 'weekly'),
    ).toMatchObject({ status: 'available', claimable: true });
    const dailyAgain = await service.claimReward('u1', 'daily');
    expect(dailyAgain).toMatchObject({ claimed: true, coins: 10, balance: 320 });
    const weeklyAgain = await service.claimReward('u1', 'weekly');
    expect(weeklyAgain).toMatchObject({ claimed: true, coins: 50, balance: 370 });
    await expect(service.claimReward('u1', 'birthday')).rejects.toBeInstanceOf(BadRequestException);
  });

  it('starts a Stripe Checkout purchase without crediting coins until the webhook confirms payment', async () => {
    const { service, gateways, state } = setupWallet();
    gateways.createStripeCheckoutSession.mockResolvedValue({
      id: 'cs_test_123',
      url: 'https://checkout.stripe.com/c/pay/cs_test_123',
    });

    const result = await service.createPurchase('u1', {
      packageId: 'standard',
      provider: 'WEB_GATEWAY',
    });

    expect(result.balance).toBe(250);
    expect((result as any).checkoutUrl).toBe('https://checkout.stripe.com/c/pay/cs_test_123');
    expect(result.purchase).toMatchObject({
      packageId: 'standard',
      packageName: 'Standard package',
      coins: 500,
      bonusCoins: 50,
      totalCoins: 550,
      priceCents: 499,
      priceLabel: '$4.99',
      provider: 'WEB_GATEWAY',
      status: 'PENDING',
      checkoutUrl: 'https://checkout.stripe.com/c/pay/cs_test_123',
    });
    expect(result.purchase.reference).toMatch(/^PL-[A-Z0-9]+-[A-F0-9]{8}$/);
    expect(state.purchases).toHaveLength(1);
    expect(state.ledgerEntries).toHaveLength(0);
    expect(state.wallets.get('u1')?.balance).toBe(250n);

    const [purchaseArg, urls] = gateways.createStripeCheckoutSession.mock.calls[0];
    expect(purchaseArg).toMatchObject({ priceCents: 499, totalCoins: 550 });
    expect(urls.successUrl).toContain(`purchase=${result.purchase.reference}`);
    expect(urls.cancelUrl).toContain('wallet_checkout=cancelled');
    expect(gateways.assertStripeReady).toHaveBeenCalled();
  });

  it('rejects unconfigured checkout without creating an order and records failed Stripe starts honestly', async () => {
    const { service, gateways, state } = setupWallet();
    gateways.assertStripeReady.mockImplementation(() => {
      throw new ServiceUnavailableException('Card & wallet checkout is not configured.');
    });
    await expect(
      service.createPurchase('u1', { packageId: 'starter', provider: 'WEB_GATEWAY' }),
    ).rejects.toBeInstanceOf(ServiceUnavailableException);
    expect(state.purchases).toHaveLength(0);

    gateways.assertStripeReady.mockImplementation(() => undefined);
    gateways.createStripeCheckoutSession.mockRejectedValue(
      new BadGatewayException('Stripe Checkout could not be started: Invalid API Key'),
    );
    await expect(
      service.createPurchase('u1', { packageId: 'starter', provider: 'WEB_GATEWAY' }),
    ).rejects.toThrow('Invalid API Key');
    expect(state.purchases).toHaveLength(1);
    expect(state.purchases[0]).toMatchObject({
      status: 'FAILED',
      failureReason: 'Stripe Checkout could not be started: Invalid API Key',
    });
    await expect(
      service.createPurchase('u1', { packageId: 'mega', provider: 'WEB_GATEWAY' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.createPurchase('u1', { packageId: 'starter', provider: 'PAYPAL' }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('fulfills a paid Stripe Checkout session exactly once and lists status/reference in transactions', async () => {
    const { service, gateways, state } = setupWallet();
    gateways.createStripeCheckoutSession.mockResolvedValue({
      id: 'cs_live_1',
      url: 'https://checkout.stripe.com/c/pay/cs_live_1',
    });
    const started = await service.createPurchase('u1', {
      packageId: 'premium',
      provider: 'WEB_GATEWAY',
    });
    const purchaseId = started.purchase.id;
    const reference = started.purchase.reference;

    gateways.verifyStripeWebhook.mockReturnValue(
      stripeEvent('checkout.session.completed', {
        id: 'cs_live_1',
        payment_status: 'paid',
        amount_total: 999,
        currency: 'usd',
        metadata: { purchaseId, reference },
      }),
    );
    const raw = Buffer.from(JSON.stringify({ id: 'evt' }));
    const fulfilled = await service.handleStripeWebhook(raw, 'sig');
    expect(gateways.verifyStripeWebhook).toHaveBeenCalledWith(raw, 'sig');
    expect(fulfilled).toMatchObject({
      received: true,
      handled: true,
      type: 'checkout.session.completed',
      status: 'PAID',
      reference,
      creditedCoins: 1380,
      balance: 1630,
      alreadyProcessed: false,
    });
    expect(state.wallets.get('u1')?.balance).toBe(1630n);
    expect(state.purchases.find((p) => p.id === purchaseId)).toMatchObject({
      status: 'PAID',
      reference,
    });
    const coinEntry = state.ledgerEntries.find((entry) => entry.type === 'COIN_PURCHASE');
    expect(coinEntry).toMatchObject({
      amount: 1380n,
      balanceAfter: 1630n,
      providerRef: reference,
      idempotencyKey: `purchase:${purchaseId}:paid`,
    });

    // Replayed webhook is idempotent.
    const replay = await service.handleStripeWebhook(raw, 'sig');
    expect(replay).toMatchObject({ handled: true, alreadyProcessed: true, status: 'PAID', balance: 1630 });
    expect(state.wallets.get('u1')?.balance).toBe(1630n);
    expect(state.ledgerEntries.filter((entry) => entry.type === 'COIN_PURCHASE')).toHaveLength(1);

    const tx = await service.transactions('u1', { type: 'COIN_PURCHASE' });
    expect(tx.total).toBe(1);
    expect(tx.items[0]).toMatchObject({
      type: 'COIN_PURCHASE',
      amount: 1380,
      balanceAfter: 1630,
      status: 'PAID',
      reference,
      source: 'ledger',
    });
    expect(tx.items[0].purchase).toMatchObject({
      packageName: 'Premium package',
      priceCents: 999,
      priceLabel: '$9.99',
      provider: 'WEB_GATEWAY',
      status: 'PAID',
      reference,
    });
  });

  it('shows pending and failed purchases with status/reference and never counts them as credited', async () => {
    const { service, gateways, state } = setupWallet();
    gateways.createStripeCheckoutSession.mockResolvedValueOnce({
      id: 'cs_pending',
      url: 'https://checkout.stripe.com/c/pay/cs_pending',
    });
    const pending = await service.createPurchase('u1', {
      packageId: 'starter',
      provider: 'WEB_GATEWAY',
    });
    gateways.createStripeCheckoutSession.mockRejectedValueOnce(
      new BadGatewayException('Stripe Checkout could not be started: card error'),
    );
    await expect(
      service.createPurchase('u1', { packageId: 'vip', provider: 'WEB_GATEWAY' }),
    ).rejects.toBeInstanceOf(BadGatewayException);

    const tx = await service.transactions('u1', { type: 'ALL' });
    expect(tx.total).toBe(2);
    const pendingRow = tx.items.find((item: any) => item.reference === pending.purchase.reference);
    const failedRow = tx.items.find((item: any) => item.status === 'FAILED');
    expect(pendingRow).toMatchObject({
      source: 'purchase',
      type: 'COIN_PURCHASE',
      amount: 100,
      balanceAfter: null,
      status: 'PENDING',
      reference: pending.purchase.reference,
      provider: 'WEB_GATEWAY',
    });
    expect(pendingRow?.purchase?.checkoutUrl).toBe('https://checkout.stripe.com/c/pay/cs_pending');
    expect(failedRow).toMatchObject({ status: 'FAILED', amount: 7800, balanceAfter: null });
    expect(failedRow?.purchase?.failureReason).toContain('card error');
    expect(state.wallets.get('u1')?.balance).toBe(250n);
  });

  it('rejects mismatched Stripe sessions and handles expiration, failure and full refunds', async () => {
    const { service, gateways, state } = setupWallet();
    gateways.createStripeCheckoutSession.mockResolvedValueOnce({
      id: 'cs_1',
      url: 'https://checkout.stripe.com/c/pay/cs_1',
    });
    const started = await service.createPurchase('u1', {
      packageId: 'standard',
      provider: 'WEB_GATEWAY',
    });
    const { id: purchaseId, reference } = started.purchase;

    gateways.verifyStripeWebhook.mockReturnValue(
      stripeEvent('checkout.session.completed', {
        id: 'cs_WRONG',
        payment_status: 'paid',
        amount_total: 499,
        currency: 'usd',
        metadata: { purchaseId, reference },
      }),
    );
    await expect(service.handleStripeWebhook(Buffer.from('{}'), 'sig')).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(state.wallets.get('u1')?.balance).toBe(250n);

    gateways.verifyStripeWebhook.mockReturnValue(
      stripeEvent('checkout.session.completed', {
        id: 'cs_1',
        payment_status: 'paid',
        amount_total: 1,
        currency: 'usd',
        metadata: { purchaseId, reference },
      }),
    );
    await expect(service.handleStripeWebhook(Buffer.from('{}'), 'sig')).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(state.wallets.get('u1')?.balance).toBe(250n);

    gateways.verifyStripeWebhook.mockReturnValue(
      stripeEvent('checkout.session.expired', { id: 'cs_1', metadata: { purchaseId, reference } }),
    );
    const expired = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(expired).toMatchObject({ handled: true, status: 'CANCELLED' });
    expect(state.purchases.find((p) => p.id === purchaseId)?.status).toBe('CANCELLED');

    // A genuine paid event still wins after the checkout was marked expired.
    gateways.verifyStripeWebhook.mockReturnValue(
      stripeEvent('checkout.session.completed', {
        id: 'cs_1',
        payment_status: 'paid',
        amount_total: 499,
        currency: 'usd',
        metadata: { purchaseId, reference },
      }),
    );
    await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(state.wallets.get('u1')?.balance).toBe(800n);

    // Partial refunds are not silently converted into coin deductions.
    gateways.verifyStripeWebhook.mockReturnValue(
      stripeEvent('charge.refunded', {
        id: 'ch_1',
        refunded: false,
        metadata: { purchaseId, reference },
      }),
    );
    const partial = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(partial).toMatchObject({ handled: false });
    expect(state.wallets.get('u1')?.balance).toBe(800n);

    gateways.verifyStripeWebhook.mockReturnValue(
      stripeEvent('charge.refunded', {
        id: 'ch_1',
        refunded: true,
        metadata: { purchaseId, reference },
      }),
    );
    const refunded = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(refunded).toMatchObject({
      handled: true,
      status: 'REFUNDED',
      reversedCoins: 550,
      balance: 250,
      alreadyProcessed: false,
    });
    expect(state.wallets.get('u1')?.balance).toBe(250n);
    expect(state.purchases.find((p) => p.id === purchaseId)?.status).toBe('REFUNDED');
    const refundEntry = state.ledgerEntries.find((entry) => entry.type === 'REFUND');
    expect(refundEntry).toMatchObject({
      amount: -550n,
      balanceAfter: 250n,
      providerRef: reference,
      idempotencyKey: `purchase:${purchaseId}:refund`,
    });

    const replay = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(replay).toMatchObject({ handled: true, alreadyProcessed: true, status: 'REFUNDED' });
    expect(state.wallets.get('u1')?.balance).toBe(250n);

    const all = await service.transactions('u1', { type: 'ALL' });
    expect(all.items.map((item: any) => item.type)).toEqual(['REFUND', 'COIN_PURCHASE']);
    const purchaseRow = all.items.find((item: any) => item.type === 'COIN_PURCHASE');
    expect(purchaseRow).toMatchObject({ status: 'REFUNDED', reference, amount: 550 });
    const refundRow = all.items.find((item: any) => item.type === 'REFUND');
    expect(refundRow).toMatchObject({
      amount: -550,
      direction: 'debit',
      status: 'REFUNDED',
      reference,
      balanceAfter: 250,
    });
  });

  it('verifies and credits Google Play purchases once, rejecting product mismatches and other accounts', async () => {
    const { service, gateways, state } = setupWallet();
    gateways.verifyAndConsumeGooglePlayPurchase.mockResolvedValue({
      providerRef: 'google:token-abc',
      orderId: 'GPA.123',
    });
    const result = await service.completeGooglePlayPurchase('u1', {
      packageId: 'starter',
      productId: 'pulse_coins_starter',
      purchaseToken: 'token-abc',
    });
    expect(result).toMatchObject({
      balance: 350,
      alreadyProcessed: false,
      purchase: {
        packageId: 'starter',
        provider: 'GOOGLE_PLAY',
        status: 'PAID',
        totalCoins: 100,
        priceCents: 99,
      },
    });
    expect(gateways.verifyAndConsumeGooglePlayPurchase).toHaveBeenCalledWith(
      expect.objectContaining({ id: 'starter', productId: 'pulse_coins_starter' }),
      'token-abc',
    );
    expect(state.wallets.get('u1')?.balance).toBe(350n);
    expect(state.ledgerEntries.find((entry) => entry.type === 'COIN_PURCHASE')).toMatchObject({
      amount: 100n,
      balanceAfter: 350n,
    });

    const replay = await service.completeGooglePlayPurchase('u1', {
      packageId: 'starter',
      purchaseToken: 'token-abc',
    });
    expect(replay).toMatchObject({ alreadyProcessed: true, balance: 350 });
    expect(gateways.verifyAndConsumeGooglePlayPurchase).toHaveBeenCalledTimes(1);
    expect(state.wallets.get('u1')?.balance).toBe(350n);

    await expect(
      service.completeGooglePlayPurchase('u2', {
        packageId: 'starter',
        purchaseToken: 'token-abc',
      }),
    ).rejects.toBeInstanceOf(ConflictException);

    await expect(
      service.completeGooglePlayPurchase('u1', {
        packageId: 'starter',
        productId: 'pulse_coins_premium',
        purchaseToken: 'other',
      }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.completeGooglePlayPurchase('u1', { packageId: 'starter', purchaseToken: '  ' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(gateways.verifyAndConsumeGooglePlayPurchase).toHaveBeenCalledTimes(1);
  });

  it('verifies and credits App Store purchases once and keeps the provider reference unique', async () => {
    const { service, gateways, state } = setupWallet();
    gateways.verifyAppleTransaction.mockResolvedValue({
      providerRef: 'apple:tx-100',
      transactionId: 'tx-100',
    });
    const result = await service.completeAppStorePurchase('u1', {
      packageId: 'standard',
      transactionId: 'tx-100',
    });
    expect(result).toMatchObject({
      balance: 800,
      alreadyProcessed: false,
      purchase: {
        provider: 'APP_STORE',
        status: 'PAID',
        totalCoins: 550,
        priceCents: 499,
      },
    });
    expect(gateways.verifyAppleTransaction).toHaveBeenCalledWith(
      expect.objectContaining({ id: 'standard' }),
      'tx-100',
    );
    expect(state.purchases[0].providerRef).toBe('apple:tx-100');

    const replay = await service.completeAppStorePurchase('u1', {
      packageId: 'standard',
      transactionId: 'tx-100',
    });
    expect(replay).toMatchObject({ alreadyProcessed: true, balance: 800 });
    expect(gateways.verifyAppleTransaction).toHaveBeenCalledTimes(1);

    await expect(
      service.completeAppStorePurchase('u2', { packageId: 'standard', transactionId: 'tx-100' }),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it('unifies gifts, rewards, refunds, call charges and purchases in transaction history with filters and paging', async () => {
    const { service, state } = setupWallet();
    state.gifts.push({
      id: 'send_1',
      senderId: 'u1',
      recipientId: 'u2',
      giftCode: 'rose',
      giftName: 'Rose',
      category: 'love',
      emoji: '🌹',
      priceCoins: 1,
      animated: false,
    });
    state.ledgerEntries.push(
      {
        id: 'gift_sent_1',
        walletId: 'wallet_u1',
        actorId: 'u1',
        type: 'GIFT_SENT',
        amount: -1n,
        balanceAfter: 249n,
        providerRef: 'send_1',
        idempotencyKey: 'gift:send_1:sent',
        createdAt: new Date('2026-12-27T12:00:00.000Z'),
      },
      {
        id: 'call_charge_1',
        walletId: 'wallet_u1',
        actorId: 'u1',
        type: 'CALL_CHARGE',
        amount: -5n,
        balanceAfter: 244n,
        providerRef: 'call_1',
        idempotencyKey: 'call:call_1:charge',
        createdAt: new Date('2026-12-27T12:01:00.000Z'),
      },
    );
    state.purchases.push({
      id: 'purchase_pending',
      userId: 'u1',
      packageId: 'starter',
      packageName: 'Starter package',
      coins: 100,
      bonusCoins: 0,
      totalCoins: 100,
      priceCents: 99,
      currency: 'USD',
      provider: 'WEB_GATEWAY',
      status: 'PENDING',
      reference: 'PL-PENDING-0001',
      providerRef: 'cs_pending',
      checkoutUrl: 'https://checkout.stripe.com/c/pay/cs_pending',
      failureReason: null,
      createdAt: new Date('2026-12-27T12:02:00.000Z'),
      updatedAt: new Date('2026-12-27T12:02:00.000Z'),
      paidAt: null,
      refundedAt: null,
    });
    state.wallets.get('u1').balance = 244n;

    await service.claimReward('u1', 'daily');

    const all = await service.transactions('u1', { type: 'ALL', take: 50 });
    expect(all.total).toBe(4);
    expect(all.items.map((item: any) => item.type)).toEqual([
      'COIN_PURCHASE',
      'CALL_CHARGE',
      'REWARD',
      'GIFT_SENT',
    ]);
    const giftRow = all.items.find((item: any) => item.type === 'GIFT_SENT');
    expect(giftRow).toMatchObject({
      amount: -1,
      balanceAfter: 249,
      reference: 'send_1',
      status: 'COMPLETED',
      counterparty: { id: 'u2', username: 'kai', displayName: 'Kai' },
      gift: { code: 'rose', name: 'Rose', priceCoins: 1 },
    });
    const rewardRow = all.items.find((item: any) => item.type === 'REWARD');
    expect(rewardRow).toMatchObject({
      amount: 10,
      direction: 'credit',
      status: 'COMPLETED',
      reward: { id: 'daily', title: 'Daily reward', coins: 10, period: '2026-12-27' },
    });
    const callRow = all.items.find((item: any) => item.type === 'CALL_CHARGE');
    expect(callRow).toMatchObject({ amount: -5, direction: 'debit', reference: 'call_1' });
    expect(all.features.callChargesEnabled).toBe(false);
    expect(all.filters).toContain('CALL_CHARGE');
    expect(all.filters).toContain('REFUND');

    const purchases = await service.transactions('u1', { type: 'COIN_PURCHASE' });
    expect(purchases.total).toBe(1);
    expect(purchases.items[0]).toMatchObject({
      type: 'COIN_PURCHASE',
      status: 'PENDING',
      reference: 'PL-PENDING-0001',
      source: 'purchase',
    });

    const calls = await service.transactions('u1', { type: 'CALL_CHARGE' });
    expect(calls.total).toBe(1);
    expect(calls.items[0].type).toBe('CALL_CHARGE');

    const rewards = await service.transactions('u1', { type: 'REWARD' });
    expect(rewards.total).toBe(1);
    expect(rewards.items[0].reward?.id).toBe('daily');

    const page1 = await service.transactions('u1', { type: 'ALL', take: 2, skip: 0 });
    expect(page1.items).toHaveLength(2);
    expect(page1.hasMore).toBe(true);
    const page2 = await service.transactions('u1', { type: 'ALL', take: 2, skip: 2 });
    expect(page2.items).toHaveLength(2);
    expect(page2.hasMore).toBe(false);
    expect(page1.items[0].id).not.toBe(page2.items[0].id);

    await expect(
      service.transactions('u1', { type: 'CRYPTO_PURCHASE' }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('returns one purchase by id or reference only to its owner', async () => {
    const { service, gateways, state } = setupWallet();
    gateways.createStripeCheckoutSession.mockResolvedValue({
      id: 'cs_lookup',
      url: 'https://checkout.stripe.com/c/pay/cs_lookup',
    });
    const started = await service.createPurchase('u1', {
      packageId: 'starter',
      provider: 'WEB_GATEWAY',
    });
    const byId = await service.getPurchase('u1', started.purchase.id);
    expect(byId.purchase).toMatchObject({
      id: started.purchase.id,
      status: 'PENDING',
      checkoutUrl: 'https://checkout.stripe.com/c/pay/cs_lookup',
    });
    expect(byId.balance).toBe(250);
    const byReference = await service.getPurchase('u1', started.purchase.reference);
    expect(byReference.purchase.id).toBe(started.purchase.id);
    await expect(service.getPurchase('u2', started.purchase.id)).rejects.toBeInstanceOf(
      NotFoundException,
    );
    expect(state.purchases).toHaveLength(1);
  });

  it('keeps the legacy idempotent creditVerifiedPurchase webhook working', async () => {
    const { service, state } = setupWallet();
    const first = await service.creditVerifiedPurchase({
      userId: 'u1',
      amount: 40,
      providerRef: 'legacy-order-1',
      idempotencyKey: 'legacy:order:1',
    });
    expect(first).toEqual({ balance: 290, alreadyApplied: false });
    const again = await service.creditVerifiedPurchase({
      userId: 'u1',
      amount: 40,
      providerRef: 'legacy-order-1',
      idempotencyKey: 'legacy:order:1',
    });
    expect(again).toEqual({ balance: 290, alreadyApplied: true });
    expect(state.wallets.get('u1')?.balance).toBe(290n);
    await expect(
      service.creditVerifiedPurchase({
        userId: 'u1',
        amount: -5,
        providerRef: 'bad',
        idempotencyKey: 'bad',
      }),
    ).rejects.toBeInstanceOf(ConflictException);
  });
});

describe('PaymentGatewaysService', () => {
  const originalEnv: Partial<Record<(typeof ENV_KEYS)[number], string | undefined>> = {};
  const originalFetch = global.fetch;
  let service: PaymentGatewaysService;
  let rsaPrivateKey: string;
  let ecPrivateKey: string;

  beforeAll(() => {
    rsaPrivateKey = generateKeyPairSync('rsa', { modulusLength: 2048 })
      .privateKey.export({ type: 'pkcs8', format: 'pem' })
      .toString();
    ecPrivateKey = generateKeyPairSync('ec', { namedCurve: 'prime256v1' })
      .privateKey.export({ type: 'pkcs8', format: 'pem' })
      .toString();
  });

  beforeEach(() => {
    for (const key of ENV_KEYS) {
      originalEnv[key] = process.env[key];
      delete process.env[key];
    }
    service = new PaymentGatewaysService();
    global.fetch = jest.fn() as any;
  });

  afterEach(() => {
    for (const key of ENV_KEYS) {
      if (originalEnv[key] === undefined) delete process.env[key];
      else process.env[key] = originalEnv[key];
    }
    global.fetch = originalFetch;
    jest.restoreAllMocks();
  });

  function configureAll() {
    process.env.STRIPE_SECRET_KEY = 'sk_test_pulse';
    process.env.STRIPE_WEBHOOK_SECRET = 'whsec_pulse';
    process.env.GOOGLE_PLAY_PACKAGE_NAME = 'com.pulse.app';
    process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON = JSON.stringify({
      client_email: 'pulse-billing@pulse.iam.gserviceaccount.com',
      private_key: rsaPrivateKey,
    });
    process.env.APPLE_BUNDLE_ID = 'com.pulse.app';
    process.env.APPLE_ISSUER_ID = 'issuer-uuid';
    process.env.APPLE_KEY_ID = 'KEY123';
    process.env.APPLE_PRIVATE_KEY = ecPrivateKey;
  }

  it('reports every payment method as unconfigured with setup hints when credentials are missing', () => {
    const result = service.paymentMethods();
    expect(result.methods.map((m) => m.id)).toEqual(['google_play', 'app_store', 'web_gateway']);
    expect(result.methods.map((m) => m.provider)).toEqual(['GOOGLE_PLAY', 'APP_STORE', 'WEB_GATEWAY']);
    for (const method of result.methods) {
      expect(method.configured).toBe(false);
      expect(method.status).toBe('not_configured');
      expect(method.reason).toBeTruthy();
      expect(method.setupHint).toBeTruthy();
    }
    expect(result.methods.find((m) => m.id === 'web_gateway')?.setupHint).toContain('STRIPE_SECRET_KEY');
    expect(result.methods.find((m) => m.id === 'web_gateway')?.setupHint).toContain(
      'STRIPE_WEBHOOK_SECRET',
    );
    expect(result.methods.find((m) => m.id === 'google_play')?.setupHint).toContain(
      'GOOGLE_PLAY_SERVICE_ACCOUNT_JSON',
    );
    expect(result.methods.find((m) => m.id === 'app_store')?.setupHint).toContain('APPLE_PRIVATE_KEY');
    expect(result.launchCountries).toHaveLength(195);
    expect(new Set(result.launchCountries.map((c) => c.code)).size).toBe(195);
    expect(result.launchCountries.map((c) => c.code)).toContain('NG');
    expect(result.launchCountries.find((c) => c.code === 'JP')).toMatchObject({
      name: 'Japan',
      continent: 'Asia',
    });
    expect(new Set(result.launchCountries.map((c) => c.continent))).toEqual(
      new Set(['Africa', 'Asia', 'Europe', 'North America', 'South America', 'Oceania']),
    );
    expect(() => service.assertStripeReady()).toThrow(ServiceUnavailableException);
    expect(() => service.assertGooglePlayReady()).toThrow(ServiceUnavailableException);
    expect(() => service.assertAppleReady()).toThrow(ServiceUnavailableException);
  });

  it('reports all methods ready when credentials are configured and flags invalid credentials', () => {
    configureAll();
    const result = service.paymentMethods();
    expect(result.methods.every((m) => m.configured && m.status === 'ready')).toBe(true);
    expect(() => service.assertStripeReady()).not.toThrow();
    expect(() => service.assertGooglePlayReady()).not.toThrow();
    expect(() => service.assertAppleReady()).not.toThrow();

    process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON = '{not-json';
    process.env.APPLE_PRIVATE_KEY = 'not-a-pem';
    process.env.STRIPE_SECRET_KEY = '';
    const broken = service.paymentMethods();
    const google = broken.methods.find((m) => m.id === 'google_play');
    const apple = broken.methods.find((m) => m.id === 'app_store');
    const web = broken.methods.find((m) => m.id === 'web_gateway');
    expect(google).toMatchObject({ configured: false, status: 'not_configured' });
    expect(google?.setupHint).toContain('not valid JSON');
    expect(apple).toMatchObject({ configured: false, status: 'not_configured' });
    expect(apple?.setupHint).toContain('valid PEM');
    expect(web?.setupHint).toContain('STRIPE_SECRET_KEY');
  });

  it('creates a Stripe Checkout session with authoritative amount, metadata and return URLs', async () => {
    configureAll();
    (global.fetch as jest.Mock).mockResolvedValue({
      ok: true,
      status: 200,
      json: async () => ({ id: 'cs_test_123', url: 'https://checkout.stripe.com/c/pay/cs_test_123' }),
    });
    const session = await service.createStripeCheckoutSession(
      {
        id: 'purchase_1',
        reference: 'PL-REF-1',
        packageName: 'Standard package',
        totalCoins: 550,
        coins: 500,
        bonusCoins: 50,
        priceCents: 499,
        currency: 'USD',
      },
      {
        successUrl: 'https://app.pulse.test/?wallet_checkout=success&purchase=PL-REF-1',
        cancelUrl: 'https://app.pulse.test/?wallet_checkout=cancelled&purchase=PL-REF-1',
      },
    );
    expect(session).toEqual({
      id: 'cs_test_123',
      url: 'https://checkout.stripe.com/c/pay/cs_test_123',
    });
    expect(global.fetch).toHaveBeenCalledTimes(1);
    const [url, init] = (global.fetch as jest.Mock).mock.calls[0];
    expect(url).toBe('https://api.stripe.com/v1/checkout/sessions');
    expect(init.method).toBe('POST');
    expect(init.headers.Authorization).toBe('Bearer sk_test_pulse');
    expect(init.headers['Content-Type']).toBe('application/x-www-form-urlencoded');
    const params = new URLSearchParams(init.body);
    expect(params.get('mode')).toBe('payment');
    expect(params.get('success_url')).toContain('wallet_checkout=success');
    expect(params.get('cancel_url')).toContain('wallet_checkout=cancelled');
    expect(params.get('client_reference_id')).toBe('PL-REF-1');
    expect(params.get('line_items[0][quantity]')).toBe('1');
    expect(params.get('line_items[0][price_data][currency]')).toBe('usd');
    expect(params.get('line_items[0][price_data][unit_amount]')).toBe('499');
    expect(params.get('line_items[0][price_data][product_data][name]')).toBe(
      'Pulse Standard package - 550 coins',
    );
    expect(params.get('line_items[0][price_data][product_data][description]')).toBe(
      '500 coins + 50 bonus coins',
    );
    expect(params.get('metadata[purchaseId]')).toBe('purchase_1');
    expect(params.get('metadata[reference]')).toBe('PL-REF-1');
    expect(params.get('payment_intent_data[metadata][purchaseId]')).toBe('purchase_1');
  });

  it('surfaces Stripe API and network failures honestly', async () => {
    configureAll();
    (global.fetch as jest.Mock).mockResolvedValueOnce({
      ok: false,
      status: 401,
      json: async () => ({ error: { message: 'Invalid API Key provided' } }),
    });
    await expect(
      service.createStripeCheckoutSession(
        {
          id: 'p',
          reference: 'r',
          packageName: 'Starter package',
          totalCoins: 100,
          coins: 100,
          bonusCoins: 0,
          priceCents: 99,
          currency: 'USD',
        },
        { successUrl: 'https://x', cancelUrl: 'https://y' },
      ),
    ).rejects.toThrow('Stripe Checkout could not be started: Invalid API Key provided');

    (global.fetch as jest.Mock).mockRejectedValueOnce(new Error('socket hang up'));
    await expect(
      service.createStripeCheckoutSession(
        {
          id: 'p',
          reference: 'r',
          packageName: 'Starter package',
          totalCoins: 100,
          coins: 100,
          bonusCoins: 0,
          priceCents: 99,
          currency: 'USD',
        },
        { successUrl: 'https://x', cancelUrl: 'https://y' },
      ),
    ).rejects.toThrow('Could not reach Stripe Checkout: socket hang up');
  });

  it('verifies Stripe webhook signatures, timestamps and payloads', () => {
    process.env.STRIPE_WEBHOOK_SECRET = 'whsec_test';
    const secret = 'whsec_test';
    const raw = Buffer.from(JSON.stringify(stripeEvent('checkout.session.completed', { id: 'cs_1' })));
    const now = Math.floor(Date.now() / 1000);
    const sign = (timestamp: number, payload: Buffer) =>
      createHmac('sha256', secret).update(`${timestamp}.`).update(payload).digest('hex');
    const header = `t=${now},v1=${sign(now, raw)}`;
    expect(service.verifyStripeWebhook(raw, header)).toMatchObject({
      type: 'checkout.session.completed',
      data: { object: { id: 'cs_1' } },
    });

    expect(() => service.verifyStripeWebhook(raw, '')).toThrow(UnauthorizedException);
    expect(() =>
      service.verifyStripeWebhook(raw, `t=${now},v1=${'0'.repeat(64)}`),
    ).toThrow(UnauthorizedException);
    const tampered = Buffer.from(JSON.stringify(stripeEvent('charge.refunded', {})));
    expect(() => service.verifyStripeWebhook(tampered, header)).toThrow(UnauthorizedException);
    const stale = now - 301;
    expect(() =>
      service.verifyStripeWebhook(raw, `t=${stale},v1=${sign(stale, raw)}`),
    ).toThrow(UnauthorizedException);
    expect(() => service.verifyStripeWebhook(raw, 'garbage')).toThrow(UnauthorizedException);
    const badJson = Buffer.from('{oops');
    expect(() =>
      service.verifyStripeWebhook(badJson, `t=${now},v1=${sign(now, badJson)}`),
    ).toThrow(BadRequestException);

    delete process.env.STRIPE_WEBHOOK_SECRET;
    expect(() => service.verifyStripeWebhook(raw, header)).toThrow(ServiceUnavailableException);
  });

  it('verifies and consumes a Google Play purchase through the Android Publisher API', async () => {
    configureAll();
    process.env.GOOGLE_PLAY_PACKAGE_NAME = 'com.pulse.app';
    (global.fetch as jest.Mock)
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ access_token: 'ya29.test-token', expires_in: 3600 }),
      })
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({
          purchaseState: 0,
          consumptionState: 0,
          orderId: 'GPA.1234-5678',
          purchaseTimeMillis: '1798372800000',
        }),
      })
      .mockResolvedValueOnce({ ok: true, status: 204, json: async () => null });

    const pkg = COIN_PACKAGES.find((p) => p.id === 'starter')!;
    const result = await service.verifyAndConsumeGooglePlayPurchase(pkg, 'token-abc');
    expect(result).toEqual({ providerRef: 'google:token-abc', orderId: 'GPA.1234-5678' });
    expect(global.fetch).toHaveBeenCalledTimes(3);

    const tokenCall = (global.fetch as jest.Mock).mock.calls[0];
    expect(tokenCall[0]).toBe('https://oauth2.googleapis.com/token');
    const tokenBody = new URLSearchParams(tokenCall[1].body);
    expect(tokenBody.get('grant_type')).toBe('urn:ietf:params:oauth:grant-type:jwt-bearer');
    const assertionParts = (tokenBody.get('assertion') ?? '').split('.');
    expect(assertionParts).toHaveLength(3);
    const assertionPayload = JSON.parse(Buffer.from(assertionParts[1], 'base64url').toString('utf8'));
    expect(assertionPayload).toMatchObject({
      iss: 'pulse-billing@pulse.iam.gserviceaccount.com',
      scope: 'https://www.googleapis.com/auth/androidpublisher',
      aud: 'https://oauth2.googleapis.com/token',
    });

    const purchaseUrl =
      'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.pulse.app/purchases/products/pulse_coins_starter/tokens/token-abc';
    const verifyCall = (global.fetch as jest.Mock).mock.calls[1];
    expect(verifyCall[0]).toBe(purchaseUrl);
    expect(verifyCall[1].headers.Authorization).toBe('Bearer ya29.test-token');
    const consumeCall = (global.fetch as jest.Mock).mock.calls[2];
    expect(consumeCall[0]).toBe(`${purchaseUrl}:consume`);
    expect(consumeCall[1]).toMatchObject({
      method: 'POST',
      headers: expect.objectContaining({ Authorization: 'Bearer ya29.test-token' }),
    });
  });

  it('rejects pending, consumed, unknown and unconsumable Google Play purchases', async () => {
    configureAll();
    const pkg = COIN_PACKAGES[0];
    const tokenResponse = {
      ok: true,
      status: 200,
      json: async () => ({ access_token: 'ya29.test-token' }),
    };

    (global.fetch as jest.Mock)
      .mockResolvedValueOnce(tokenResponse)
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ purchaseState: 1, consumptionState: 0 }),
      });
    await expect(service.verifyAndConsumeGooglePlayPurchase(pkg, 'pending')).rejects.toThrow(
      'still pending',
    );
    expect(global.fetch).toHaveBeenCalledTimes(2);

    (global.fetch as jest.Mock).mockReset();
    (global.fetch as jest.Mock)
      .mockResolvedValueOnce(tokenResponse)
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ purchaseState: 0, consumptionState: 1 }),
      });
    await expect(service.verifyAndConsumeGooglePlayPurchase(pkg, 'consumed')).rejects.toThrow(
      'already been consumed',
    );

    (global.fetch as jest.Mock).mockReset();
    (global.fetch as jest.Mock)
      .mockResolvedValueOnce(tokenResponse)
      .mockResolvedValueOnce({ ok: false, status: 404, json: async () => ({}) });
    await expect(service.verifyAndConsumeGooglePlayPurchase(pkg, 'unknown')).rejects.toBeInstanceOf(
      BadRequestException,
    );

    (global.fetch as jest.Mock).mockReset();
    (global.fetch as jest.Mock)
      .mockResolvedValueOnce(tokenResponse)
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ purchaseState: 0, consumptionState: 0 }),
      })
      .mockResolvedValueOnce({ ok: false, status: 500, json: async () => ({}) });
    await expect(
      service.verifyAndConsumeGooglePlayPurchase(pkg, 'consume-fails'),
    ).rejects.toThrow('could not consume the purchase (HTTP 500)');

    (global.fetch as jest.Mock).mockReset();
    (global.fetch as jest.Mock).mockResolvedValueOnce({ ok: false, status: 401, json: async () => ({}) });
    await expect(service.verifyAndConsumeGooglePlayPurchase(pkg, 'bad-auth')).rejects.toThrow(
      'authentication failed',
    );
  });

  it('verifies an Apple transaction with the App Store Server API and ES256 developer token', async () => {
    configureAll();
    const transactionPayload = {
      transactionId: 'tx-100',
      bundleId: 'com.pulse.app',
      productId: 'pulse_coins_standard',
      quantity: 1,
      environment: 'Production',
    };
    const signedTransactionInfo = [
      Buffer.from(JSON.stringify({ alg: 'ES256' })).toString('base64url'),
      Buffer.from(JSON.stringify(transactionPayload)).toString('base64url'),
      'signature',
    ].join('.');
    (global.fetch as jest.Mock).mockResolvedValue({
      ok: true,
      status: 200,
      json: async () => ({ signedTransactionInfo }),
    });
    const pkg = COIN_PACKAGES.find((p) => p.id === 'standard')!;
    const result = await service.verifyAppleTransaction(pkg, 'tx-100');
    expect(result).toEqual({ providerRef: 'apple:tx-100', transactionId: 'tx-100' });
    expect(global.fetch).toHaveBeenCalledTimes(1);
    const [url, init] = (global.fetch as jest.Mock).mock.calls[0];
    expect(url).toBe('https://api.storekit.itunes.apple.com/inApps/v1/transactions/tx-100');
    const token = String(init.headers.Authorization).replace(/^Bearer /, '');
    const parts = token.split('.');
    expect(parts).toHaveLength(3);
    const header = JSON.parse(Buffer.from(parts[0], 'base64url').toString('utf8'));
    const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
    expect(header).toEqual({ alg: 'ES256', kid: 'KEY123', typ: 'JWT' });
    expect(payload).toMatchObject({
      iss: 'issuer-uuid',
      aud: 'appstoreconnect-v1',
      bid: 'com.pulse.app',
    });
    expect(payload.exp - payload.iat).toBe(300);

    process.env.APPLE_IAP_ENVIRONMENT = 'Sandbox';
    (global.fetch as jest.Mock).mockClear();
    await service.verifyAppleTransaction(pkg, 'tx-100');
    expect((global.fetch as jest.Mock).mock.calls[0][0]).toBe(
      'https://api.storekit-sandbox.itunes.apple.com/inApps/v1/transactions/tx-100',
    );
  });

  it('rejects mismatched, revoked and unknown Apple transactions and extracts ids from JWS receipts', async () => {
    configureAll();
    const pkg = COIN_PACKAGES.find((p) => p.id === 'standard')!;
    const jwsFor = (payload: Record<string, any>) =>
      [
        Buffer.from(JSON.stringify({ alg: 'ES256' })).toString('base64url'),
        Buffer.from(JSON.stringify(payload)).toString('base64url'),
        'signature',
      ].join('.');
    const basePayload = {
      transactionId: 'tx-200',
      bundleId: 'com.pulse.app',
      productId: 'pulse_coins_standard',
      quantity: 1,
    };

    expect(service.resolveAppleTransactionId(' tx-direct ', undefined)).toBe('tx-direct');
    expect(service.resolveAppleTransactionId('', jwsFor(basePayload))).toBe('tx-200');
    expect(() => service.resolveAppleTransactionId('', 'not-a-jws')).toThrow(BadRequestException);

    (global.fetch as jest.Mock).mockResolvedValueOnce({
      ok: true,
      status: 200,
      json: async () => ({ signedTransactionInfo: jwsFor({ ...basePayload, productId: 'other' }) }),
    });
    await expect(service.verifyAppleTransaction(pkg, 'tx-200')).rejects.toThrow(
      'different coin package product',
    );

    (global.fetch as jest.Mock).mockResolvedValueOnce({
      ok: true,
      status: 200,
      json: async () => ({ signedTransactionInfo: jwsFor({ ...basePayload, bundleId: 'com.other' }) }),
    });
    await expect(service.verifyAppleTransaction(pkg, 'tx-200')).rejects.toThrow('different app bundle');

    (global.fetch as jest.Mock).mockResolvedValueOnce({
      ok: true,
      status: 200,
      json: async () => ({
        signedTransactionInfo: jwsFor({ ...basePayload, revocationDate: 1798372800000 }),
      }),
    });
    await expect(service.verifyAppleTransaction(pkg, 'tx-200')).rejects.toThrow('revoked or refunded');

    (global.fetch as jest.Mock).mockResolvedValueOnce({
      ok: true,
      status: 200,
      json: async () => ({ signedTransactionInfo: jwsFor({ ...basePayload, transactionId: 'tx-other' }) }),
    });
    await expect(service.verifyAppleTransaction(pkg, 'tx-200')).rejects.toThrow(
      'does not match the verified transaction',
    );

    (global.fetch as jest.Mock).mockResolvedValueOnce({
      ok: false,
      status: 404,
      json: async () => ({}),
    });
    await expect(service.verifyAppleTransaction(pkg, 'tx-missing')).rejects.toThrow(
      'not found in the Production App Store environment',
    );

    (global.fetch as jest.Mock).mockResolvedValueOnce({
      ok: false,
      status: 401,
      json: async () => ({}),
    });
    await expect(service.verifyAppleTransaction(pkg, 'tx-200')).rejects.toThrow(
      'rejected the server credentials',
    );
  });
});
