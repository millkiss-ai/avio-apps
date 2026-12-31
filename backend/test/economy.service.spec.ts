import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
} from '@nestjs/common';
import { AdminGuard } from '../src/auth/admin.guard';
import {
  DEFAULT_ECONOMY_SETTINGS,
  calculateWithdrawalMath,
  diamondsForCoins,
  isEligiblePaidPair,
  normalizeGender,
} from '../src/economy/economy.constants';
import { EconomyService } from '../src/economy/economy.service';

class UniqueError extends Error {
  code = 'P2002';
  constructor() {
    super('Unique constraint failed');
  }
}

const payout = {
  method: 'paypal',
  accountName: 'Nova Test',
  accountNumber: 'nova@example.com',
};

function applyOps(target: any, data: Record<string, any>) {
  for (const [key, value] of Object.entries(data)) {
    if (value && typeof value === 'object' && !(value instanceof Date)) {
      if ('increment' in value) target[key] = BigInt(target[key] ?? 0) + BigInt(value.increment);
      else if ('decrement' in value) target[key] = BigInt(target[key] ?? 0) - BigInt(value.decrement);
      else if ('set' in value) target[key] = value.set;
      else target[key] = value;
    } else {
      target[key] = value;
    }
  }
}

function matchesWhere(row: any, where: any): boolean {
  if (!where) return true;
  for (const [key, cond] of Object.entries<any>(where)) {
    if (key === 'OR') {
      if (!(cond as any[]).some((sub) => matchesWhere(row, sub))) return false;
      continue;
    }
    if (key === 'AND') {
      if (!(cond as any[]).every((sub) => matchesWhere(row, sub))) return false;
      continue;
    }
    const value = key.split('.').reduce((acc, part) => (acc == null ? acc : acc[part]), row);
    if (cond && typeof cond === 'object' && !(cond instanceof Date)) {
      if ('in' in cond && !cond.in.includes(value)) return false;
      if ('gte' in cond && !(value >= cond.gte)) return false;
      if ('gt' in cond && !(value > cond.gt)) return false;
      if ('lte' in cond && !(value <= cond.lte)) return false;
      if ('equals' in cond) {
        const expected = cond.equals;
        if (cond.mode === 'insensitive') {
          if (String(value ?? '').toLowerCase() !== String(expected ?? '').toLowerCase()) return false;
        } else if (value !== expected) return false;
      }
      if ('not' in cond && value === cond.not) return false;
      if ('contains' in cond) {
        const hay = String(value ?? '').toLowerCase();
        const needle = String(cond.contains ?? '').toLowerCase();
        if (!hay.includes(needle)) return false;
      }
      continue;
    }
    if (value !== cond) return false;
  }
  return true;
}

