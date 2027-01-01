import { BadRequestException, NotFoundException } from '@nestjs/common';
import { EconomyService } from '../src/economy/economy.service';

/**
 * Focused in-memory Prisma fake for the admin back-office operations added to
 * EconomyService (balance adjustments, moderation, support, ledgers, analytics).
 * Existing economy billing flows are covered by economy.service.spec.ts.
 */
function createAdminFake() {
  let seq = 0;
  const nextId = (prefix: string) => `${prefix}_${++seq}`;
  const now = () => new Date();

  const state: any = {
    users: [],
    wallets: [],
    diamondWallets: [],
    ledger: [],
    diamondLedger: [],
    withdrawals: [],
    reports: [],
    tickets: [],
    posts: [],
    purchases: [],
    notifications: [],
    audits: [],
    refreshTokens: [],
  };

  const userRow = (u: any) => ({
    ...u,
    profile: u.profile ?? { displayName: u.fullName ?? u.username, avatarUrl: null, biography: '', location: null, isVerified: false },
    wallet: state.wallets.find((w: any) => w.userId === u.id) ?? null,
    diamondWallet: state.diamondWallets.find((w: any) => w.userId === u.id) ?? null,
    kycProfile: u.kycProfile ?? null,
    _count: {
      withdrawalRequests: state.withdrawals.filter((w: any) => w.userId === u.id).length,
      posts: state.posts.filter((p: any) => p.authorId === u.id).length,
      receivedReports: state.reports.filter((r: any) => r.reportedUserId === u.id).length,
      sentReports: state.reports.filter((r: any) => r.reporterId === u.id).length,
      coinPurchases: state.purchases.filter((p: any) => p.userId === u.id).length,
    },
  });

  const matchUserWhere = (u: any, where: any) => {
    if (!where) return true;
    if (where.id) {
      if (typeof where.id === 'string' && u.id !== where.id) return false;
      if (where.id?.not && u.id === where.id.not) return false;
    }
    if (where.role && u.role !== where.role) return false;
    if (where.status && u.status !== where.status) return false;
    if (where.gender?.equals && String(u.gender).toLowerCase() !== String(where.gender.equals).toLowerCase()) return false;
    return true;
  };
  const matchContains = (haystack: unknown, needle: unknown) =>
    String(haystack ?? '').toLowerCase().includes(String(needle ?? '').toLowerCase());

  const fake: any = {
    state,
    $transaction: async (arg: any) => (typeof arg === 'function' ? arg(fake) : Promise.all(arg)),
    user: {
      findUnique: async ({ where }: any) => {
        const u = state.users.find((row: any) => (where.id ? row.id === where.id : row.username === where.username));
        return u ? userRow(u) : null;
      },
      findMany: async ({ where }: any = {}) =>
        state.users
          .filter((u: any) => {
            if (where?.status && u.status !== where.status) return false;
            if (where?.role && u.role !== where.role) return false;
            if (where?.role === 'ADMIN' && where?.id?.not && u.id === where.id.not) return false;
            if (where?.gender?.equals && String(u.gender).toLowerCase() !== String(where.gender.equals).toLowerCase()) return false;
            if (where?.OR) return where.OR.some((clause: any) => matchContains(u[Object.keys(clause)[0]], clause[Object.keys(clause)[0]]?.contains));
            return true;
          })
          .map((u: any) => ({ ...u })),
      count: async ({ where }: any = {}) => state.users.filter((u: any) => matchUserWhere(u, where)).length,
      update: async ({ where, data }: any) => {
        const u = state.users.find((row: any) => row.id === where.id);
        if (!u) throw new Error('User not found');
        Object.assign(u, data);
        return userRow(u);
      },
      create: async ({ data }: any) => {
        const row = { id: nextId('u'), status: 'ACTIVE', role: 'USER', createdAt: now(), ...data };
        state.users.push(row);
        return row;
      },
    },
    wallet: {
      findUnique: async ({ where }: any) =>
        state.wallets.find((w: any) => (where.id ? w.id === where.id : w.userId === where.userId)) ?? null,
      create: async ({ data }: any) => {
        const row = { id: nextId('w'), userId: data.userId, balance: BigInt(data.balance ?? 0), updatedAt: now() };
        state.wallets.push(row);
        return row;
      },
      update: async ({ where, data }: any) => {
        const row = state.wallets.find((w: any) => w.id === where.id);
        row.balance = BigInt(data.balance);
        return row;
      },
      aggregate: async () => ({ _sum: { balance: state.wallets.reduce((s: bigint, w: any) => s + w.balance, 0n) } }),
    },
    diamondWallet: {
      findUnique: async ({ where }: any) =>
        state.diamondWallets.find((w: any) => (where.id ? w.id === where.id : w.userId === where.userId)) ?? null,
      create: async ({ data }: any) => {
        const row = {
          id: nextId('dw'),
          userId: data.userId,
          balance: BigInt(data.balance ?? 0),
          pending: BigInt(data.pending ?? 0),
          lifetimeEarned: BigInt(data.lifetimeEarned ?? 0),
          lifetimeWithdrawn: BigInt(data.lifetimeWithdrawn ?? 0),
          updatedAt: now(),
        };
        state.diamondWallets.push(row);
        return row;
      },
      update: async ({ where, data }: any) => {
        const row = state.diamondWallets.find((w: any) => w.id === where.id);
        if (data.balance !== undefined) row.balance = BigInt(data.balance);
        return row;
      },
      aggregate: async () => ({
        _sum: {
          balance: state.diamondWallets.reduce((s: bigint, w: any) => s + w.balance, 0n),
          pending: state.diamondWallets.reduce((s: bigint, w: any) => s + w.pending, 0n),
          lifetimeEarned: state.diamondWallets.reduce((s: bigint, w: any) => s + w.lifetimeEarned, 0n),
          lifetimeWithdrawn: state.diamondWallets.reduce((s: bigint, w: any) => s + w.lifetimeWithdrawn, 0n),
        },
      }),
    },
    ledgerEntry: {
      create: async ({ data }: any) => {
        const row = { id: nextId('le'), createdAt: now(), ...data };
        state.ledger.push(row);
        return row;
      },
      findMany: async ({ where }: any = {}) => {
        let rows = [...state.ledger];
        if (where?.wallet?.userId) {
          const wallet = state.wallets.find((w: any) => w.userId === where.wallet.userId);
          rows = rows.filter((e: any) => e.walletId === wallet?.id);
        }
        if (where?.type) rows = rows.filter((e: any) => (Array.isArray(where.type.in) ? where.type.in.includes(e.type) : e.type === where.type));
        if (where?.createdAt?.gte) rows = rows.filter((e: any) => e.createdAt >= where.createdAt.gte);
        if (where?.wallet?.user?.OR) {
          const q = where.wallet.user.OR[0].username.contains.toLowerCase();
          rows = rows.filter((e: any) => {
            const wallet = state.wallets.find((w: any) => w.id === e.walletId);
            const u = state.users.find((x: any) => x.id === wallet?.userId);
            return matchContains(u?.username, q) || matchContains(u?.email, q);
          });
        }
        return rows
          .sort((a: any, b: any) => b.createdAt.getTime() - a.createdAt.getTime())
          .map((e: any) => ({
            ...e,
            actor: state.users.find((u: any) => u.id === e.actorId) ?? null,
            wallet: (() => {
              const w = state.wallets.find((x: any) => x.id === e.walletId);
              return w ? { ...w, user: state.users.find((u: any) => u.id === w.userId) ?? null } : null;
            })(),
          }));
      },
      count: async ({ where }: any = {}) => (await fake.ledgerEntry.findMany({ where })).length,
      aggregate: async ({ where }: any = {}) => {
        const rows = await fake.ledgerEntry.findMany({ where });
        return { _sum: { amount: rows.reduce((s: bigint, e: any) => s + BigInt(e.amount), 0n) } };
      },
    },
    diamondLedgerEntry: {
      create: async ({ data }: any) => {
        const row = { id: nextId('dle'), createdAt: now(), ...data };
        state.diamondLedger.push(row);
        return row;
      },
      findMany: async ({ where }: any = {}) => {
        let rows = [...state.diamondLedger];
        if (where?.userId) rows = rows.filter((e: any) => e.userId === where.userId);
        if (where?.type) rows = rows.filter((e: any) => (Array.isArray(where.type.in) ? where.type.in.includes(e.type) : e.type === where.type));
        if (where?.createdAt?.gte) rows = rows.filter((e: any) => e.createdAt >= where.createdAt.gte);
        if (where?.user?.OR) {
          const q = where.user.OR[0].username.contains.toLowerCase();
          rows = rows.filter((e: any) => {
            const u = state.users.find((x: any) => x.id === e.userId);
            return matchContains(u?.username, q) || matchContains(u?.email, q);
          });
        }
        return rows
          .sort((a: any, b: any) => b.createdAt.getTime() - a.createdAt.getTime())
          .map((e: any) => ({ ...e, user: state.users.find((u: any) => u.id === e.userId) ?? null }));
      },
      count: async ({ where }: any = {}) => (await fake.diamondLedgerEntry.findMany({ where })).length,
    },
    withdrawalRequest: {
      findMany: async ({ where }: any = {}) => state.withdrawals.filter((w: any) => !where?.userId || w.userId === where.userId),
    },
    report: {
      findMany: async ({ where }: any = {}) =>
        state.reports
          .filter((r: any) => !where?.status || r.status === where.status)
          .sort((a: any, b: any) => b.createdAt.getTime() - a.createdAt.getTime())
          .map((r: any) => ({
            ...r,
            reporter: state.users.find((u: any) => u.id === r.reporterId) ?? null,
            reportedUser: state.users.find((u: any) => u.id === r.reportedUserId) ?? null,
            post: state.posts.find((p: any) => p.id === r.postId) ?? null,
          })),
      findUnique: async ({ where }: any) => {
        const r = state.reports.find((row: any) => row.id === where.id);
        if (!r) return null;
        return { ...r, reportedUser: state.users.find((u: any) => u.id === r.reportedUserId) ?? null };
      },
      count: async ({ where }: any = {}) => state.reports.filter((r: any) => !where?.status || r.status === where.status).length,
      groupBy: async ({ by }: any) => {
        const counts = new Map<string, number>();
        for (const r of state.reports) counts.set(r.status, (counts.get(r.status) ?? 0) + 1);
        return Array.from(counts.entries()).map(([status, count]) => ({ status, _count: { _all: count } }));
      },
      update: async ({ where, data }: any) => {
        const r = state.reports.find((row: any) => row.id === where.id);
        Object.assign(r, data);
        return r;
      },
    },
    supportTicket: {
      findMany: async ({ where }: any = {}) =>
        state.tickets
          .filter((t: any) => !where?.status || t.status === where.status)
          .map((t: any) => ({ ...t, user: state.users.find((u: any) => u.id === t.userId) ?? null })),
      findUnique: async ({ where }: any) => state.tickets.find((t: any) => t.id === where.id) ?? null,
      count: async ({ where }: any = {}) => state.tickets.filter((t: any) => !where?.status || t.status === where.status).length,
      groupBy: async () => {
        const counts = new Map<string, number>();
        for (const t of state.tickets) counts.set(t.status, (counts.get(t.status) ?? 0) + 1);
        return Array.from(counts.entries()).map(([status, count]) => ({ status, _count: { _all: count } }));
      },
      update: async ({ where, data }: any) => {
        const t = state.tickets.find((row: any) => row.id === where.id);
        Object.assign(t, data, { updatedAt: now() });
        return t;
      },
    },
    post: {
      findUnique: async ({ where }: any) => state.posts.find((p: any) => p.id === where.id) ?? null,
      delete: async ({ where }: any) => {
        const idx = state.posts.findIndex((p: any) => p.id === where.id);
        const [removed] = state.posts.splice(idx, 1);
        state.reports = state.reports.filter((r: any) => r.postId !== removed.id);
        return removed;
      },
    },
    coinPurchase: {
      findMany: async ({ where }: any = {}) =>
        state.purchases
          .filter((p: any) => {
            if (where?.status && p.status !== where.status) return false;
            if (where?.OR) return p.paidAt ? p.paidAt >= where.OR[0].paidAt.gte : p.createdAt >= where.OR[1].createdAt.gte;
            return true;
          })
          .map((p: any) => ({ ...p, user: state.users.find((u: any) => u.id === p.userId) ?? null })),
      count: async ({ where }: any = {}) => (await fake.coinPurchase.findMany({ where })).length,
      aggregate: async ({ where }: any = {}) => {
        const rows = await fake.coinPurchase.findMany({ where });
        return {
          _sum: {
            priceCents: rows.reduce((s: number, p: any) => s + p.priceCents, 0),
            totalCoins: rows.reduce((s: number, p: any) => s + p.totalCoins, 0),
          },
          _count: { _all: rows.length },
        };
      },
    },
    notification: {
      createMany: async ({ data }: any) => {
        for (const item of data) state.notifications.push({ id: nextId('n'), read: false, createdAt: now(), ...item });
        return { count: data.length };
      },
    },
    economyAuditLog: {
      create: async ({ data }: any) => {
        const row = { id: nextId('audit'), createdAt: now(), ...data };
        state.audits.push(row);
        return row;
      },
    },
    refreshToken: {
      deleteMany: async ({ where }: any) => {
        const before = state.refreshTokens.length;
        state.refreshTokens = state.refreshTokens.filter((t: any) => t.userId !== where.userId);
        return { count: before - state.refreshTokens.length };
      },
    },
  };

  const addUser = (input: any = {}) => {
    const row = {
      id: input.id ?? nextId('u'),
      username: input.username ?? `user${seq}`,
      email: input.email ?? `user${seq}@example.com`,
      fullName: input.fullName ?? 'Test User',
      role: input.role ?? 'USER',
      status: input.status ?? 'ACTIVE',
      gender: input.gender ?? 'Woman',
      country: 'NG',
      createdAt: input.createdAt ?? now(),
      ...input,
    };
    state.users.push(row);
    return row;
  };

  return { fake, state, addUser, nextId };
}