function createFakePrisma() {
  let seq = 0;
  const nextId = (prefix: string) => `${prefix}_${++seq}`;
  const now = () => new Date();
  const state = {
    users: [] as any[],
    wallets: [] as any[],
    ledger: [] as any[],
    diamondWallets: [] as any[],
    diamondLedger: [] as any[],
    callBillings: [] as any[],
    withdrawals: [] as any[],
    kycs: [] as any[],
    audits: [] as any[],
    coinPurchases: [] as any[],
    settings: null as any,
    packages: [] as any[],
  };

  const prisma: any = {
    state,
    $transaction: async (arg: any) => (typeof arg === 'function' ? arg(prisma) : Promise.all(arg)),
    user: {
      findUnique: async ({ where }: any) =>
        state.users.find((u) => (where.id ? u.id === where.id : where.username ? u.username === where.username : false)) ?? null,
      findMany: async ({ where, take }: any = {}) =>
        state.users
          .filter((u) => matchesWhere(u, where))
          .slice(0, take ?? 100)
          .map((u) => ({
            ...u,
            wallet: state.wallets.find((w) => w.userId === u.id) ?? null,
            diamondWallet: state.diamondWallets.find((w) => w.userId === u.id) ?? null,
            kycProfile: state.kycs.find((k) => k.userId === u.id) ?? null,
            _count: { withdrawalRequests: state.withdrawals.filter((w) => w.userId === u.id).length },
          })),
      count: async ({ where }: any = {}) => state.users.filter((u) => matchesWhere(u, where)).length,
    },
    wallet: {
      findUnique: async ({ where }: any) =>
        state.wallets.find((w) => (where.id ? w.id === where.id : w.userId === where.userId)) ?? null,
      create: async ({ data }: any) => {
        const row = { id: nextId('w'), userId: data.userId, balance: BigInt(data.balance ?? 0), updatedAt: now() };
        state.wallets.push(row);
        return row;
      },
      update: async ({ where, data }: any) => {
        const row = state.wallets.find((w) => w.id === where.id);
        if (!row) throw new Error('Wallet not found');
        applyOps(row, data);
        return row;
      },
      updateMany: async ({ where, data }: any) => {
        const rows = state.wallets.filter((w) => matchesWhere(w, where));
        rows.forEach((row) => applyOps(row, data));
        return { count: rows.length };
      },
      aggregate: async () => ({
        _sum: { balance: state.wallets.reduce((sum, w) => sum + w.balance, 0n) },
      }),
    },
    ledgerEntry: {
      create: async ({ data }: any) => {
        if (data.idempotencyKey && state.ledger.some((e) => e.idempotencyKey === data.idempotencyKey)) {
          throw new UniqueError();
        }
        const row = { id: nextId('le'), createdAt: now(), ...data };
        state.ledger.push(row);
        return row;
      },
      aggregate: async ({ where }: any = {}) => ({
        _sum: {
          amount: state.ledger
            .filter((e) => matchesWhere(e, where))
            .reduce((sum, e) => sum + BigInt(e.amount), 0n),
        },
      }),
    },
    diamondWallet: {
      findUnique: async ({ where }: any) =>
        state.diamondWallets.find((w) => (where.id ? w.id === where.id : w.userId === where.userId)) ?? null,
      create: async ({ data }: any) => {
        const row = {
          id: nextId('dw'),
          userId: data.userId,
          balance: BigInt(data.balance ?? 0),
          pending: BigInt(data.pending ?? 0),
          lifetimeEarned: BigInt(data.lifetimeEarned ?? 0),
          lifetimeWithdrawn: BigInt(data.lifetimeWithdrawn ?? 0),
          createdAt: now(),
          updatedAt: now(),
        };
        state.diamondWallets.push(row);
        return row;
      },
      update: async ({ where, data }: any) => {
        const row = state.diamondWallets.find((w) => (where.id ? w.id === where.id : w.userId === where.userId));
        if (!row) throw new Error('Diamond wallet not found');
        applyOps(row, data);
        row.updatedAt = now();
        return row;
      },
      updateMany: async ({ where, data }: any) => {
        const rows = state.diamondWallets.filter((w) => matchesWhere(w, where));
        rows.forEach((row) => {
          applyOps(row, data);
          row.updatedAt = now();
        });
        return { count: rows.length };
      },
      aggregate: async () => ({
        _sum: {
          balance: state.diamondWallets.reduce((s, w) => s + w.balance, 0n),
          pending: state.diamondWallets.reduce((s, w) => s + w.pending, 0n),
          lifetimeEarned: state.diamondWallets.reduce((s, w) => s + w.lifetimeEarned, 0n),
          lifetimeWithdrawn: state.diamondWallets.reduce((s, w) => s + w.lifetimeWithdrawn, 0n),
        },
      }),
    },
    diamondLedgerEntry: {
      create: async ({ data }: any) => {
        if (state.diamondLedger.some((e) => e.idempotencyKey === data.idempotencyKey)) throw new UniqueError();
        const row = { id: nextId('dle'), createdAt: now(), ...data };
        state.diamondLedger.push(row);
        return row;
      },
      findUnique: async ({ where }: any) =>
        state.diamondLedger.find((e) => (where.id ? e.id === where.id : e.idempotencyKey === where.idempotencyKey)) ?? null,
      findMany: async ({ where, take, skip }: any = {}) =>
        state.diamondLedger
          .filter((e) => matchesWhere(e, where))
          .slice()
          .reverse()
          .slice(skip ?? 0, (skip ?? 0) + (take ?? 100)),
      count: async ({ where }: any = {}) => state.diamondLedger.filter((e) => matchesWhere(e, where)).length,
    },
    callBilling: {
      findMany: async ({ where }: any = {}) => state.callBillings.filter((b) => matchesWhere(b, where)),
      findUnique: async ({ where }: any) =>
        state.callBillings.find(
          (b) =>
            b.callId === where.callId_minuteIndex.callId &&
            b.minuteIndex === where.callId_minuteIndex.minuteIndex,
        ) ?? null,
      create: async ({ data }: any) => {
        if (state.callBillings.some((b) => b.callId === data.callId && b.minuteIndex === data.minuteIndex)) {
          throw new UniqueError();
        }
        const row = { id: nextId('cb'), createdAt: now(), ...data };
        state.callBillings.push(row);
        return row;
      },
    },
    economySettings: {
      findUnique: async ({ where }: any) => (state.settings && state.settings.id === where.id ? state.settings : null),
      upsert: async ({ where, create, update }: any) => {
        if (state.settings && state.settings.id === where.id) {
          applyOps(state.settings, update ?? {});
          return state.settings;
        }
        state.settings = { ...create, updatedAt: now(), createdAt: now() };
        return state.settings;
      },
      update: async ({ where, data }: any) => {
        if (!state.settings || state.settings.id !== where.id) throw new Error('Settings not found');
        applyOps(state.settings, data);
        state.settings.updatedAt = now();
        return state.settings;
      },
    },
    coinPackageConfig: {
      count: async ({ where }: any = {}) => state.packages.filter((p) => matchesWhere(p, where)).length,
      findMany: async ({ where, orderBy }: any = {}) => {
        const rows = state.packages.filter((p) => matchesWhere(p, where));
        if (JSON.stringify(orderBy ?? '').includes('sortOrder')) {
          rows.sort((a, b) => a.sortOrder - b.sortOrder || a.priceCents - b.priceCents);
        }
        return rows;
      },
      findUnique: async ({ where }: any) =>
        state.packages.find((p) => (where.id ? p.id === where.id : p.productId === where.productId)) ?? null,
      create: async ({ data }: any) => {
        if (state.packages.some((p) => p.id === data.id || p.productId === data.productId)) throw new UniqueError();
        const row = { ...data, createdAt: now(), updatedAt: now() };
        state.packages.push(row);
        return row;
      },
      update: async ({ where, data }: any) => {
        const row = state.packages.find((p) => p.id === where.id);
        if (!row) throw new Error('Package not found');
        applyOps(row, data);
        row.updatedAt = now();
        return row;
      },
      upsert: async ({ where, create, update }: any) => {
        const existing = state.packages.find((p) => p.id === where.id);
        if (existing) {
          applyOps(existing, update ?? {});
          return existing;
        }
        const row = { ...create, createdAt: now(), updatedAt: now() };
        state.packages.push(row);
        return row;
      },
    },
    withdrawalRequest: {
      findUnique: async ({ where }: any) =>
        state.withdrawals.find(
          (w) =>
            (where.id && w.id === where.id) ||
            (where.idempotencyKey && w.idempotencyKey === where.idempotencyKey) ||
            (where.reference && w.reference === where.reference),
        ) ?? null,
      create: async ({ data }: any) => {
        if (state.withdrawals.some((w) => w.idempotencyKey === data.idempotencyKey)) throw new UniqueError();
        if (state.withdrawals.some((w) => w.reference === data.reference)) throw new UniqueError();
        const row = {
          id: nextId('wr'),
          ...data,
          processedById: null,
          adminNote: null,
          payoutReference: null,
          reviewedAt: null,
          paidAt: null,
          submittedAt: now(),
          createdAt: now(),
          updatedAt: now(),
        };
        state.withdrawals.push(row);
        return row;
      },
      updateMany: async ({ where, data }: any) => {
        const rows = state.withdrawals.filter((w) => matchesWhere(w, where));
        rows.forEach((row) => {
          applyOps(row, data);
          row.updatedAt = now();
        });
        return { count: rows.length };
      },
      findMany: async ({ where, take, skip }: any = {}) => {
        const rows = state.withdrawals.filter((w) => matchesWhere(w, where)).slice().reverse();
        return rows.slice(skip ?? 0, (skip ?? 0) + (take ?? 100)).map((w) => ({
          ...w,
          user: state.users.find((u) => u.id === w.userId) ?? null,
        }));
      },
      count: async ({ where }: any = {}) => state.withdrawals.filter((w) => matchesWhere(w, where)).length,
      groupBy: async ({ where }: any = {}) => {
        const groups = new Map<string, any>();
        for (const row of state.withdrawals.filter((w) => matchesWhere(w, where))) {
          const g = groups.get(row.status) ?? {
            status: row.status,
            _count: { _all: 0 },
            _sum: { diamonds: 0, payoutUsdCents: 0 },
          };
          g._count._all += 1;
          g._sum.diamonds += row.diamonds;
          g._sum.payoutUsdCents += row.payoutUsdCents;
          groups.set(row.status, g);
        }
        return [...groups.values()];
      },
    },
    kycProfile: {
      findUnique: async ({ where }: any) =>
        state.kycs.find((k) => (where.id ? k.id === where.id : k.userId === where.userId)) ?? null,
      upsert: async ({ where, create, update }: any) => {
        const existing = state.kycs.find((k) => k.userId === where.userId);
        if (existing) {
          applyOps(existing, update);
          return existing;
        }
        const row = { id: nextId('kyc'), ...create, note: null, reviewedAt: null, reviewedById: null };
        state.kycs.push(row);
        return row;
      },
      updateMany: async ({ where, data }: any) => {
        const rows = state.kycs.filter((k) => matchesWhere(k, where));
        rows.forEach((row) => applyOps(row, data));
        return { count: rows.length };
      },
      findMany: async ({ where, take, skip }: any = {}) =>
        state.kycs
          .filter((k) => matchesWhere(k, where))
          .slice(skip ?? 0, (skip ?? 0) + (take ?? 100))
          .map((k) => ({ ...k, user: state.users.find((u) => u.id === k.userId) ?? null })),
      count: async ({ where }: any = {}) => state.kycs.filter((k) => matchesWhere(k, where)).length,
      groupBy: async ({ where }: any = {}) => {
        const groups = new Map<string, any>();
        for (const row of state.kycs.filter((k) => matchesWhere(k, where))) {
          const g = groups.get(row.status) ?? { status: row.status, _count: { _all: 0 } };
          g._count._all += 1;
          groups.set(row.status, g);
        }
        return [...groups.values()];
      },
    },
    economyAuditLog: {
      create: async ({ data }: any) => {
        const row = { id: nextId('audit'), createdAt: now(), ...data };
        state.audits.push(row);
        return row;
      },
      findMany: async ({ take }: any = {}) =>
        state.audits
          .slice()
          .reverse()
          .slice(0, take ?? 50)
          .map((a) => ({ ...a, admin: state.users.find((u) => u.id === a.adminId) ?? null })),
    },
    coinPurchase: {
      aggregate: async ({ where }: any = {}) => {
        const rows = state.coinPurchases.filter((p) => matchesWhere(p, where));
        return {
          _count: { _all: rows.length },
          _sum: {
            priceCents: rows.reduce((s, p) => s + p.priceCents, 0),
            totalCoins: rows.reduce((s, p) => s + p.totalCoins, 0),
          },
        };
      },
    },
  };

  function addUser(input: any) {
    const user = {
      id: input.id ?? nextId('u'),
      username: input.username,
      email: input.email ?? `${input.username}@pulse.local`,
      fullName: input.fullName ?? input.username,
      gender: input.gender,
      role: input.role ?? 'USER',
      status: 'ACTIVE',
      country: 'NG',
      createdAt: now(),
      lastActiveAt: now(),
      profile: { displayName: input.displayName ?? input.username, avatarUrl: null },
    };
    state.users.push(user);
    return user;
  }

  return {
    prisma,
    state,
    addUser,
    seedCoins(userId: string, balance: number) {
      state.wallets.push({ id: nextId('w'), userId, balance: BigInt(balance), updatedAt: now() });
    },
    seedDiamonds(userId: string, balance: number, pending = 0) {
      state.diamondWallets.push({
        id: nextId('dw'),
        userId,
        balance: BigInt(balance),
        pending: BigInt(pending),
        lifetimeEarned: 0n,
        lifetimeWithdrawn: 0n,
        createdAt: now(),
        updatedAt: now(),
      });
    },
  };
}

function setup() {
  const fake = createFakePrisma();
  const realtime = { emitToUser: jest.fn() } as any;
  const service = new EconomyService(fake.prisma as any, realtime);
  const admin = fake.addUser({ id: 'admin1', username: 'pulseadmin', gender: 'Man', role: 'ADMIN' });
  return { ...fake, realtime, service, admin };
}

describe('economy helpers and defaults', () => {
  it('uses the publicly reported SOYO rates and configurable Pulse earning defaults', () => {
    expect(DEFAULT_ECONOMY_SETTINGS).toMatchObject({
      chatRateCoins: 30,
      voiceRateCoinsPerMinute: 250,
      videoRateCoinsPerMinute: 1000,
      diamondsPerUsd: 5000,
      minWithdrawalDiamonds: 5000,
    });
  });

  it('normalizes genders and only charges Man -> Woman interactions', () => {
    expect(normalizeGender('Man')).toBe('man');
    expect(normalizeGender('Woman')).toBe('woman');
    expect(normalizeGender('female')).toBe('woman');
    expect(normalizeGender('Something else')).toBe('other');
    expect(isEligiblePaidPair('Man', 'Woman')).toBe(true);
    expect(isEligiblePaidPair('Woman', 'Man')).toBe(false);
    expect(isEligiblePaidPair('Man', 'Man')).toBe(false);
    expect(isEligiblePaidPair('Woman', 'Woman')).toBe(false);
  });

  it('computes diamonds and withdrawal USD amounts with floor rounding', () => {
    expect(diamondsForCoins(30, 5000)).toBe(15);
    expect(diamondsForCoins(250, 5000)).toBe(125);
    expect(diamondsForCoins(1000, 5000)).toBe(500);
    expect(diamondsForCoins(1, 5000)).toBe(0);
    expect(diamondsForCoins(30, 0)).toBe(0);
    expect(
      calculateWithdrawalMath({ diamonds: 5000, diamondsPerUsd: 5000, feeBps: 0 }),
    ).toMatchObject({ feeDiamonds: 0, netDiamonds: 5000, payoutUsdCents: 100 });
    expect(
      calculateWithdrawalMath({ diamonds: 5000, diamondsPerUsd: 5000, feeBps: 250 }),
    ).toMatchObject({ feeDiamonds: 125, netDiamonds: 4875, payoutUsdCents: 97 });
    expect(
      calculateWithdrawalMath({ diamonds: 4999, diamondsPerUsd: 5000, feeBps: 0 }).payoutUsdCents,
    ).toBe(99);
  });
});