function setup() {
  const { fake, state, addUser, nextId } = createAdminFake();
  const service = new EconomyService(fake as any);
  const admin = addUser({ id: 'u_admin', username: 'pulseadmin', role: 'ADMIN', gender: 'Man' });
  const target = addUser({ id: 'u_nova', username: 'nova', gender: 'Woman' });
  fake.state.wallets.push({ id: 'w_nova', userId: target.id, balance: 100n, updatedAt: new Date() });
  fake.state.diamondWallets.push({
    id: 'dw_nova',
    userId: target.id,
    balance: 6500n,
    pending: 500n,
    lifetimeEarned: 7000n,
    lifetimeWithdrawn: 0n,
    updatedAt: new Date(),
  });
  return { service, fake, state, admin, target, nextId };
}

describe('Admin user management', () => {
  it('returns a full user detail with balances, KYC, ledger and withdrawals', async () => {
    const { service, state, target } = setup();
    state.ledger.push({
      id: 'le_1',
      walletId: 'w_nova',
      actorId: 'u_admin',
      type: 'ADJUSTMENT',
      amount: 50n,
      balanceAfter: 100n,
      providerRef: 'admin:u_admin',
      createdAt: new Date('2026-12-30T10:00:00Z'),
    });
    state.diamondLedger.push({
      id: 'dle_1',
      diamondWalletId: 'dw_nova',
      userId: target.id,
      type: 'EARNING',
      amount: 10n,
      balanceAfter: 6500n,
      pendingAfter: 0n,
      sourceType: 'CHAT',
      createdAt: new Date('2026-12-30T11:00:00Z'),
    });
    state.withdrawals.push({
      id: 'wd_1',
      reference: 'WD-1',
      userId: target.id,
      diamonds: 5000,
      netDiamonds: 5000,
      payoutUsdCents: 100,
      currency: 'USD',
      method: 'paypal',
      status: 'PENDING',
      submittedAt: new Date('2026-12-30T09:00:00Z'),
    });

    const detail = await service.adminUserDetail(target.id);
    expect(detail.user).toMatchObject({
      id: 'u_nova',
      username: 'nova',
      coinBalance: 100,
      diamondBalance: 6500,
      diamondPending: 500,
      withdrawals: 1,
    });
    expect(detail.recentCoinTransactions[0]).toMatchObject({ type: 'ADJUSTMENT', amount: 50, balanceAfter: 100 });
    expect(detail.recentDiamondTransactions[0]).toMatchObject({ type: 'EARNING', amount: 10 });
    expect(detail.withdrawals[0]).toMatchObject({ reference: 'WD-1', payoutUsdLabel: '$1.00', status: 'PENDING' });
    await expect(service.adminUserDetail('missing')).rejects.toBeInstanceOf(NotFoundException);
  });

  it('credits and debits coins/diamonds with ledger entries and audit logs', async () => {
    const { service, state, admin, target } = setup();

    const coins = await service.adminAdjustUserBalance(target.id, admin.id, {
      currency: 'COINS',
      amount: 250,
      reason: 'Compensation for failed call',
    });
    expect(coins.adjustment).toMatchObject({ currency: 'COINS', amount: 250, balanceBefore: 100, balanceAfter: 350 });
    expect(coins.user.coinBalance).toBe(350);
    expect(state.ledger[0]).toMatchObject({ type: 'ADJUSTMENT', amount: 250n, balanceAfter: 350n, actorId: admin.id });
    expect(state.audits[0]).toMatchObject({ action: 'COINS_ADJUSTED', targetType: 'User', targetId: target.id });

    const diamonds = await service.adminAdjustUserBalance(target.id, admin.id, {
      currency: 'DIAMONDS',
      amount: -500,
      reason: 'Correction of duplicate credit',
    });
    expect(diamonds.adjustment).toMatchObject({ balanceBefore: 6500, balanceAfter: 6000 });
    expect(state.diamondLedger[0]).toMatchObject({ type: 'ADJUSTMENT', amount: -500n, sourceType: 'ADMIN' });
    expect(state.audits[1].action).toBe('DIAMONDS_ADJUSTED');

    await expect(
      service.adminAdjustUserBalance(target.id, admin.id, { currency: 'COINS', amount: -9999, reason: 'Too much' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.adminAdjustUserBalance(target.id, admin.id, { currency: 'COINS', amount: 10, reason: '' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.adminAdjustUserBalance(target.id, admin.id, { currency: 'GEMS', amount: 10, reason: 'Nope' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    // Failed attempts never move balances.
    expect(state.wallets[0].balance).toBe(350n);
  });

  it('suspends, bans, reactivates and promotes users while protecting the admin account', async () => {
    const { service, state, admin, target } = setup();

    const suspended = await service.adminUpdateUserStatus(target.id, admin.id, {
      status: 'SUSPENDED',
      reason: 'Chargeback fraud review',
    });
    expect(suspended.user.status).toBe('SUSPENDED');
    expect(state.audits[0]).toMatchObject({ action: 'USER_STATUS_UPDATED', targetId: target.id });

    await expect(
      service.adminUpdateUserStatus(admin.id, admin.id, { status: 'BANNED', reason: 'Self' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.adminUpdateUserStatus(target.id, admin.id, { status: 'BANNED', reason: '' }),
    ).rejects.toBeInstanceOf(BadRequestException);

    const active = await service.adminUpdateUserStatus(target.id, admin.id, { status: 'ACTIVE' });
    expect(active.user.status).toBe('ACTIVE');

    const promoted = await service.adminUpdateUserRole(target.id, admin.id, { role: 'ADMIN' });
    expect(promoted.user.role).toBe('ADMIN');
    // Now two admins exist, so demoting the target is allowed.
    const demoted = await service.adminUpdateUserRole(target.id, admin.id, { role: 'USER' });
    expect(demoted.user.role).toBe('USER');
    // The original admin is still active, so removing them is allowed and leaves
    // the target as the remaining admin.
    await service.adminUpdateUserRole(target.id, admin.id, { role: 'ADMIN' });
    await expect(
      service.adminUpdateUserRole(admin.id, target.id, { role: 'USER' }),
    ).resolves.toMatchObject({ user: { role: 'USER' } });
  });
});

describe('Admin moderation, support and ledger views', () => {
  it('lists reports and resolves them by dismissing, removing a post or suspending the user', async () => {
    const { service, state, admin, target } = setup();
    const reporter = { id: 'u_reporter', username: 'kai', email: 'kai@example.com', role: 'USER', status: 'ACTIVE', gender: 'Man', createdAt: new Date() };
    state.users.push(reporter);
    state.posts.push({ id: 'post_1', authorId: target.id, text: 'Bad post', createdAt: new Date() });
    state.reports.push(
      { id: 'rep_1', reporterId: reporter.id, reportedUserId: target.id, postId: 'post_1', reason: 'SPAM', details: 'Spam links', status: 'OPEN', createdAt: new Date('2026-12-30T10:00:00Z') },
      { id: 'rep_2', reporterId: reporter.id, reportedUserId: target.id, postId: null, reason: 'HARASSMENT', details: null, status: 'OPEN', createdAt: new Date('2026-12-30T11:00:00Z') },
      { id: 'rep_3', reporterId: reporter.id, reportedUserId: target.id, postId: null, reason: 'OTHER', details: null, status: 'OPEN', createdAt: new Date('2026-12-30T12:00:00Z') },
    );

    const list = await service.adminListReports({ status: 'OPEN' });
    expect(list.total).toBe(3);
    expect(list.counts).toMatchObject({ OPEN: 3, RESOLVED: 0, DISMISSED: 0, ALL: 3 });
    expect(list.items[0]).toMatchObject({ id: 'rep_3', reason: 'OTHER', status: 'OPEN' });
    expect(list.items.find((r: any) => r.id === 'rep_1')?.post?.text).toBe('Bad post');

    const dismissed = await service.adminResolveReport('rep_3', admin.id, { action: 'DISMISS', note: 'No rule broken' });
    expect(dismissed.report.status).toBe('DISMISSED');
    const repeated = await service.adminResolveReport('rep_3', admin.id, { action: 'DISMISS' });
    expect(repeated.alreadyProcessed).toBe(true);

    const removed = await service.adminResolveReport('rep_1', admin.id, { action: 'REMOVE_POST' });
    expect(removed.removedPostId).toBe('post_1');
    expect(state.posts).toHaveLength(0);
    expect(state.audits.some((a: any) => a.action === 'REPORT_REMOVE_POST')).toBe(true);

    const suspended = await service.adminResolveReport('rep_2', admin.id, { action: 'SUSPEND_USER', note: 'Repeated abuse' });
    expect(suspended.report.status).toBe('RESOLVED');
    expect(state.users.find((u: any) => u.id === target.id).status).toBe('SUSPENDED');
    expect(state.audits.some((a: any) => a.action === 'REPORT_SUSPEND_USER')).toBe(true);

    await expect(service.adminResolveReport('missing', admin.id, { action: 'DISMISS' })).rejects.toBeInstanceOf(NotFoundException);
    await expect(service.adminResolveReport('rep_2', admin.id, { action: 'NOPE' })).rejects.toBeInstanceOf(BadRequestException);
  });

  it('lists support tickets and moves them through OPEN → IN_PROGRESS → RESOLVED', async () => {
    const { service, state, admin, target } = setup();
    state.tickets.push(
      { id: 'ticket_1', userId: target.id, type: 'TECHNICAL_ISSUE', subject: 'App crashes', message: 'On login', status: 'OPEN', createdAt: new Date('2026-12-30T10:00:00Z'), updatedAt: new Date('2026-12-30T10:00:00Z') },
      { id: 'ticket_2', userId: target.id, type: 'OTHER', subject: 'Hello', message: 'Hi', status: 'CLOSED', createdAt: new Date('2026-12-29T10:00:00Z'), updatedAt: new Date('2026-12-29T10:00:00Z') },
    );

    const open = await service.adminListSupportTickets({ status: 'OPEN' });
    expect(open.total).toBe(1);
    expect(open.counts).toMatchObject({ OPEN: 1, CLOSED: 1, ALL: 2 });
    expect(open.items[0]).toMatchObject({ subject: 'App crashes', status: 'OPEN' });
    expect(open.items[0].user.username).toBe('nova');

    const progress = await service.adminUpdateSupportTicket('ticket_1', admin.id, { status: 'IN_PROGRESS' });
    expect(progress.ticket.status).toBe('IN_PROGRESS');
    const resolved = await service.adminUpdateSupportTicket('ticket_1', admin.id, { status: 'RESOLVED' });
    expect(resolved.ticket.status).toBe('RESOLVED');
    expect(state.audits.map((a: any) => a.action)).toEqual(['SUPPORT_TICKET_UPDATED', 'SUPPORT_TICKET_UPDATED']);
    await expect(service.adminUpdateSupportTicket('missing', admin.id, { status: 'CLOSED' })).rejects.toBeInstanceOf(NotFoundException);
    await expect(service.adminUpdateSupportTicket('ticket_1', admin.id, { status: 'BOGUS' })).rejects.toBeInstanceOf(BadRequestException);
  });

  it('returns the global coin/diamond ledger with filters and purchase history', async () => {
    const { service, state, target } = setup();
    state.users.push({ id: 'u_kai', username: 'kai', email: 'kai@example.com', role: 'USER', status: 'ACTIVE', gender: 'Man', createdAt: new Date(), profile: { displayName: 'Kai', avatarUrl: null } });
    const kai = 'u_kai';
    state.ledger.push(
      { id: 'le_1', walletId: 'w_nova', actorId: null, type: 'CHAT_CHARGE', amount: -20n, balanceAfter: 100n, providerRef: null, createdAt: new Date('2026-12-30T10:00:00Z') },
      { id: 'le_2', walletId: 'w_kai', actorId: null, type: 'COIN_PURCHASE', amount: 1000n, balanceAfter: 1000n, providerRef: 'PL-1', createdAt: new Date('2026-12-30T11:00:00Z') },
    );
    state.wallets.push({ id: 'w_kai', userId: 'u_kai', balance: 1000n, updatedAt: new Date() });
    state.diamondLedger.push(
      { id: 'dle_1', diamondWalletId: 'dw_nova', userId: target.id, type: 'ADJUSTMENT', amount: 200n, balanceAfter: 6700n, pendingAfter: 0n, sourceType: 'ADMIN', description: 'Promo bonus', createdAt: new Date('2026-12-30T12:00:00Z') },
    );
    state.purchases.push({
      id: 'p_1',
      userId: kai,
      reference: 'PL-1',
      packageId: 'coins_200k',
      packageName: 'Plus',
      coins: 10000,
      bonusCoins: 0,
      totalCoins: 10000,
      priceCents: 1489,
      currency: 'USD',
      provider: 'WEB_GATEWAY',
      status: 'PAID',
      paidAt: new Date('2026-12-30T11:00:00Z'),
      createdAt: new Date('2026-12-30T11:00:00Z'),
    });

    const coinLedger = await service.adminListTransactions({ currency: 'COINS' });
    expect(coinLedger.total).toBe(2);
    expect(coinLedger.items[0]).toMatchObject({ currency: 'COINS', type: 'COIN_PURCHASE', direction: 'credit', amount: 1000 });
    expect(coinLedger.items[0].user.username).toBe('kai');

    const filtered = await service.adminListTransactions({ currency: 'COINS', type: 'CHAT_CHARGE' });
    expect(filtered.items).toHaveLength(1);
    expect(filtered.items[0]).toMatchObject({ type: 'CHAT_CHARGE', direction: 'debit', amount: -20 });

    const searched = await service.adminListTransactions({ currency: 'COINS', q: 'kai' });
    expect(searched.items).toHaveLength(1);
    expect(searched.items[0].user.username).toBe('kai');

    const diamondLedger = await service.adminListTransactions({ currency: 'DIAMONDS', type: 'ADJUSTMENT', q: 'nova' });
    expect(diamondLedger.total).toBe(1);
    expect(diamondLedger.items[0]).toMatchObject({ currency: 'DIAMONDS', amount: 200, description: 'Promo bonus' });
    expect(diamondLedger.items[0].user.username).toBe('nova');

    const purchases = await service.adminListPurchases({ status: 'PAID' });
    expect(purchases.total).toBe(1);
    expect(purchases.items[0]).toMatchObject({ reference: 'PL-1', packageName: 'Plus', priceLabel: '$14.89', totalCoins: 10000 });
  });

  it('returns analytics buckets and broadcasts notifications to the chosen audience', async () => {
    const { service, state, admin, target } = setup();
    admin.createdAt = new Date('2026-01-01T00:00:00Z');
    target.createdAt = new Date('2026-01-01T00:00:00Z');
    const today = new Date();
    state.users.push({ id: 'u_new', username: 'newbie', email: 'n@example.com', role: 'USER', status: 'ACTIVE', gender: 'Woman', createdAt: today });
    state.purchases.push({
      id: 'p_today',
      userId: target.id,
      reference: 'PL-TODAY',
      packageId: 'coins_20k',
      packageName: 'Starter',
      coins: 1000,
      bonusCoins: 0,
      totalCoins: 1000,
      priceCents: 199,
      currency: 'USD',
      provider: 'WEB_GATEWAY',
      status: 'PAID',
      paidAt: today,
      createdAt: today,
    });
    state.ledger.push({ id: 'le_today', walletId: 'w_nova', type: 'CHAT_CHARGE', amount: -20n, balanceAfter: 100n, createdAt: today });
    state.diamondLedger.push({ id: 'dle_today', userId: target.id, type: 'EARNING', amount: 10n, balanceAfter: 6510n, pendingAfter: 0n, createdAt: today });

    const analytics = await service.adminAnalytics({ days: 7 });
    expect(analytics.buckets).toHaveLength(7);
    expect(analytics.totals).toMatchObject({
      revenueCents: 199,
      purchases: 1,
      coinsSpent: 20,
      diamondsEarned: 10,
      newUsers: 1,
      newWomen: 1,
    });
    expect(analytics.buckets[6].date).toBe(today.toISOString().slice(0, 10));

    const broadcast = await service.adminBroadcastNotification(admin.id, {
      title: 'Maintenance tonight',
      body: 'Pulse will restart at 2 AM UTC.',
      audience: 'WOMEN',
    });
    expect(broadcast.sent).toBe(2);
    expect(state.notifications.map((n: any) => n.userId).sort()).toEqual(['u_new', 'u_nova']);
    expect(state.notifications[0]).toMatchObject({ type: 'SYSTEM', title: 'Maintenance tonight' });
    expect(state.audits.some((a: any) => a.action === 'NOTIFICATION_BROADCAST')).toBe(true);

    await expect(service.adminBroadcastNotification(admin.id, { title: '' })).rejects.toBeInstanceOf(BadRequestException);
  });
});