describe('EconomyService settings & packages', () => {
  it('creates default settings on first read and applies admin updates with validation + audit', async () => {
    const { service, state, admin, realtime } = setup();
    const settings = await service.getSettings();
    expect(settings).toMatchObject(DEFAULT_ECONOMY_SETTINGS);
    expect(state.settings).toBeTruthy();

    const updated = await service.updateSettings(
      {
        chatRateCoins: 40,
        voiceRateCoinsPerMinute: 300,
        videoRateCoinsPerMinute: 1200,
        diamondEarnBps: 4000,
        diamondsPerUsd: 6000,
        minWithdrawalDiamonds: 6000,
        withdrawalFeeBps: 250,
        payoutMethods: ['paypal', 'bank_transfer'],
        payoutNote: 'Paid every Tuesday.',
      },
      admin.id,
    );
    expect(updated.settings).toMatchObject({
      chatRateCoins: 40,
      voiceRateCoinsPerMinute: 300,
      videoRateCoinsPerMinute: 1200,
      diamondEarnBps: 4000,
      diamondsPerUsd: 6000,
      minWithdrawalDiamonds: 6000,
      withdrawalFeeBps: 250,
      payoutMethods: ['paypal', 'bank_transfer'],
      payoutNote: 'Paid every Tuesday.',
    });
    expect(service.cachedSettings().chatRateCoins).toBe(40);
    expect(state.audits).toHaveLength(1);
    expect(state.audits[0]).toMatchObject({ action: 'ECONOMY_SETTINGS_UPDATED', adminId: admin.id });
    expect(realtime.emitToUser).not.toHaveBeenCalled();

    await expect(service.updateSettings({ diamondEarnBps: 12000 }, admin.id)).rejects.toBeInstanceOf(
      BadRequestException,
    );
    await expect(service.updateSettings({ payoutMethods: ['crypto_magic'] }, admin.id)).rejects.toBeInstanceOf(
      BadRequestException,
    );
    await expect(service.updateSettings({ chatRateCoins: 0 }, admin.id)).rejects.toBeInstanceOf(
      BadRequestException,
    );
    await expect(service.updateSettings({}, admin.id)).rejects.toBeInstanceOf(BadRequestException);
  });

  it('seeds seven configurable coin packages and lets an admin create, edit and deactivate them', async () => {
    const { service, admin } = setup();
    const initial = await service.listStorePackages();
    expect(initial).toHaveLength(7);
    expect(initial[0]).toMatchObject({ id: 'coins_20k', coins: 1000, priceCents: 199, totalCoins: 1000 });
    expect(initial.map((pkg) => pkg.priceCents)).toEqual([199, 499, 999, 1489, 4000, 7999, 15000]);

    const created = await service.adminCreatePackage(
      {
        id: 'coins_10k',
        name: 'Mini',
        coins: 10000,
        bonusCoins: 500,
        priceCents: 99,
        productId: 'pulse_coins_mini_10k',
        description: 'Tiny top-up',
        sortOrder: 0,
      },
      admin.id,
    );
    expect(created.package).toMatchObject({ id: 'coins_10k', totalCoins: 10500, priceLabel: '$0.99' });
    await expect(
      service.adminCreatePackage({ id: 'coins_10k', name: 'Dup', coins: 1, priceCents: 1 }, admin.id),
    ).rejects.toBeInstanceOf(ConflictException);

    const edited = await service.adminUpdatePackage('coins_10k', { priceCents: 149, bonusCoins: 0 }, admin.id);
    expect(edited.package).toMatchObject({ priceCents: 149, totalCoins: 10000, priceLabel: '$1.49' });

    await service.adminDeactivatePackage('coins_10k', admin.id);
    const active = await service.listStorePackages();
    expect(active.some((pkg) => pkg.id === 'coins_10k')).toBe(false);
    expect((await service.publicPackages()).packages).toHaveLength(7);
  });
});

describe('EconomyService chat / call / gift billing', () => {
  it('charges a man 30 coins and credits the woman 15 diamonds for a private message; women message free', async () => {
    const { service, state, realtime, addUser, seedCoins, prisma } = setup();
    const man = addUser({ id: 'm1', username: 'kai', gender: 'Man' });
    const woman = addUser({ id: 'w1', username: 'nova', gender: 'Woman' });
    seedCoins(man.id, 100);

    const ctx = await service.chatBillingContext(man.id, woman.id);
    expect(ctx).toMatchObject({ rateCoins: 30, earnBps: 5000, senderGender: 'Man', recipientGender: 'Woman' });

    const billing = await service.chargeChatMessageInTx(prisma, {
      messageId: 'msg1',
      senderId: man.id,
      recipientId: woman.id,
      senderGender: 'Man',
      recipientGender: 'Woman',
    });
    expect(billing).toMatchObject({ chargedCoins: 30, diamondsCredited: 15, coinBalance: 70 });
    expect(state.wallets.find((w) => w.userId === man.id).balance).toBe(70n);
    expect(state.diamondWallets.find((w) => w.userId === woman.id).balance).toBe(15n);
    expect(state.ledger[0]).toMatchObject({
      type: 'CHAT_CHARGE',
      amount: -30n,
      balanceAfter: 70n,
      idempotencyKey: 'chat:msg1:charge',
    });
    expect(state.diamondLedger[0]).toMatchObject({
      type: 'EARNING',
      amount: 15n,
      sourceType: 'CHAT',
      idempotencyKey: 'chat:msg1:earn',
    });

    service.notifyCoinBalance(man.id, 70);
    service.notifyDiamondBalance(woman.id, 15);
    expect(realtime.emitToUser).toHaveBeenCalledWith(man.id, 'wallet:updated', { balance: 70 });
    expect(realtime.emitToUser).toHaveBeenCalledWith(woman.id, 'diamonds:updated', { balance: 15 });

    // A woman messaging a man, or man->man, is not billed.
    expect(await service.chatBillingContext(woman.id, man.id)).toBeNull();
    expect(
      await service.chargeChatMessageInTx(prisma, {
        messageId: 'msg2',
        senderId: woman.id,
        recipientId: man.id,
        senderGender: 'Woman',
        recipientGender: 'Man',
      }),
    ).toBeNull();
    expect(state.wallets.find((w) => w.userId === man.id).balance).toBe(70n);
  });

  it('rejects a paid chat message with 402 INSUFFICIENT_COINS and never credits diamonds', async () => {
    const { service, state, addUser, seedCoins, prisma } = setup();
    const man = addUser({ id: 'm2', username: 'low', gender: 'Man' });
    const woman = addUser({ id: 'w2', username: 'earner', gender: 'Woman' });
    seedCoins(man.id, 20);

    let caught: any;
    try {
      await service.chargeChatMessageInTx(prisma, {
        messageId: 'msg-low',
        senderId: man.id,
        recipientId: woman.id,
        senderGender: 'Man',
        recipientGender: 'Woman',
      });
    } catch (error) {
      caught = error;
    }
    expect(caught).toBeInstanceOf(HttpException);
    expect(caught.getStatus()).toBe(402);
    expect(caught.getResponse()).toMatchObject({
      code: 'INSUFFICIENT_COINS',
      required: 30,
      balance: 20,
    });
    expect(state.wallets.find((w) => w.userId === man.id).balance).toBe(20n);
    expect(state.diamondWallets).toHaveLength(0);
    expect(state.diamondLedger).toHaveLength(0);
  });

  it('bills calls per started minute, is idempotent and stops when the man runs out of coins', async () => {
    const { service, state, addUser, seedCoins, prisma } = setup();
    const man = addUser({ id: 'm3', username: 'caller', gender: 'Man' });
    const woman = addUser({ id: 'w3', username: 'callee', gender: 'Woman' });
    seedCoins(man.id, 600);
    const call = {
      id: 'call1',
      callerId: man.id,
      calleeId: woman.id,
      kind: 'VOICE',
      status: 'ONGOING',
      caller: { gender: 'Man' },
      callee: { gender: 'Woman' },
    };

    const first = await service.billCallUpTo(call, 2);
    expect(first).toMatchObject({
      billable: true,
      minutesBilled: 2,
      coinsCharged: 500,
      diamondsCredited: 250,
      insufficient: false,
      ratePerMinute: 250,
    });
    // Calling again for the same minutes never double-charges.
    const repeat = await service.billCallUpTo(call, 2);
    expect(repeat).toMatchObject({ minutesBilled: 2, coinsCharged: 500, diamondsCredited: 250 });
    expect(state.callBillings).toHaveLength(2);
    expect(state.ledger.filter((e) => e.type === 'CALL_CHARGE')).toHaveLength(2);
    expect(state.diamondLedger.filter((e) => e.type === 'EARNING')).toHaveLength(2);
    expect(state.wallets.find((w) => w.userId === man.id).balance).toBe(100n);
    expect(state.diamondWallets.find((w) => w.userId === woman.id).balance).toBe(250n);

    // Only 100 coins left: minute 3 cannot be charged.
    const third = await service.billCallUpTo(call, 3);
    expect(third).toMatchObject({ minutesBilled: 2, coinsCharged: 500, insufficient: true });
    expect(state.callBillings).toHaveLength(2);
    expect(state.wallets.find((w) => w.userId === man.id).balance).toBe(100n);
    expect(state.diamondWallets.find((w) => w.userId === woman.id).balance).toBe(250n);

    await expect(service.assertCallerCanPay(man.id, 'VOICE', 'Man', 'Woman')).rejects.toThrow(HttpException);
  });

  it('uses the video rate, checks balance before calling, and leaves non-eligible pairs free', async () => {
    const { service, state, addUser, seedCoins, prisma } = setup();
    const man = addUser({ id: 'm4', username: 'video', gender: 'Man' });
    const woman = addUser({ id: 'w4', username: 'star', gender: 'Woman' });
    seedCoins(man.id, 1200);

    expect(await service.assertCallerCanPay(man.id, 'VIDEO', 'Man', 'Woman')).toMatchObject({
      ratePerMinute: 1000,
      kind: 'VIDEO',
    });
    const call = {
      id: 'call-video',
      callerId: man.id,
      calleeId: woman.id,
      kind: 'VIDEO',
      caller: { gender: 'Man' },
      callee: { gender: 'Woman' },
    };
    const one = await service.billCallUpTo(call, 1);
    expect(one).toMatchObject({ coinsCharged: 1000, diamondsCredited: 500, minutesBilled: 1 });
    const two = await service.billCallUpTo(call, 2);
    expect(two).toMatchObject({ coinsCharged: 1000, diamondsCredited: 500, insufficient: true });
    expect(state.wallets.find((w) => w.userId === man.id).balance).toBe(200n);

    // Woman calling a man is not a paid call.
    const freeCall = { ...call, id: 'call-free', callerId: woman.id, calleeId: man.id, caller: { gender: 'Woman' }, callee: { gender: 'Man' } };
    expect(await service.assertCallerCanPay(woman.id, 'VIDEO', 'Woman', 'Man')).toBeNull();
    expect(await service.billCallUpTo(freeCall, 3)).toMatchObject({ billable: false, coinsCharged: 0 });
    expect(state.diamondLedger.filter((e) => e.sourceId === 'call-free')).toHaveLength(0);
  });

  it('credits gift diamonds to women at the earn share and keeps non-eligible pairs unchanged', async () => {
    const { service, state, addUser, prisma } = setup();
    const man = addUser({ id: 'm5', username: 'gifter', gender: 'Man' });
    const woman = addUser({ id: 'w5', username: 'receiver', gender: 'Woman' });

    expect(await service.giftEarningContext('Woman', 'Man')).toBeNull();
    const ctx = await service.giftEarningContext('Man', 'Woman');
    expect(ctx?.diamondEarnBps).toBe(5000);

    const earned = await service.creditGiftEarningInTx(prisma, {
      giftSendId: 'gift1',
      senderId: man.id,
      recipientId: woman.id,
      priceCoins: 1000,
      earnBps: ctx!.diamondEarnBps,
      giftName: 'Galaxy',
    });
    expect(earned).toEqual({ diamondsCredited: 500, recipientDiamondBalance: 500 });
    expect(state.diamondLedger[0]).toMatchObject({
      type: 'GIFT_EARNING',
      amount: 500n,
      sourceType: 'GIFT',
      sourceId: 'gift1',
      counterpartyId: man.id,
      idempotencyKey: 'gift:gift1:earn',
    });
    // A 1-coin gift floors to 0 diamonds (no fractional payouts).
    const tiny = await service.creditGiftEarningInTx(prisma, {
      giftSendId: 'gift2',
      senderId: man.id,
      recipientId: woman.id,
      priceCoins: 1,
      earnBps: 5000,
    });
    expect(tiny).toEqual({ diamondsCredited: 0, recipientDiamondBalance: null });
  });
});

describe('EconomyService KYC and withdrawal lifecycle', () => {
  async function verifiedWoman(fake: ReturnType<typeof setup>, diamonds = 12000) {
    const woman = fake.addUser({ id: 'w-draw', username: 'nova', gender: 'Woman' });
    fake.seedDiamonds(woman.id, diamonds);
    await fake.service.submitKyc(
      woman.id,
      { legalName: 'Nova Test', idType: 'PASSPORT', idNumber: 'A1234567', country: 'ng' },
    );
    const submission = fake.state.kycs[0];
    await fake.service.adminReviewKyc(submission.id, fake.admin.id, { status: 'VERIFIED' });
    return woman;
  }

  it('requires verified KYC, women-only access and the 5,000 diamond minimum before withdrawing', async () => {
    const fake = setup();
    const man = fake.addUser({ id: 'm-draw', username: 'man', gender: 'Man' });
    await expect(fake.service.submitKyc(man.id, { legalName: 'Man', idType: 'PASSPORT', idNumber: 'X1' })).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    const woman = fake.addUser({ id: 'w-min', username: 'woman', gender: 'Woman' });
    fake.seedDiamonds(woman.id, 4000);
    await expect(fake.service.submitWithdrawal(woman.id, { ...payout, idempotencyKey: 'key-0000001' })).rejects.toBeInstanceOf(
      ForbiddenException,
    ); // KYC not submitted yet

    await fake.service.submitKyc(woman.id, {
      legalName: 'Woman Test',
      idType: 'NATIONAL_ID',
      idNumber: 'N1234567',
    });
    await expect(
      fake.service.submitWithdrawal(woman.id, { ...payout, idempotencyKey: 'key-0000002' }),
    ).rejects.toBeInstanceOf(ForbiddenException); // KYC pending
    await fake.service.adminReviewKyc(fake.state.kycs[0].id, fake.admin.id, { status: 'VERIFIED' });
    await expect(
      fake.service.submitWithdrawal(woman.id, { ...payout, idempotencyKey: 'key-0000003' }),
    ).rejects.toBeInstanceOf(BadRequestException); // below 5,000 minimum / balance

    await expect(
      fake.service.submitWithdrawal(woman.id, { ...payout, diamonds: 1000, idempotencyKey: 'key-0000004' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      fake.service.submitWithdrawal(woman.id, { ...payout, idempotencyKey: 'short' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      fake.service.submitWithdrawal(woman.id, {
        method: 'bank_transfer',
        accountName: 'Woman Test',
        accountNumber: '0123456789',
        idempotencyKey: 'key-0000005',
      }),
    ).rejects.toBeInstanceOf(BadRequestException); // bank name required
    await expect(
      fake.service.submitWithdrawal(woman.id, {
        ...payout,
        method: 'usdt',
        idempotencyKey: 'key-0000006',
      }),
    ).rejects.toBeInstanceOf(BadRequestException); // not enabled by admin settings
  });

  it('reserves diamonds, is idempotent, and admins approve then mark paid without double-paying', async () => {
    const fake = setup();
    const woman = await verifiedWoman(fake);
    const submitted = await fake.service.submitWithdrawal(woman.id, {
      ...payout,
      diamonds: 5000,
      idempotencyKey: 'withdraw-key-1',
    });
    expect(submitted.alreadyProcessed).toBe(false);
    expect(submitted.request).toMatchObject({
      status: 'PENDING',
      diamonds: 5000,
      feeDiamonds: 0,
      netDiamonds: 5000,
      payoutUsdCents: 100,
      payoutUsdLabel: '$1.00',
      accountNumber: 'no**@example.com',
    });
    expect(submitted.wallet).toMatchObject({ balance: 7000, pending: 5000 });
    expect(fake.state.diamondLedger.at(-1)).toMatchObject({
      type: 'WITHDRAWAL',
      amount: -5000n,
      balanceAfter: 7000n,
      pendingAfter: 5000n,
      idempotencyKey: `withdrawal:${submitted.request.id}:hold`,
    });
    expect(fake.realtime.emitToUser).toHaveBeenCalledWith(
      woman.id,
      'diamonds:updated',
      { balance: 7000 },
    );

    // Retry with the same idempotency key never holds diamonds twice.
    const retry = await fake.service.submitWithdrawal(woman.id, {
      ...payout,
      diamonds: 5000,
      idempotencyKey: 'withdraw-key-1',
    });
    expect(retry.alreadyProcessed).toBe(true);
    expect(retry.request.id).toBe(submitted.request.id);
    expect(fake.state.diamondWallets.find((w) => w.userId === woman.id)).toMatchObject({
      balance: 7000n,
      pending: 5000n,
    });
    expect(fake.state.withdrawals).toHaveLength(1);

    const id = submitted.request.id;
    await expect(
      fake.service.adminMarkWithdrawalPaid(id, fake.admin.id, { payoutReference: 'PP-123' }),
    ).rejects.toBeInstanceOf(ConflictException); // must approve first

    const approved = await fake.service.adminApproveWithdrawal(id, fake.admin.id, { adminNote: 'Checked KYC' });
    expect(approved.request.status).toBe('APPROVED');
    const approvedAgain = await fake.service.adminApproveWithdrawal(id, fake.admin.id, {});
    expect(approvedAgain.alreadyProcessed).toBe(true);

    // Approve is not payout: balance stays reserved.
    expect(fake.state.diamondWallets.find((w) => w.userId === woman.id)).toMatchObject({
      balance: 7000n,
      pending: 5000n,
      lifetimeWithdrawn: 0n,
    });

    await expect(
      fake.service.adminMarkWithdrawalPaid(id, fake.admin.id, { payoutReference: '' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    const paid = await fake.service.adminMarkWithdrawalPaid(id, fake.admin.id, {
      payoutReference: 'PP-889911',
      adminNote: 'Sent via PayPal',
    });
    expect(paid.request).toMatchObject({
      status: 'PAID',
      payoutReference: 'PP-889911',
      payoutUsdLabel: '$1.00',
    });
    expect(fake.state.diamondWallets.find((w) => w.userId === woman.id)).toMatchObject({
      balance: 7000n,
      pending: 0n,
      lifetimeWithdrawn: 5000n,
    });
    const paidAgain = await fake.service.adminMarkWithdrawalPaid(id, fake.admin.id, {
      payoutReference: 'PP-889911',
    });
    expect(paidAgain.alreadyProcessed).toBe(true);
    expect(fake.state.diamondWallets.find((w) => w.userId === woman.id).lifetimeWithdrawn).toBe(5000n);

    expect(fake.state.audits.map((a) => a.action)).toEqual(
      expect.arrayContaining(['KYC_VERIFIED', 'WITHDRAWAL_APPROVED', 'WITHDRAWAL_PAID']),
    );
    // Paid request can no longer be rejected/cancelled.
    await expect(
      fake.service.adminRejectWithdrawal(id, fake.admin.id, { adminNote: 'too late' }),
    ).rejects.toBeInstanceOf(ConflictException);
    await expect(fake.service.cancelWithdrawal(woman.id, id)).rejects.toBeInstanceOf(ConflictException);
  });

  it('rejects with a refund exactly once, requires an admin reason, and applies fees from settings', async () => {
    const fake = setup();
    await fake.service.updateSettings({ withdrawalFeeBps: 250 }, fake.admin.id);
    const woman = await verifiedWoman(fake, 6000);
    const submitted = await fake.service.submitWithdrawal(woman.id, {
      ...payout,
      diamonds: 5000,
      idempotencyKey: 'withdraw-fee-1',
    });
    expect(submitted.request).toMatchObject({
      diamonds: 5000,
      feeDiamonds: 125,
      netDiamonds: 4875,
      feeBps: 250,
      payoutUsdCents: 97,
    });
    expect(submitted.wallet).toMatchObject({ balance: 1000, pending: 5000 });

    const id = submitted.request.id;
    await expect(fake.service.adminRejectWithdrawal(id, fake.admin.id, {})).rejects.toBeInstanceOf(
      BadRequestException,
    );
    const rejected = await fake.service.adminRejectWithdrawal(id, fake.admin.id, {
      adminNote: 'Payout details did not match the verified name',
    });
    expect(rejected.request.status).toBe('REJECTED');
    expect(fake.state.diamondWallets.find((w) => w.userId === woman.id)).toMatchObject({
      balance: 6000n,
      pending: 0n,
      lifetimeWithdrawn: 0n,
    });
    expect(fake.state.diamondLedger.at(-1)).toMatchObject({
      type: 'WITHDRAWAL_REFUND',
      amount: 5000n,
      idempotencyKey: `withdrawal:${id}:refund`,
    });

    const again = await fake.service.adminRejectWithdrawal(id, fake.admin.id, { adminNote: 'duplicate' });
    expect(again.alreadyProcessed).toBe(true);
    expect(fake.state.diamondWallets.find((w) => w.userId === woman.id).balance).toBe(6000n);
  });

  it('lets a woman cancel a pending request (refund once) and shows honest dashboard conversion', async () => {
    const fake = setup();
    const woman = await verifiedWoman(fake, 10000);
    const dashboard = await fake.service.diamondDashboard(woman.id);
    expect(dashboard.wallet).toMatchObject({ balance: 10000, pending: 0, lifetimeEarned: 0 });
    expect(dashboard.conversion).toMatchObject({
      diamondsPerUsd: 5000,
      minWithdrawalDiamonds: 5000,
      minWithdrawalUsdCents: 100,
      balanceUsdCents: 200,
    });
    expect(dashboard.eligibility).toEqual({ isWoman: true, canEarn: true, canWithdraw: true });

    const man = fake.addUser({ id: 'm-dash', username: 'mandash', gender: 'Man' });
    const manDashboard = await fake.service.diamondDashboard(man.id);
    expect(manDashboard.eligibility).toEqual({ isWoman: false, canEarn: false, canWithdraw: false });

    const submitted = await fake.service.submitWithdrawal(woman.id, {
      ...payout,
      idempotencyKey: 'withdraw-cancel-1',
    });
    const cancelled = await fake.service.cancelWithdrawal(woman.id, submitted.request.id);
    expect(cancelled.request.status).toBe('CANCELLED');
    expect(cancelled.wallet).toMatchObject({ balance: 10000, pending: 0 });
    const again = await fake.service.cancelWithdrawal(woman.id, submitted.request.id);
    expect(again.alreadyProcessed).toBe(true);
    expect(fake.state.diamondWallets.find((w) => w.userId === woman.id).balance).toBe(10000n);
    expect(fake.state.diamondLedger.filter((e) => e.type === 'WITHDRAWAL_REFUND')).toHaveLength(1);

    // Another woman cannot cancel someone else's request.
    const other = fake.addUser({ id: 'w-other', username: 'other', gender: 'Woman' });
    const second = await fake.service.submitWithdrawal(woman.id, {
      ...payout,
      idempotencyKey: 'withdraw-cancel-2',
    });
    await expect(fake.service.cancelWithdrawal(other.id, second.request.id)).rejects.toThrow(
      'Withdrawal request not found',
    );
  });

  it('rejects withdrawals when the admin disables them', async () => {
    const fake = setup();
    const woman = await verifiedWoman(fake);
    await fake.service.updateSettings({ withdrawalsEnabled: false }, fake.admin.id);
    await expect(
      fake.service.submitWithdrawal(woman.id, { ...payout, idempotencyKey: 'withdraw-disabled-1' }),
    ).rejects.toBeInstanceOf(ForbiddenException);
    const dashboard = await fake.service.diamondDashboard(woman.id);
    expect(dashboard.eligibility.canWithdraw).toBe(false);
  });
});

describe('EconomyService admin overview & guard', () => {
  it('lists withdrawals and KYC for admins with unmasked payout details and aggregates stats', async () => {
    const fake = setup();
    const woman = fake.addUser({ id: 'w-adminview', username: 'novaview', gender: 'Woman' });
    fake.seedDiamonds(woman.id, 12000);
    fake.seedCoins(fake.admin.id, 500);
    await fake.service.submitKyc(woman.id, {
      legalName: 'Nova View',
      idType: 'PASSPORT',
      idNumber: 'P99887766',
      phone: '+2348000000000',
    });
    const kycList = await fake.service.adminListKyc({ status: 'PENDING' });
    expect(kycList.counts.PENDING).toBe(1);
    expect(kycList.items[0]).toMatchObject({
      legalName: 'Nova View',
      idNumber: 'P99887766',
      user: expect.objectContaining({ username: 'novaview' }),
    });
    // User-facing KYC masks the ID number.
    const own = await fake.service.getKyc(woman.id);
    expect(own.kyc?.idNumber).not.toBe('P99887766');
    expect(own.kyc?.idNumber.endsWith('7766')).toBe(true);

    await fake.service.adminReviewKyc(fake.state.kycs[0].id, fake.admin.id, { status: 'VERIFIED' });
    await fake.service.submitWithdrawal(woman.id, {
      ...payout,
      diamonds: 5000,
      idempotencyKey: 'withdraw-admin-list-1',
    });
    const list = await fake.service.adminListWithdrawals({ status: 'PENDING' });
    expect(list.total).toBe(1);
    expect(list.counts.PENDING).toMatchObject({ count: 1, diamonds: 5000, payoutUsdCents: 100 });
    expect(list.items[0].accountNumber).toBe('nova@example.com');
    expect(list.items[0].user.username).toBe('novaview');

    const users = await fake.service.adminUsers({ q: 'novaview' });
    expect(users.items[0]).toMatchObject({
      username: 'novaview',
      diamondBalance: 7000,
      diamondPending: 5000,
      kycStatus: 'VERIFIED',
      withdrawals: 1,
    });

    const stats = await fake.service.adminStats();
    expect(stats.users).toEqual({ total: 2, women: 1 });
    expect(stats.coins.circulating).toBe(500);
    expect(stats.diamonds).toMatchObject({ circulating: 7000, pending: 5000 });
    expect(stats.withdrawals.PENDING).toMatchObject({ count: 1, diamonds: 5000 });
    expect(stats.kyc.pending).toBe(0);

    const overview = await fake.service.adminGetSettings();
    expect(overview.settings.chatRateCoins).toBe(30);
    expect(overview.payoutMethodOptions.length).toBeGreaterThanOrEqual(4);
    expect(overview.researchNote).toContain('SOYO');
  });

  it('AdminGuard allows only active ADMIN accounts', async () => {
    const { prisma } = createFakePrisma();
    const guard = new AdminGuard(prisma);
    const ctx = (user: any) => ({ switchToHttp: () => ({ getRequest: () => ({ user }) }) }) as any;
    prisma.user.findUnique = jest
      .fn()
      .mockResolvedValueOnce({ role: 'ADMIN', status: 'ACTIVE' })
      .mockResolvedValueOnce({ role: 'USER', status: 'ACTIVE' })
      .mockResolvedValueOnce({ role: 'ADMIN', status: 'SUSPENDED' })
      .mockResolvedValueOnce(null);
    await expect(guard.canActivate(ctx({ userId: 'u1' }))).resolves.toBe(true);
    await expect(guard.canActivate(ctx({ userId: 'u1' }))).rejects.toBeInstanceOf(ForbiddenException);
    await expect(guard.canActivate(ctx({ userId: 'u1' }))).rejects.toBeInstanceOf(ForbiddenException);
    await expect(guard.canActivate(ctx({ userId: 'u1' }))).rejects.toBeInstanceOf(ForbiddenException);
    await expect(guard.canActivate(ctx(undefined))).rejects.toBeInstanceOf(ForbiddenException);
  });
});

